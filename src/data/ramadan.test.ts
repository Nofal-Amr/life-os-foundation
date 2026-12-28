import { addDays, format } from "date-fns";
import { describe, expect, it } from "vitest";

import { islamicDays } from "./holidays";
import {
  habitsToRest,
  juzOf,
  newRamadanHabit,
  nextFastMoment,
  pagesADay,
  quranPage,
  ramadanDates,
  ramadanHabit,
  ramadanInSight,
  ramadanMonth,
  ramadanNight,
  ramadanPhase,
  suhoorReminders,
  withQuranPage,
  withRamadanDates,
} from "./ramadan";

// Fajr at 5:00 and Maghrib at 18:00 every day, so the sums are easy to read.
const timesFor = (date: string) => ({
  fajr: new Date(`${date}T05:00:00`),
  maghrib: new Date(`${date}T18:00:00`),
});
const month = ramadanMonth("2027-02-10");

describe("the month", () => {
  it("finds the next Ramadan from any day of the year", () => {
    // 1 Ramadan 1448 is 8 February 2027 in Umm al-Qura, a month of 29 days.
    const expected = { year: 1448, start: "2027-02-08", end: "2027-03-08", days: 29, shift: 0 };
    for (const day of ["2026-04-20", "2026-09-01", "2026-12-28", "2027-02-08", "2027-03-22"])
      expect(ramadanMonth(day)).toEqual(expected);
    expect(ramadanMonth("2027-03-23").year).toBe(1449);
  });

  it("matches a day-by-day search over ten years", () => {
    for (let year = 2027; year < 2037; year++) {
      const first = islamicDays(year).find((day) => day.name === "Ramadan begins")!.date;
      const eve = format(addDays(new Date(`${first}T12:00:00`), -1), "yyyy-MM-dd");
      expect(ramadanMonth(eve).start).toBe(first);
    }
  });

  it("moves with the sighting, for that year only", () => {
    const enabled = withRamadanDates(["spirit"], 1448, 1, 30);
    expect(ramadanMonth("2027-02-10", enabled)).toMatchObject({
      start: "2027-02-09",
      end: "2027-03-10",
      days: 30,
      shift: 1,
    });
    expect(ramadanMonth("2027-12-01", enabled)).toMatchObject({ year: 1449, shift: 0 });
    expect(withRamadanDates(enabled, 1448, 0, 29)).toEqual(["spirit", "ramadan:1448:days:29"]);
  });

  it("knows before, during and after", () => {
    expect(ramadanPhase(month, "2026-12-28")).toEqual({ kind: "before", daysUntil: 42 });
    expect(ramadanPhase(month, "2027-02-08")).toEqual({ kind: "during", day: 1 });
    expect(ramadanPhase(month, "2027-03-08")).toEqual({ kind: "during", day: 29 });
    expect(ramadanPhase(month, "2027-03-09")).toEqual({ kind: "after", daysSince: 1 });
    expect(ramadanInSight(month, "2026-12-28")).toBe(true);
    expect(ramadanInSight(month, "2026-11-01")).toBe(false);
    expect(ramadanDates(month)).toHaveLength(29);
  });
});

describe("the day", () => {
  const next = (at: string) => nextFastMoment(new Date(at), month, timesFor);

  it("goes suhoor, iftar, next suhoor", () => {
    expect(next("2027-02-10T04:00:00")).toEqual({
      kind: "suhoor",
      at: new Date("2027-02-10T05:00:00"),
    });
    expect(next("2027-02-10T12:00:00")).toEqual({
      kind: "iftar",
      at: new Date("2027-02-10T18:00:00"),
    });
    expect(next("2027-02-10T21:00:00")).toEqual({
      kind: "suhoor",
      at: new Date("2027-02-11T05:00:00"),
    });
  });

  it("starts at the first sunset and ends at the last iftar", () => {
    expect(next("2027-02-07T12:00:00")).toBeNull();
    expect(next("2027-02-07T19:00:00")?.kind).toBe("suhoor");
    expect(next("2027-03-08T17:00:00")?.kind).toBe("iftar");
    expect(next("2027-03-08T19:00:00")).toBeNull();
  });

  it("counts the night before its day, and its last third", () => {
    // 18:00 to 05:00 is 11 hours; the last third starts 3 h 40 min before Fajr.
    const evening = ramadanNight(new Date("2027-02-27T20:00:00"), month, timesFor);
    expect(evening).toMatchObject({ night: 21, lastThird: new Date("2027-02-28T01:20:00") });
    const later = ramadanNight(new Date("2027-02-28T02:00:00"), month, timesFor);
    expect(later?.night).toBe(21);
    expect(ramadanNight(new Date("2027-02-07T20:00:00"), month, timesFor)?.night).toBe(1);
    expect(ramadanNight(new Date("2027-03-08T20:00:00"), month, timesFor)).toBeNull();
  });
});

