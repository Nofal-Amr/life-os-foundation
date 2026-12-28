/**
 * Ramadan inside Spirit: the month's dates, the day's fasting times and four
 * things to log (fasting, taraweeh, tahajjud, Quran).
 *
 * No new tables. What you log is ordinary habits, made the first time you tick
 * one, so it syncs, works offline and is exported like the rest. The month's
 * adjustments and your page in the Quran are kept with the area choices
 * (`enabled_modules`), the way spaces keep theirs, and carry the Hijri year so
 * the next Ramadan starts fresh.
 */
import { addDays, differenceInCalendarDays } from "date-fns";

import { hijriOf } from "@/data/holidays";
import type { Habit, HabitInput } from "@/data/habits";
import type { Reminder } from "@/lib/native";
import { format } from "@/lib/dates";

/* ------------------------------------------------------------ the month */

export type RamadanMonth = {
  /** Hijri year. */
  year: number;
  /** First and last day of fasting, yyyy-MM-dd. */
  start: string;
  end: string;
  /** 29 or 30. */
  days: number;
  /** Days the first day was moved from the calculated one: -1, 0 or 1. */
  shift: number;
};

const FLAG = (year: number, name: string) => `ramadan:${year}:${name}:`;

function readFlag(enabled: readonly string[], year: number, name: string): number | null {
  const prefix = FLAG(year, name);
  const found = enabled.find((item) => item.startsWith(prefix));
  const value = found ? Number(found.slice(prefix.length)) : NaN;
  return Number.isInteger(value) ? value : null;
}

function withFlag(
  enabled: readonly string[],
  year: number,
  name: string,
  value: number | null,
): string[] {
  const prefix = FLAG(year, name);
  const rest = enabled.filter((item) => !item.startsWith(prefix));
  return value == null ? rest : [...rest, `${prefix}${value}`];
}

const iso = (date: Date) => format(date, "yyyy-MM-dd");
const noon = (date: string) => new Date(`${date}T12:00:00`);

const hijriYear = new Intl.DateTimeFormat("en-u-ca-islamic-umalqura-nu-latn", { year: "numeric" });

/** How long the month stays around after it ends, to look back or rest its habits. */
export const AFTER_DAYS = 14;
/** How long before it the tab appears. */
export const BEFORE_DAYS = 60;

/**
 * The Ramadan this date is in or closest after, from the Umm al-Qura
 * calendar, with the user's own correction for the moon sighting.
 */
export function ramadanMonth(today: string, enabled: readonly string[] = []): RamadanMonth {
  // Far enough back to still find the first day of a month that ended lately.
  let date = addDays(noon(today), -(30 + AFTER_DAYS + 1));
  for (;;) {
    const { month, day } = hijriOf(date);
    if (month !== 9 || day !== 1) {
      // Months are at least 29 days, so jump while Ramadan is far off.
      date = addDays(date, month !== 9 && month !== 8 && day <= 2 ? 27 : 1);
      continue;
    }
    const calculated = hijriOf(addDays(date, 29)).month === 9 ? 30 : 29;
    const year = Number(hijriYear.formatToParts(date).find((p) => p.type === "year")?.value);
    const shift = Math.max(-1, Math.min(1, readFlag(enabled, year, "shift") ?? 0));
    const chosen = readFlag(enabled, year, "days");
    const days = chosen === 29 || chosen === 30 ? chosen : calculated;
    const start = addDays(date, shift);
    const end = addDays(start, days - 1);
    if (differenceInCalendarDays(noon(today), end) <= AFTER_DAYS)
      return { year, start: iso(start), end: iso(end), days, shift };
    date = addDays(date, 28);
  }
}

/** Store the user's correction: the first day's shift and the length. */
export function withRamadanDates(
  enabled: readonly string[],
  year: number,
  shift: number,
  days: number,
): string[] {
  return withFlag(withFlag(enabled, year, "shift", shift || null), year, "days", days);
}

export type RamadanPhase =
  | { kind: "before"; daysUntil: number }
  | { kind: "during"; day: number }
  | { kind: "after"; daysSince: number };

