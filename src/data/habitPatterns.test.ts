import { addDays, format, parseISO } from "date-fns";
import { describe, expect, it } from "vitest";

import { habitPattern, habitPatterns } from "./habitPatterns";
import type { Habit } from "./habits";

const today = "2026-12-28"; // A Monday.
const day = (back: number) => format(addDays(parseISO(today), -back), "yyyy-MM-dd");
const habit = (id: string, over: Partial<Habit> = {}): Habit =>
  ({
    id,
    name: id,
    frequency: "daily",
    active: true,
    created_at: "2026-01-01T12:00:00Z",
    ...over,
  }) as Habit;
/** Logs for the days (counted back from today) that pass the test. */
const logs = (id: string, test: (back: number, weekday: number) => boolean, from = 56) =>
  Array.from({ length: from }, (_, i) => i + 1)
    .filter((back) => test(back, parseISO(day(back)).getDay()))
    .map((back) => ({ habit_id: id, log_date: day(back) }));

describe("habitPattern", () => {
  it("counts the days logged up to yesterday, not today", () => {
    const pattern = habitPattern(
      habit("a"),
      logs("a", (back) => back % 2 === 0),
      today,
    );
    expect(pattern.logged).toEqual({ done: 28, of: 56 });
  });

  it("starts counting when the habit began", () => {
    const pattern = habitPattern(
      habit("a", { created_at: `${day(10)}T12:00:00Z` }),
      logs("a", () => true, 10),
      today,
    );
    expect(pattern.logged).toEqual({ done: 10, of: 10 });
    expect(pattern.enough).toBe(false);
  });

  it("finds the weekday it's quietest, and says nothing when no day stands out", () => {
    const thursdaysOff = habitPattern(
      habit("a"),
      logs("a", (_back, weekday) => weekday !== 4),
      today,
    );
    expect(thursdaysOff.quietDay).toEqual({
      weekday: 4,
      on: { done: 0, of: 8 },
      others: { done: 48, of: 48 },
    });
    expect(
      habitPattern(
        habit("a"),
        logs("a", () => true),
        today,
      ).quietDay,
    ).toBeNull();
  });

  it("counts coming back the day after, and the longest pause", () => {
    // Without it: day 5 (back on 4), and days 20 to 23 (not back on 22).
    const pattern = habitPattern(
      habit("a"),
      logs("a", (back) => back !== 5 && !(back >= 20 && back <= 23)),
      today,
    );
    expect(pattern.back).toEqual({ done: 1, of: 2 });
    expect(pattern.longestPause).toBe(4);
    expect(pattern.pausedFor).toBeNull();
  });

  it("doesn't count yesterday as not coming back", () => {
    expect(
      habitPattern(
        habit("a"),
        logs("a", (back) => back > 1),
        today,
      ).back.of,
    ).toBe(0);
  });

  it("counts whole weeks for a weekly habit", () => {
    const pattern = habitPattern(
      habit("a", { frequency: "weekly" }),
      logs("a", (back, weekday) => weekday === 5 && back > 14),
      today,
    );
    expect(pattern.logged).toEqual({ done: 5, of: 7 });
    expect(pattern.quietDay).toBeNull();
  });
});

describe("habitPatterns", () => {
  it("groups by more or less than half the days, and leaves new and archived ones out", () => {
    const result = habitPatterns(
      [
        habit("often"),
        habit("sometimes"),
        habit("new", { created_at: `${day(3)}T12:00:00Z` }),
        habit("old", { active: false }),
      ],
      [...logs("often", () => true), ...logs("sometimes", (back) => back % 3 === 0)],
      today,
    );
    expect(result.most.map((item) => item.habit.id)).toEqual(["often"]);
    expect(result.some.map((item) => item.habit.id)).toEqual(["sometimes"]);
    expect(result.early.map((item) => item.habit.id)).toEqual(["new"]);
  });

  it("suggests a way back into a paused habit first", () => {
    const result = habitPatterns(
      [habit("read"), habit("walk")],
      [...logs("read", (back) => back >= 9), ...logs("walk", (_back, weekday) => weekday !== 4)],
      today,
    );
    expect(result.suggestions).toMatchObject([
      { kind: "paused", days: 9 },
      { kind: "quietDay", weekday: 4 },
    ]);
  });

  it("suggests nothing when there is nothing to say", () => {
    expect(
      habitPatterns(
        [habit("a")],
        logs("a", () => true),
        today,
      ).suggestions,
    ).toEqual([]);
    expect(habitPatterns([], [], today).suggestions).toEqual([]);
  });
});
