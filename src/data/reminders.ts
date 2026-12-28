/**
 * Phone reminders, worked out here and handed to the Android app, which
 * schedules them as notifications (see src/lib/native.ts).
 */
import { addDays, parseISO } from "date-fns";
import { format } from "@/lib/dates";

import type { Reminder } from "@/lib/native";
import type { Task } from "./tasks";

export type ReminderSettings = {
  /** Prayer reminders. */
  enabled: boolean;
  leadMinutes: number;
  /** A second notification exactly at the prayer time ("Maghrib is now"). */
  atTime: boolean;
  /**
   * "Clutch": if a prayer still isn't logged 5 minutes before its time runs
   * out (sunrise for Fajr, the next prayer for the rest), one last nudge.
   */
  clutch: boolean;
  /** A daily summary of tasks due that day. */
  tasksEnabled: boolean;
  /** "HH:mm", local time. */
  taskTime: string;
  /** Morning azkar after Fajr and evening azkar after Asr, until they're read. */
  azkar: boolean;
  /** Minutes after Fajr / Asr. */
  azkarDelay: number;
  /** In Ramadan: minutes before Fajr for the suhoor reminder; 0 is off. */
  suhoor: number;
  /** "Drink some water" every waterEvery minutes between waterFrom and waterTo. */
  water: boolean;
  waterEvery: number;
  waterFrom: string;
  waterTo: string;
};

export const DEFAULT_REMINDERS: ReminderSettings = {
  enabled: true,
  leadMinutes: 10,
  atTime: true,
  clutch: true,
  tasksEnabled: true,
  taskTime: "09:00",
  azkar: true,
  azkarDelay: 20,
  suhoor: 0,
  water: false,
  waterEvery: 90,
  waterFrom: "09:00",
  waterTo: "22:00",
};

/**
 * Water reminders for today and tomorrow: every `every` minutes from `from`
 * to `to` (local "HH:mm"), only times still ahead.
 */
export function waterReminders(args: {
  every: number;
  from: string;
  to: string;
  now: number;
  days?: number;
}): { id: string; at: number }[] {
  const out: { id: string; at: number }[] = [];
  const every = Math.max(15, Math.round(args.every));
  const [fromH, fromM] = args.from.split(":").map(Number);
  const [toH, toM] = args.to.split(":").map(Number);
  const start = (fromH ?? 9) * 60 + (fromM ?? 0);
  const end = (toH ?? 22) * 60 + (toM ?? 0);
  if (end <= start) return out;
  for (let offset = 0; offset < (args.days ?? 2); offset++) {
    const day = new Date(args.now);
    day.setHours(0, 0, 0, 0);
    day.setDate(day.getDate() + offset);
    for (let minute = start; minute <= end; minute += every) {
      const at = day.getTime() + minute * 60_000;
      if (at <= args.now) continue;
      const stamp = new Date(at);
      out.push({
        id: `water-${stamp.getFullYear()}-${stamp.getMonth() + 1}-${stamp.getDate()}-${minute}`,
        at,
      });
    }
  }
  return out;
}

/** Tasks due (or, for today, overdue) and still open, top-level only. */
function openTasksFor(tasks: Task[], date: string, today: string): Task[] {
  return tasks.filter((task) => {
    if (task.parent_task_id && !task.due_date) return false;
    if (task.status === "completed" || task.status === "cancelled") return false;
    if (!task.due_date) return false;
    return date === today ? task.due_date <= today : task.due_date === date;
  });
}

/**
 * One notification per day for the next `days` days at `time`, listing what
 * is due. Days with nothing due get no notification; times already past are
 * skipped.
 */
export function taskReminders(args: {
  tasks: Task[];
  today: string;
  time: string;
  now: number;
  days?: number;
}): Reminder[] {
  const [hours = 9, minutes = 0] = args.time.split(":").map(Number);
  const reminders: Reminder[] = [];
  for (let offset = 0; offset < (args.days ?? 7); offset++) {
    const date = format(addDays(parseISO(args.today), offset), "yyyy-MM-dd");
    const at = parseISO(date);
    at.setHours(hours, minutes, 0, 0);
    if (at.getTime() <= args.now) continue;
    const due = openTasksFor(args.tasks, date, args.today);
    if (!due.length) continue;
    const names = due.slice(0, 3).map((task) => task.title);
    const more = due.length > 3 ? ` and ${due.length - 3} more` : "";
    reminders.push({
      id: `tasks-${date}`,
      at: at.getTime(),
      title: `${due.length} ${due.length === 1 ? "task" : "tasks"} due today`,
      body: `${names.join(", ")}${more}.`,
      path: "/week",
      channel: "tasks",
    });
  }
  return reminders;
}

/** A reminder at the exact time of each open task that has one, for the next `days` days. */
export function timedTaskReminders(args: {
  tasks: Task[];
  now: number;
  days?: number;
}): Reminder[] {
  const until = args.now + (args.days ?? 7) * 86_400_000;
  return args.tasks.flatMap((task) => {
    if (!task.due_date || !task.due_time) return [];
    if (task.status === "completed" || task.status === "cancelled") return [];
    const at = new Date(`${task.due_date}T${task.due_time.slice(0, 5)}:00`).getTime();
    if (!(at > args.now && at <= until)) return [];
    return [
      {
        id: `task-${task.id}-${at}`,
        at,
        title: task.title,
        body: "Task · now",
        path: "/tasks",
        channel: "tasks" as const,
      },
    ];
  });
}