describe("what you log", () => {
  const habit = (name: string, description: string | null = null, active = true) => ({
    id: name,
    name,
    description,
    active,
  });

  it("uses a habit you already have, and its own one first", () => {
    expect(ramadanHabit([habit("Read 10 pages")], "quran")).toBeNull();
    expect(ramadanHabit([habit("ورد القرآن")], "quran")?.id).toBe("ورد القرآن");
    const made = newRamadanHabit("quran", "Quran");
    const own = habit("My wird", made.description);
    expect(ramadanHabit([habit("Quran"), own], "quran")).toBe(own);
  });

  it("finds last year's resting one, but not a stranger that was archived", () => {
    const { description } = newRamadanHabit("fasting", "صيام");
    expect(ramadanHabit([habit("صيام", description, false)], "fasting")).not.toBeNull();
    expect(ramadanHabit([habit("Fasting", null, false)], "fasting")).toBeNull();
  });

  it("offers to rest only the habits made here", () => {
    const { description } = newRamadanHabit("taraweeh", "Taraweeh");
    const made = habit("Taraweeh", description);
    expect(habitsToRest([made, habit("Tahajjud")])).toEqual([made]);
  });
});

describe("the Quran", () => {
  it("knows where each juz starts", () => {
    expect(
      [1, 21, 22, 41, 42, 120, 121, 141, 142, 200, 201, 221, 222, 582, 604].map(juzOf),
    ).toEqual([1, 1, 2, 2, 3, 6, 7, 7, 8, 10, 11, 11, 12, 30, 30]);
  });

  it("keeps the page per year", () => {
    const enabled = withQuranPage(withQuranPage(["spirit"], 1448, 50), 1448, 120);
    expect(enabled).toEqual(["spirit", "ramadan:1448:page:120"]);
    expect(quranPage(enabled, 1448)).toBe(120);
    expect(quranPage(enabled, 1449)).toBe(0);
  });

  it("gives a pace only while it is a gentle one", () => {
    // Day 10 of 29 leaves 20 days with today: 484 / 20.
    expect(pagesADay(120, month, "2027-02-17")).toBe(25);
    expect(pagesADay(0, month, "2027-02-17")).toBeNull();
    expect(pagesADay(604, month, "2027-02-17")).toBeNull();
    expect(pagesADay(20, month, "2027-03-07")).toBeNull();
    expect(pagesADay(120, month, "2026-12-28")).toBeNull();
  });
});

describe("the suhoor reminder", () => {
  const run = (now: string, minutes = 45) =>
    suhoorReminders({
      month,
      minutes,
      now: new Date(now).getTime(),
      timesFor,
      title: "Suhoor",
      body: () => "",
    }).map((item) => [item.id, new Date(item.at)]);

  it("rings before Fajr on fasting days only", () => {
    const list = run("2027-02-06T12:00:00");
    expect(list).toHaveLength(5);
    expect(list[0]).toEqual(["suhoor-2027-02-08", new Date("2027-02-08T04:15:00")]);
    expect(run("2027-03-08T12:00:00")).toEqual([]);
    expect(run("2027-02-10T12:00:00", 0)).toEqual([]);
  });
});
