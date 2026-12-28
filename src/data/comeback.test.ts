import { beforeEach, describe, expect, it, vi } from "vitest";

import {
  backSince,
  closeComeback,
  comebackClosed,
  lastActiveDay,
  olderTasks,
  readVisits,
  recordVisit,
  rememberBack,
  setAsidePatch,
  smallSteps,
  visit,
} from "./comeback";
import type { Task } from "./tasks";

const TODAY = "2026-12-28";
let n = 0;
const task = (over: Partial<Task>): Task =>
  ({
    id: `t${++n}`,
    title: "Task",
    status: "todo",
    due_date: "2026-12-20",
    parent_task_id: null,
    estimated_minutes: null,
    energy: null,
    repeat: null,
    start_date: null,
    position: 0,
    created_at: "2026-12-01T10:00:00Z",
    ...over,
  }) as Task;

describe("backSince", () => {
  it("notices a gap of four days or more, not a weekend", () => {
    expect(backSince({ day: "2026-12-24", previous: null }, null, TODAY)).toBe(TODAY);
    expect(backSince({ day: "2026-12-25", previous: null }, null, TODAY)).toBeNull();
  });

  it("gives the same answer before and after today's visit is saved", () => {
    const before = { day: "2026-12-18", previous: "2026-12-17" };
    expect(backSince(before, null, TODAY)).toBe(TODAY);
    expect(backSince(visit(before, TODAY), null, TODAY)).toBe(TODAY);
  });

  it("isn't away when something was logged on another device", () => {
    expect(backSince({ day: "2026-12-10", previous: null }, "2026-12-27", TODAY)).toBeNull();
  });

  it("works on a new device from what was logged, and stays quiet for a new user", () => {
    expect(backSince({ day: TODAY, previous: null }, "2026-12-10", TODAY)).toBe(TODAY);
    expect(backSince({ day: TODAY, previous: null }, null, TODAY)).toBeNull();
    expect(backSince(null, null, TODAY)).toBeNull();
  });

  it("stays light for a week after coming back, then stops", () => {
    const visits = { day: "2026-12-27", previous: "2026-12-26", back: "2026-12-22" };
    expect(backSince(visits, "2026-12-27", TODAY)).toBe("2026-12-22");
    expect(backSince({ ...visits, back: "2026-12-21" }, "2026-12-27", TODAY)).toBeNull();
  });
});

describe("lastActiveDay", () => {
  it("takes the latest touch before today", () => {
    const rows = [
      { created_at: "2026-12-01T12:00:00Z", updated_at: "2026-12-15T12:00:00Z" },
      { created_at: "2026-12-10T12:00:00Z", completed_at: `${TODAY}T12:00:00Z` },
    ];
    expect(lastActiveDay(rows, TODAY)).toBe("2026-12-15");
    expect(lastActiveDay([], TODAY)).toBeNull();
  });
});

describe("saved visits", () => {
  beforeEach(() => {
    const saved = new Map<string, string>();
    vi.stubGlobal("localStorage", {
      getItem: (key: string) => saved.get(key) ?? null,
      setItem: (key: string, value: string) => void saved.set(key, value),
    });
    return () => vi.unstubAllGlobals();
  });

  it("keeps the day before, once a day, and the day of coming back", () => {
    recordVisit("2026-12-18");
    recordVisit(TODAY);
    recordVisit(TODAY);
    expect(readVisits()).toEqual({ day: TODAY, previous: "2026-12-18" });
    rememberBack(TODAY, TODAY);
    recordVisit("2026-12-29");
    expect(backSince(readVisits(), TODAY, "2026-12-29")).toBe(TODAY);
  });

  it("closes for this return only", () => {
    closeComeback(TODAY);
    expect(comebackClosed(TODAY)).toBe(true);
    expect(comebackClosed("2027-02-01")).toBe(false);
  });
});

describe("smallSteps", () => {
  it("starts with the smallest, by the user's own estimates and steps", () => {
    const long = task({ title: "Long", estimated_minutes: 120 });
    const plain = task({ title: "Plain" });
    const short = task({ title: "Short", estimated_minutes: 5 });
    const big = task({ title: "Big", estimated_minutes: 300 });
    const step = task({ title: "Open the file", parent_task_id: big.id, due_date: null });
    const order = smallSteps([long, plain, big, step, short], TODAY).map((s) => s.item.title);
    expect(order).toEqual(["Short", "Open the file", "Plain", "Long"]);
  });

  it("leaves out what can't be started now", () => {
    const list = [
      task({ status: "waiting" }),
      task({ status: "completed" }),
      task({ due_date: "2026-12-30" }),
      task({ due_date: null }),
    ];
    expect(smallSteps(list, TODAY)).toEqual([]);
  });
});

describe("setting older tasks aside", () => {
  it("lists open tasks dated before today only", () => {
    const old = task({});
    const step = task({ parent_task_id: old.id });
    const list = [old, step, task({ due_date: TODAY }), task({ status: "completed" })];
    expect(olderTasks(list, TODAY)).toEqual([old]);
  });

  it("takes the date off, and doesn't leave it unsorted on Today", () => {
    expect(setAsidePatch(task({ status: "inbox" }), TODAY)).toEqual({
      due_date: null,
      status: "todo",
    });
    expect(setAsidePatch(task({ status: "waiting" }), TODAY).status).toBe("waiting");
  });

  it("moves a repeating task to its next turn, on the same weekday", () => {
    const weekly = task({ repeat: "weekly", due_date: "2026-12-13" });
    expect(setAsidePatch(weekly, TODAY).due_date).toBe("2027-01-03");
    const daily = task({ repeat: "daily", due_date: "2026-12-13" });
    expect(setAsidePatch(daily, TODAY).due_date).toBe(TODAY);
  });
});
