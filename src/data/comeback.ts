/**
 * Coming back after days away: Today offers one small thing to start with,
 * and the older tasks wait to the side instead of being listed.
 *
 * "Away" is read from two facts: the last day Life OS was opened on this
 * device, and the last day anything was logged on any device. Nothing is
 * moved or deleted unless the user asks.
 */
import { differenceInCalendarDays, parseISO } from "date-fns";

import {
  firstOpenStep,
  isOpen,
  nextRepeatDate,
  notStartedYet,
  topLevelTasks,
  updateTask,
  type Task,
  type TaskRepeat,
} from "@/data/tasks";
import { format } from "@/lib/dates";

/** Calendar days since the last visit. Four, so a weekend off is just a weekend. */
export const AWAY_DAYS = 4;
/** One or two older tasks aren't a pile; Today shows those as usual. */
export const MIN_OLDER = 3;
/** The light Today stays this many days, so the pile isn't back the next morning. */
export const LIGHT_DAYS = 7;

export type Visits = {
  /** The last day Life OS was opened here. */
  day: string;
  /** The day it was opened before that. */
  previous: string | null;
  /** The day the user came back, while Today is still light. */
  back?: string | null;
};

const daysBetween = (from: string, to: string) =>
  differenceInCalendarDays(parseISO(to), parseISO(from));

/** The visits after opening Life OS on `today`. */
export function visit(visits: Visits | null, today: string): Visits {
  if (!visits) return { day: today, previous: null };
  if (visits.day >= today) return visits;
  return { ...visits, day: today, previous: visits.day };
}

type Dated = {
  created_at?: string | null;
  updated_at?: string | null;
  completed_at?: string | null;
};

/** The last local day before `today` on which any of these rows was touched. */
export function lastActiveDay(rows: Dated[], today: string): string | null {
  let last: string | null = null;
  for (const row of rows) {
    for (const at of [row.created_at, row.updated_at, row.completed_at]) {
      if (!at) continue;
      const day = format(new Date(at), "yyyy-MM-dd");
      if (day < today && (!last || day > last)) last = day;
    }
  }
  return last;
}

/** The day the user came back, while Today should stay light; otherwise null. */
export function backSince(
  visits: Visits | null,
  lastActive: string | null,
  today: string,
): string | null {
  const seen = visits ? visit(visits, today) : null;
  if (seen?.back && daysBetween(seen.back, today) < LIGHT_DAYS) return seen.back;
  const known = [seen?.previous, lastActive].filter((day): day is string => !!day).sort();
  const last = known.at(-1);
  return last && daysBetween(last, today) >= AWAY_DAYS ? today : null;
}

/** Open top-level tasks dated before today, the most recent first. */
export function olderTasks(tasks: Task[], today: string): Task[] {
  return topLevelTasks(tasks)
    .filter((task) => isOpen(task) && !!task.due_date && task.due_date < today)
    .sort((a, b) => (b.due_date ?? "").localeCompare(a.due_date ?? ""));
}

export type SmallStep = { item: Task; parent: Task };

/** Small when it says so, or when it's already one step of something bigger. */
function sizeRank({ item, parent }: SmallStep): number {
  const minutes = item.estimated_minutes;
  if (minutes != null) return minutes <= 15 ? 0 : 2;
  return item.id !== parent.id ? 0 : 1;
}

/**
 * What to start with, smallest first, from tasks dated today or before. Size
 * comes only from the user's own estimate, steps and energy. Tasks waiting on
 * someone else are left out: there's nothing to start.
 */
export function smallSteps(tasks: Task[], today: string): SmallStep[] {
  return topLevelTasks(tasks)
    .filter(
      (task) =>
        isOpen(task) &&
        task.status !== "waiting" &&
        !!task.due_date &&
        task.due_date <= today &&
        !notStartedYet(task, today),
    )
    .map((parent) => ({ parent, item: firstOpenStep(tasks, parent.id) ?? parent }))
    .sort(
      (a, b) =>
        sizeRank(a) - sizeRank(b) ||
        (a.item.estimated_minutes ?? 15) - (b.item.estimated_minutes ?? 15) ||
        (a.parent.energy ?? 2) - (b.parent.energy ?? 2) ||
        (b.parent.due_date ?? "").localeCompare(a.parent.due_date ?? ""),
    );
}

/**
 * Setting an older task aside: its old date comes off, and it stays in Tasks.
 * A repeating one goes to its next turn instead, so it keeps its rhythm.
 */
export function setAsidePatch(
  task: Task,
  today: string,
): { due_date: string | null; status: Task["status"] } {
  if (task.repeat && task.due_date) {
    let next = task.due_date;
    while (next < today) next = nextRepeatDate(next, task.repeat as TaskRepeat);
    return { due_date: next, status: task.status };
  }
  // An unsorted task with no date would come straight back to Today.
  return { due_date: null, status: task.status === "inbox" ? "todo" : task.status };
}

/** Sets the tasks aside; returns them as they were, for undo. */
export async function setAside(tasks: Task[], today: string): Promise<Task[]> {
  await Promise.all(tasks.map((task) => updateTask(task.id, setAsidePatch(task, today))));
  return tasks;
}

export async function undoSetAside(previous: Task[]): Promise<void> {
  await Promise.all(
    previous.map((task) => updateTask(task.id, { due_date: task.due_date, status: task.status })),
  );
}

/* Kept on this device only. */

const VISITS_KEY = "lifeos:visits";
const DISMISSED_KEY = "lifeos:comeback-closed";

export function readVisits(): Visits | null {
  try {
    const saved = JSON.parse(localStorage.getItem(VISITS_KEY) ?? "null") as Visits | null;
    return typeof saved?.day === "string" ? saved : null;
  } catch {
    return null;
  }
}

function write(key: string, value: string) {
  try {
    localStorage.setItem(key, value);
  } catch {
    // Private mode or full storage: Today just shows as usual.
  }
}

export function recordVisit(today: string): void {
  write(VISITS_KEY, JSON.stringify(visit(readVisits(), today)));
}

/** Remembers the day the user came back, so the next days stay light too. */
export function rememberBack(back: string, today: string): void {
  write(VISITS_KEY, JSON.stringify({ ...visit(readVisits(), today), back }));
}

/** "Show my whole Today": not offered again for this return. */
export function closeComeback(back: string): void {
  write(DISMISSED_KEY, back);
}

export function comebackClosed(back: string): boolean {
  try {
    return localStorage.getItem(DISMISSED_KEY) === back;
  } catch {
    return false;
  }
}