export function ramadanPhase(month: RamadanMonth, today: string): RamadanPhase {
  const fromStart = differenceInCalendarDays(noon(today), noon(month.start));
  if (fromStart < 0) return { kind: "before", daysUntil: -fromStart };
  if (fromStart < month.days) return { kind: "during", day: fromStart + 1 };
  return { kind: "after", daysSince: fromStart - month.days + 1 };
}

/** The tab shows from two months before until two weeks after. */
export function ramadanInSight(month: RamadanMonth, today: string): boolean {
  const phase = ramadanPhase(month, today);
  return phase.kind !== "before" || phase.daysUntil <= BEFORE_DAYS;
}

/** Whether a date is one of the month's fasting days. */
export function isRamadan(date: string, enabled: readonly string[] = []): boolean {
  return ramadanPhase(ramadanMonth(date, enabled), date).kind === "during";
}

/** Every day of the month, in order. */
export function ramadanDates(month: RamadanMonth): string[] {
  return Array.from({ length: month.days }, (_, index) => iso(addDays(noon(month.start), index)));
}

/* -------------------------------------------------------------- the day */

type FastTimes = { fajr: Date; maghrib: Date };

export type FastMoment = { kind: "suhoor" | "iftar"; at: Date };

/**
 * What comes next: suhoor until Fajr, then iftar at Maghrib, then the next
 * day's suhoor. Null when no fast is coming (days before, and from the last
 * iftar on).
 */
export function nextFastMoment(
  now: Date,
  month: RamadanMonth,
  timesFor: (date: string) => FastTimes,
): FastMoment | null {
  const today = iso(now);
  const tomorrow = iso(addDays(noon(today), 1));
  const fasting = (date: string) => date >= month.start && date <= month.end;
  if (fasting(today)) {
    const { fajr, maghrib } = timesFor(today);
    if (now < fajr) return { kind: "suhoor", at: fajr };
    if (now < maghrib) return { kind: "iftar", at: maghrib };
  } else if (now < timesFor(today).maghrib) {
    // The first night begins at sunset, not in the morning before it.
    return null;
  }
  return fasting(tomorrow) ? { kind: "suhoor", at: timesFor(tomorrow).fajr } : null;
}

/**
 * The night we're in or heading to: which night of Ramadan it is (the night
 * comes before its day) and when its last third starts, counted from Maghrib
 * to Fajr. Null outside the month's nights.
 */
export function ramadanNight(
  now: Date,
  month: RamadanMonth,
  timesFor: (date: string) => FastTimes,
): { night: number; lastThird: Date; fajr: Date } | null {
  const today = iso(now);
  // Until Fajr it is still the night that started yesterday evening.
  const evening = now < timesFor(today).fajr ? iso(addDays(noon(today), -1)) : today;
  const morning = iso(addDays(noon(evening), 1));
  if (morning < month.start || morning > month.end) return null;
  const { maghrib } = timesFor(evening);
  const { fajr } = timesFor(morning);
  const third = (fajr.getTime() - maghrib.getTime()) / 3;
  return {
    night: differenceInCalendarDays(noon(morning), noon(month.start)) + 1,
    lastThird: new Date(fajr.getTime() - third),
    fajr,
  };
}

/* ------------------------------------------------------- what you log */

export type RamadanKey = "fasting" | "taraweeh" | "tahajjud" | "quran";

type RamadanItem = {
  key: RamadanKey;
  /** English name, also the translation key. */
  label: string;
  icon: string;
  color: string;
  /** Marks a habit made here; never shown translated. */
  marker: string;
  /** A habit you already had under one of these names is used instead. */
  names: string[];
};

