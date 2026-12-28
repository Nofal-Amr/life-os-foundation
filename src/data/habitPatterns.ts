/**
 * What the last eight weeks of habit logs show: how often each habit was
 * logged, the weekday it's quietest, and whether you come back after a day
 * without it. Counts from real logs only, with how many days they come from.
 * No scores, streaks or verdicts, and nothing at all until there are two
 * weeks to look at.
 */
import { addDays, differenceInCalendarDays, parseISO, startOfWeek } from "date-fns";
import type { Day } from "date-fns";
import { format } from "@/lib/dates";

import type { Habit, HabitLog } from "./habits";

export const PATTERN_DAYS = 56;
export const ENOUGH_DAYS = 14;
/** A pause this long is worth a way back in. */
const PAUSE_DAYS = 4;

const iso = (date: Date) => format(date, "yyyy-MM-dd");

export type Count = { done: number; of: number };

export type HabitPattern = {
  habit: Habit;
  /** Days (daily habits) or whole weeks (weekly ones) it was logged. */
  logged: Count;
  /** Two weeks of days, or four weeks for a weekly habit. */
  enough: boolean;
  /** 0 = Sunday. The one weekday it's logged far less than the rest. */
  quietDay: { weekday: number; on: Count; others: Count } | null;
  /** After a day without it: how often the next day had it. */
  back: Count;
  /** The longest run of days without it that ended. */
  longestPause: number;
  /** Days since the last log, when it has been a while. */
  pausedFor: number | null;
};

const rate = (count: Count) => (count.of ? count.done / count.of : 0);

/** The first day these patterns look at. */
export function patternsFrom(today: string): string {
  return iso(addDays(parseISO(today), -PATTERN_DAYS));
}

function weeklyCount(dates: Set<string>, start: string, today: string, weekStartsOn: Day): Count {
  const thisWeek = startOfWeek(parseISO(today), { weekStartsOn });
  const count = { done: 0, of: 0 };
  for (let back = 1; back <= PATTERN_DAYS / 7; back++) {
    const from = addDays(thisWeek, -7 * back);
    if (iso(from) < start) break;
    count.of += 1;
    if (Array.from({ length: 7 }, (_, i) => iso(addDays(from, i))).some((day) => dates.has(day)))
      count.done += 1;
  }
  return count;
}

export function habitPattern(
  habit: Habit,
  logs: Pick<HabitLog, "habit_id" | "log_date">[],
  today: string,
  weekStartsOn: Day = 0,
): HabitPattern {
  const dates = new Set(logs.filter((log) => log.habit_id === habit.id).map((log) => log.log_date));
  // From when the habit began, or its first log if days were filled in later.
  const began = [iso(new Date(habit.created_at)), ...dates].sort()[0]!;
  const windowStart = patternsFrom(today);
  const start = began > windowStart ? began : windowStart;

  // Up to yesterday: today isn't over.
  const days: { date: string; done: boolean; weekday: number }[] = [];
  for (let day = parseISO(start); iso(day) < today; day = addDays(day, 1))
    days.push({ date: iso(day), done: dates.has(iso(day)), weekday: day.getDay() });

  const last = [...dates]
    .filter((date) => date <= today)
    .sort()
    .pop();
  const since = last ? differenceInCalendarDays(parseISO(today), parseISO(last)) : 0;

  if (habit.frequency !== "daily") {
    const logged = weeklyCount(dates, start, today, weekStartsOn);
    return {
      habit,
      logged,
      enough: logged.of >= 4,
      quietDay: null,
      back: { done: 0, of: 0 },
      longestPause: 0,
      pausedFor: null,
    };
  }

  const logged = { done: days.filter((day) => day.done).length, of: days.length };

  const back = { done: 0, of: 0 };
  let longestPause = 0;
  let pause = 0;
  days.forEach((day, i) => {
    if (day.done) {
      // Only a pause between two logs counts; before the first one it hadn't begun.
      if (pause && i > pause) longestPause = Math.max(longestPause, pause);
      pause = 0;
      return;
    }
    pause += 1;
    const next = days[i + 1];
    if (days[i - 1]?.done && next) {
      back.of += 1;
      if (next.done) back.done += 1;
    }
  });

  const byWeekday = Array.from({ length: 7 }, (_, weekday) => {
    const mine = days.filter((day) => day.weekday === weekday);
    const rest = days.filter((day) => day.weekday !== weekday);
    return {
      weekday,
      on: { done: mine.filter((day) => day.done).length, of: mine.length },
      others: { done: rest.filter((day) => day.done).length, of: rest.length },
    };
  });
  const [lowest, second] = [...byWeekday].sort((a, b) => rate(a.on) - rate(b.on));
  const quietDay =
    lowest &&
    second &&
    lowest.on.of >= 4 &&
    rate(lowest.on) < rate(second.on) &&
    rate(lowest.on) <= rate(lowest.others) / 2
      ? lowest
      : null;

  return {
    habit,
    logged,
    enough: days.length >= ENOUGH_DAYS && logged.done > 0,
    quietDay,
    back,
    longestPause,
    pausedFor: last && since >= PAUSE_DAYS ? since : null,
  };
}

export type Suggestion =
  | { kind: "paused"; habit: Habit; days: number }
  | { kind: "quietDay"; habit: Habit; weekday: number }
  | { kind: "tooMany"; some: number; all: number };

export type Patterns = {
  /** Logged on more than half of the days or weeks, most first. */
  most: HabitPattern[];
  /** Half or less. */
  some: HabitPattern[];
  /** Too new to say. */
  early: HabitPattern[];
  back: Count;
  suggestions: Suggestion[];
};

export function habitPatterns(
  habits: Habit[],
  logs: Pick<HabitLog, "habit_id" | "log_date">[],
  today: string,
  weekStartsOn: Day = 0,
): Patterns {
  const all = habits
    .filter((habit) => habit.active)
    .map((habit) => habitPattern(habit, logs, today, weekStartsOn))
    .sort((a, b) => rate(b.logged) - rate(a.logged));
  const known = all.filter((item) => item.enough);
  const most = known.filter((item) => rate(item.logged) > 0.5);
  const some = known.filter((item) => rate(item.logged) <= 0.5);

  const suggestions: Suggestion[] = [];
  // Coming back first: the most recent pause is the easiest to pick up.
  for (const item of [...known].sort((a, b) => (a.pausedFor ?? 0) - (b.pausedFor ?? 0)))
    if (item.pausedFor && !suggestions.length)
      suggestions.push({ kind: "paused", habit: item.habit, days: item.pausedFor });
  const quiet = known.find((item) => item.quietDay && !item.pausedFor);
  if (quiet)
    suggestions.push({
      kind: "quietDay",
      habit: quiet.habit,
      weekday: quiet.quietDay!.weekday,
    });
  if (all.length >= 4 && some.length >= 3)
    suggestions.push({ kind: "tooMany", some: some.length, all: all.length });

  return {
    most,
    some,
    early: all.filter((item) => !item.enough),
    back: known.reduce(
      (sum, item) => ({ done: sum.done + item.back.done, of: sum.of + item.back.of }),
      { done: 0, of: 0 },
    ),
    suggestions,
  };
}
