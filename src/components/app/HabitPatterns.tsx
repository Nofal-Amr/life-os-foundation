import { useQuery } from "@tanstack/react-query";
import { Lightbulb } from "lucide-react";
import { useMemo } from "react";

import { EntityIcon } from "@/components/app/EntityIdentity";
import { ErrorState, LoadingState } from "@/components/app/States";
import {
  habitPatterns,
  patternsFrom,
  type HabitPattern,
  type Suggestion,
} from "@/data/habitPatterns";
import { habitLogsSinceQuery, type Habit } from "@/data/habits";
import { useModules } from "@/hooks/useModules";
import { usePreferences } from "@/hooks/usePreferences";
import { format } from "@/lib/dates";
import { t } from "@/lib/i18n";

/** A translated sentence with its figures put in. */
function say(sentence: string, values: Record<string, string | number>): string {
  return t(sentence).replace(/\{(\w+)\}/g, (_, name: string) => String(values[name] ?? ""));
}

/** 4 January 2026 was a Sunday. */
const weekdayName = (weekday: number) => format(new Date(2026, 0, 4 + weekday), "EEEE");

/**
 * My patterns: which habits you log most days, which weekday one goes quiet,
 * and whether you come back after a day without it. Counts only.
 */
export function HabitPatterns({ habits, today }: { habits: Habit[]; today: string }) {
  const logs = useQuery(habitLogsSinceQuery(patternsFrom(today)));
  const { weekStartsOn } = usePreferences();
  const { isEnabled } = useModules();
  const patterns = useMemo(
    () => habitPatterns(habits, logs.data ?? [], today, weekStartsOn),
    [habits, logs.data, today, weekStartsOn],
  );

  if (logs.isLoading) return <LoadingState />;
  if (logs.error) return <ErrorState error={logs.error} onRetry={() => logs.refetch()} />;

  const { most, some, early, back, suggestions } = patterns;

  const idea = (item: Suggestion) => {
    if (item.kind === "paused")
      return say(
        "{habit} was last logged {n} days ago. A two-minute version today is enough to pick it up again.",
        { habit: item.habit.name, n: item.days },
      );
    if (item.kind === "quietDay")
      return say(
        isEnabled("spirit")
          ? "{habit} is quiet on {day}. Tie it to something you already do that day, such as a prayer, or let that day be its day off."
          : "{habit} is quiet on {day}. Tie it to something you already do that day, or let that day be its day off.",
        { habit: item.habit.name, day: weekdayName(item.weekday) },
      );
    return say(
      "{a} of your {b} habits come and go. Archiving one for now leaves more room for the others, and its history stays.",
      { a: item.some, b: item.all },
    );
  };

  return (
    <div className="space-y-8">
      <p className="text-sm text-muted-foreground">
        {most.length || some.length
          ? t("From what you logged in the last 8 weeks, up to yesterday.")
          : t("Patterns show after two weeks of logs, or four for a weekly habit.")}
      </p>

      {most.length || some.length ? (
        <section className="space-y-2">
          <h2 className="section-title">{t("Coming back")}</h2>
          <p className="text-base">
            {back.of
              ? say("The day after a day without a habit, you came back {a} of {b} times.", {
                  a: back.done,
                  b: back.of,
                })
              : t("No day without a habit to come back from yet.")}
          </p>
        </section>
      ) : null}

      {suggestions.length ? (
        <section className="space-y-3">
          <h2 className="section-title">{t("Ideas to try")}</h2>
          <ul className="space-y-3 rounded-xl border border-border bg-card p-4">
            {suggestions.map((item) => (
              <li key={item.kind} className="flex gap-3 text-sm">
                <Lightbulb
                  className="mt-0.5 size-4 shrink-0 text-muted-foreground"
                  aria-hidden="true"
                />
                <span className="min-w-0">{idea(item)}</span>
              </li>
            ))}
          </ul>
        </section>
      ) : null}

      <Group title="Most days" items={most} />
      <Group title="Some days" items={some} />
      <Group title="Too early to say" items={early} />
    </div>
  );
}

function Group({ title, items }: { title: string; items: HabitPattern[] }) {
  if (!items.length) return null;
  return (
    <section className="space-y-3">
      <h2 className="section-title">{t(title)}</h2>
      <ul className="divide-y divide-border rounded-xl border border-border bg-card">
        {items.map((item) => (
          <li key={item.habit.id} className="flex gap-3 p-4">
            <EntityIcon
              icon={item.habit.icon}
              color={item.habit.color}
              containerClassName="size-8 shrink-0 rounded-lg"
              className="size-4"
            />
            <div className="min-w-0 flex-1 space-y-1">
              <p className="flex flex-wrap items-baseline justify-between gap-x-3">
                <span className="min-w-0 break-words text-sm font-medium" dir="auto">
                  {item.habit.name}
                </span>
                <span className="text-xs tabular-nums text-muted-foreground">
                  {say(item.habit.frequency === "daily" ? "{a} of {b} days" : "{a} of {b} weeks", {
                    a: item.logged.done,
                    b: item.logged.of,
                  })}
                </span>
              </p>
              {item.enough ? <Details item={item} /> : null}
            </div>
          </li>
        ))}
      </ul>
    </section>
  );
}

function Details({ item }: { item: HabitPattern }) {
  const { quietDay, back, longestPause, pausedFor } = item;
  const lines = [
    quietDay
      ? say("Quietest on {day}: {a} of {b}. Other days: {c} of {d}.", {
          day: weekdayName(quietDay.weekday),
          a: quietDay.on.done,
          b: quietDay.on.of,
          c: quietDay.others.done,
          d: quietDay.others.of,
        })
      : null,
    back.of
      ? say(
          longestPause > 1
            ? "Came back the next day {a} of {b} times. Longest pause: {n} days."
            : "Came back the next day {a} of {b} times.",
          { a: back.done, b: back.of, n: longestPause },
        )
      : null,
    pausedFor ? say("Last logged {n} days ago.", { n: pausedFor }) : null,
  ].filter(Boolean);
  return lines.map((line) => (
    <p key={line} className="text-xs text-muted-foreground">
      {line}
    </p>
  ));
}