export const RAMADAN_ITEMS: readonly RamadanItem[] = [
  {
    key: "fasting",
    label: "Fasting",
    icon: "sunrise",
    color: "chart-3",
    marker: "Ramadan · fasting",
    names: ["fasting", "صيام", "الصيام"],
  },
  {
    key: "taraweeh",
    label: "Taraweeh",
    icon: "moon",
    color: "chart-2",
    marker: "Ramadan · taraweeh",
    names: ["taraweeh", "tarawih", "تراويح", "التراويح", "صلاة التراويح"],
  },
  {
    key: "tahajjud",
    label: "Tahajjud",
    icon: "sparkles",
    color: "chart-4",
    marker: "Ramadan · tahajjud",
    names: ["tahajjud", "تهجد", "التهجد", "قيام الليل"],
  },
  {
    key: "quran",
    label: "Quran",
    icon: "book-open",
    color: "chart-1",
    marker: "Ramadan · quran",
    names: ["quran", "read quran", "قرآن", "القرآن", "ورد القرآن"],
  },
];

type HabitLike = Pick<Habit, "id" | "name" | "description" | "active">;

const isMarked = (habit: HabitLike, item: RamadanItem) => habit.description === item.marker;

/** The habit behind one of the four: the one made here first, else yours by name. */
export function ramadanHabit<H extends HabitLike>(habits: H[], key: RamadanKey): H | null {
  const item = RAMADAN_ITEMS.find((entry) => entry.key === key)!;
  return (
    habits.find((habit) => isMarked(habit, item)) ??
    habits.find((habit) => habit.active && item.names.includes(habit.name.trim().toLowerCase())) ??
    null
  );
}

/** Habits this tab made and that are still on, so they can rest after the month. */
export function habitsToRest<H extends HabitLike>(habits: H[]): H[] {
  return habits.filter(
    (habit) => habit.active && RAMADAN_ITEMS.some((item) => isMarked(habit, item)),
  );
}

export function newRamadanHabit(key: RamadanKey, name: string): HabitInput {
  const item = RAMADAN_ITEMS.find((entry) => entry.key === key)!;
  return {
    name,
    description: item.marker,
    frequency: "daily",
    target: 1,
    active: true,
    icon: item.icon,
    color: item.color,
    category: "spirit",
  };
}

/* ---------------------------------------------------------- the Quran */

/** Pages in the Madinah mushaf. */
export const QURAN_PAGES = 604;

/** The juz a Madinah-mushaf page is in. Two juz start a page earlier than the pattern. */
export function juzOf(page: number): number {
  if (page === 121) return 7;
  if (page === 201) return 11;
  return Math.min(30, Math.max(1, Math.floor((page - 2) / 20) + 1));
}

export function quranPage(enabled: readonly string[], year: number): number {
  const page = readFlag(enabled, year, "page") ?? 0;
  return page >= 0 && page <= QURAN_PAGES ? page : 0;
}

export function withQuranPage(enabled: readonly string[], year: number, page: number): string[] {
  return withFlag(enabled, year, "page", page || null);
}

/**
 * Pages a day that would finish the mushaf by the last day, today included.
 * Plain arithmetic, shown only while it's a pace someone might want: past two
 * juz a day it says nothing.
 */
export function pagesADay(page: number, month: RamadanMonth, today: string): number | null {
  const phase = ramadanPhase(month, today);
  if (phase.kind !== "during" || page <= 0 || page >= QURAN_PAGES) return null;
  const pace = Math.ceil((QURAN_PAGES - page) / (month.days - phase.day + 1));
  return pace <= 40 ? pace : null;
}

/* ------------------------------------------------------ phone reminder */

/** One notification before Fajr on each fasting day in the next week. */
export function suhoorReminders(args: {
  month: RamadanMonth;
  /** Minutes before Fajr; 0 is off. */
  minutes: number;
  now: number;
  timesFor: (date: string) => FastTimes;
  title: string;
  body: (fajr: Date) => string;
  days?: number;
}): Reminder[] {
  if (args.minutes <= 0) return [];
  const out: Reminder[] = [];
  for (let offset = 0; offset < (args.days ?? 7); offset++) {
    const date = iso(addDays(new Date(args.now), offset));
    if (date < args.month.start || date > args.month.end) continue;
    const { fajr } = args.timesFor(date);
    const at = fajr.getTime() - args.minutes * 60_000;
    if (at <= args.now) continue;
    out.push({
      id: `suhoor-${date}`,
      at,
      title: args.title,
      body: args.body(fajr),
      path: "/spirit?tab=ramadan",
      channel: "prayers",
    });
  }
  return out;
}
