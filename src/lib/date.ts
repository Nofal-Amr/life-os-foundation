import { parseISO, startOfDay, startOfMonth, subDays } from "date-fns";
import { format } from "@/lib/dates";

export function todayISO(): string {
  return format(new Date(), "yyyy-MM-dd");
}

/**
 * Where a "last N days" read starts. The offline copy of a read is found by
 * its address, so the address must stay the same between visits: a time down
 * to the millisecond would never be found again. "month" keeps it the same
 * for a whole month, so it also opens offline on a later day.
 */
export function readsFrom(days: number, steady: "day" | "month" = "day", now = new Date()): string {
  const from = subDays(now, days);
  return (steady === "month" ? startOfMonth(from) : startOfDay(from)).toISOString();
}

export function formatDate(value?: string | null): string {
  if (!value) return "—";
  try {
    return format(parseISO(value), "d MMM yyyy");
  } catch {
    return value;
  }
}

export function formatDateTime(value?: string | null): string {
  if (!value) return "—";
  try {
    return format(new Date(value), "d MMM yyyy, HH:mm");
  } catch {
    return value;
  }
}

/** Convert a datetime-local input value to an ISO string. */
export function localInputToISO(value: string): string {
  return new Date(value).toISOString();
}

/** Convert an ISO string to a datetime-local input value. */
export function isoToLocalInput(value?: string | null): string {
  if (!value) return "";
  const d = new Date(value);
  const pad = (n: number) => String(n).padStart(2, "0");
  return `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}T${pad(d.getHours())}:${pad(d.getMinutes())}`;
}
