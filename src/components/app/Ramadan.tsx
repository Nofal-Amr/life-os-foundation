import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import { Link } from "@tanstack/react-router";
import { addDays } from "date-fns";
import { Check, Moon } from "lucide-react";
import { useEffect, useMemo, useState } from "react";
import { toast } from "sonner";

import { EntityIcon } from "@/components/app/EntityIdentity";
import { FormDialog } from "@/components/app/FormDialog";
import { SuhoorReminderSettings } from "@/components/app/PrayerReminders";
import { ErrorState, LoadingState } from "@/components/app/States";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import { Label } from "@/components/ui/label";
import {
  createHabit,
  habitKeys,
  habitLogsSinceQuery,
  habitsQuery,
  logHabit,
  unlogHabit,
  updateHabit,
} from "@/data/habits";
import { preferencesKeys, savePreferences } from "@/data/preferences";
import {
  QURAN_PAGES,
  RAMADAN_ITEMS,
  habitsToRest,
  juzOf,
  newRamadanHabit,
  nextFastMoment,
  pagesADay,
  quranPage,
  ramadanDates,
  ramadanHabit,
  ramadanMonth,
  ramadanNight,
  ramadanPhase,
  withQuranPage,
  withRamadanDates,
  type RamadanKey,
  type RamadanMonth,
} from "@/data/ramadan";
import { prayerSettingsQuery } from "@/data/spirit";
import { useModules } from "@/hooks/useModules";
import { usePreferences } from "@/hooks/usePreferences";
import { todayISO } from "@/lib/date";
import { format } from "@/lib/dates";
import { getLang, t, useT } from "@/lib/i18n";
import { prayerTimesFor } from "@/lib/prayer";
import { timeLeft } from "@/lib/prayerClock";
import { toError } from "@/lib/supabase-helpers";
import { cn } from "@/lib/utils";

const noon = (date: string) => new Date(`${date}T12:00:00`);

/** The time now, refreshed every half minute. */
function useNow() {
  const [now, setNow] = useState(() => new Date());
  useEffect(() => {
    const id = window.setInterval(() => setNow(new Date()), 30_000);
    return () => window.clearInterval(id);
  }, []);
  return now;
}

/** The month and the prayer times for any day, or null times with no location. */
function useRamadan() {
  const now = useNow();
  const today = format(now, "yyyy-MM-dd");
  const { enabled } = useModules();
  const month = useMemo(() => ramadanMonth(today, enabled), [today, enabled]);
  const config = useQuery(prayerSettingsQuery()).data;
  const timesFor =
    config?.latitude != null && config.longitude != null
      ? (date: string) =>
          prayerTimesFor(
            Number(config.latitude),
            Number(config.longitude),
            config.calc_method,
            config.asr_school,
            date,
          )
      : null;
  return { now, today, enabled, month, timesFor };
}

const momentLabel = (kind: "suhoor" | "iftar") => t(kind === "suhoor" ? "Suhoor ends" : "Iftar");

/** "in 3 h 20 min" / "بعد ٣ س ٢٠ د". */
function untilText(at: Date, now: Date) {
  const lang = getLang();
  return `${lang === "ar" ? "بعد" : "in"} ${timeLeft(at.getTime() - now.getTime(), lang)}`;
}

/* ---------------------------------------------------------------- Today */

/** One line on Today while Ramadan is on: the day, and suhoor or iftar next. */
export function RamadanToday({ className }: { className?: string }) {
  useT();
  const { now, today, month, timesFor } = useRamadan();
  const { fmtTime } = usePreferences();
  const phase = ramadanPhase(month, today);
  const next = timesFor ? nextFastMoment(now, month, timesFor) : null;
  if (phase.kind !== "during" && !next) return null;
  return (
    <Link
      to="/spirit"
      search={{ tab: "ramadan" }}
      className={cn("stat-card flex min-h-14 items-center gap-3 p-4", className)}
    >
      <Moon className="size-5 shrink-0 text-muted-foreground" aria-hidden="true" />
      <span className="min-w-0 flex-1 text-sm">
        <span className="block font-semibold">
          {phase.kind === "during"
            ? `${t("Ramadan")} · ${t("Day")} ${phase.day}`
            : t("The first night of Ramadan")}
        </span>
        {next ? (
          <span className="block tabular-nums text-muted-foreground">
            {`${momentLabel(next.kind)} ${untilText(next.at, now)} · ${fmtTime(next.at)}`}
          </span>
        ) : null}
      </span>
    </Link>
  );
}

/* ------------------------------------------------------------------ tab */

export function RamadanTab() {
  useT();
  const { now, today, enabled, month, timesFor } = useRamadan();
  const queryClient = useQueryClient();
  const phase = ramadanPhase(month, today);
  const [picked, setPicked] = useState<string | null>(null);
  const [datesOpen, setDatesOpen] = useState(false);

  // A change to the month's dates or the page in the Quran, kept with the area choices.
  const save = useMutation({
    mutationFn: (next: string[]) => savePreferences({ enabled_modules: next }),
    onSuccess: () => queryClient.invalidateQueries({ queryKey: preferencesKeys.current }),
    onError: (error) => toast.error(toError(error).message),
  });

  // Taraweeh starts on the evening before the first fast, so that day can be logged too.
  const canLog = phase.kind !== "before" || phase.daysUntil === 1;
  const latest = today > month.end ? month.end : today;
  const date = picked && picked >= month.start && picked <= latest ? picked : latest;

  return (
    <div className="space-y-5">
      <MonthCard
        now={now}
        today={today}
        month={month}
        timesFor={timesFor}
        onDates={() => setDatesOpen(true)}
      />
      {canLog ? <DayLog date={date} today={today} month={month} onPick={setPicked} /> : null}
      <QuranCard
        key={month.year}
        today={today}
        month={month}
        page={quranPage(enabled, month.year)}
        saving={save.isPending}
        onSave={(page) => save.mutate(withQuranPage(enabled, month.year, page))}
      />
      {phase.kind === "after" ? <RestHabits /> : <SuhoorReminderSettings />}
      {datesOpen ? (
        <DatesDialog
          month={month}
          pending={save.isPending}
          onClose={() => setDatesOpen(false)}
          onSave={(shift, days) =>
            save.mutate(withRamadanDates(enabled, month.year, shift, days), {
              onSuccess: () => setDatesOpen(false),
            })
          }
        />
      ) : null}
    </div>
  );
}

function MonthCard({
  now,
  today,
  month,
  timesFor,
  onDates,
}: {
  now: Date;
  today: string;
  month: RamadanMonth;
  timesFor: ((date: string) => { fajr: Date; maghrib: Date }) | null;
  onDates: () => void;
}) {
  const { fmtTime, fmtDate } = usePreferences();
  const phase = ramadanPhase(month, today);
  const next = timesFor ? nextFastMoment(now, month, timesFor) : null;
  const night = timesFor ? ramadanNight(now, month, timesFor) : null;
  // Before the month, the first day's times; in it, the fast you're in or heading to.
  const shown = next
    ? format(next.at, "yyyy-MM-dd")
    : phase.kind === "during"
      ? today
      : month.start;
  const times = timesFor && phase.kind !== "after" ? timesFor(shown) : null;
  const eid = format(addDays(noon(month.end), 1), "yyyy-MM-dd");

  return (
    <section className="stat-card space-y-4 p-4 sm:p-5">
      <div>
        <h2 className="text-lg font-semibold">
          {phase.kind === "during"
            ? `${t("Ramadan")} · ${t("Day")} ${phase.day}`
            : phase.kind === "after"
              ? t("Ramadan has ended")
              : phase.daysUntil === 1
                ? t("Ramadan starts tomorrow")
                : `${t("Days until Ramadan")}: ${phase.daysUntil}`}
        </h2>
        {next ? (
          <p className="mt-1 text-base tabular-nums" aria-live="polite">
            <span className="font-semibold">{momentLabel(next.kind)}</span>{" "}
            {untilText(next.at, now)}
          </p>
        ) : null}
      </div>

      {times ? (
        <dl className="grid grid-cols-2 gap-3 text-sm sm:grid-cols-4">
          <Fact label={t("Suhoor until")} value={fmtTime(times.fajr)} />
          <Fact label={t("Iftar")} value={fmtTime(times.maghrib)} />
          <Fact
            label={t("Fasting time")}
            value={timeLeft(times.maghrib.getTime() - times.fajr.getTime(), getLang())}
          />
          {night ? (
            <Fact label={t("Last third of the night")} value={fmtTime(night.lastThird)} />
          ) : null}
        </dl>
      ) : null}
      {phase.kind === "before" && times ? (
        <p className="text-xs text-muted-foreground">{t("Times for the first day.")}</p>
      ) : null}
      {night ? (
        <p className="text-sm text-muted-foreground">
          {`${t("Tonight is night")} ${night.night}`}
          {night.night >= 21 ? ` · ${t("The last ten nights")}` : ""}
        </p>
      ) : null}

      {!timesFor ? (
        <p className="text-sm">
          <Link
            to="/settings"
            search={{ section: "prayer" }}
            className="underline underline-offset-2"
          >
            {t("Set your location to see suhoor and iftar times")}
          </Link>
        </p>
      ) : null}

      {phase.kind === "during" && next?.kind === "iftar" ? (
        <p dir="rtl" lang="ar" className="font-arabic text-lg leading-loose">
          ذهب الظمأ، وابتلت العروق، وثبت الأجر إن شاء الله
        </p>
      ) : null}

      <p className="flex flex-wrap items-center justify-between gap-2 text-xs text-muted-foreground">
        <span>
          {`${t("First day")} ${fmtDate(month.start)} · ${t("Eid")} ${fmtDate(eid)}. ${t("Expected dates; the moon sighting can move them by a day.")}`}
        </span>
        <button
          type="button"
          onClick={onDates}
          className="min-h-9 underline underline-offset-2 hover:text-foreground"
        >
          {t("Change the dates")}
        </button>
      </p>
    </section>
  );
}

function Fact({ label, value }: { label: string; value: string }) {
  return (
    <div>
      <dt className="text-xs text-muted-foreground">{label}</dt>
      <dd className="text-base font-medium tabular-nums">{value}</dd>
    </div>
  );
}

function DatesDialog({
  month,
  pending,
  onClose,
  onSave,
}: {
  month: RamadanMonth;
  pending: boolean;
  onClose: () => void;
  onSave: (shift: number, days: number) => void;
}) {
  const { fmtDate } = usePreferences();
  const [shift, setShift] = useState(month.shift);
  const [days, setDays] = useState(month.days);
  const calculated = addDays(noon(month.start), -month.shift);
  const select = "h-11 w-full rounded-lg border border-border bg-card px-2 text-sm";
  return (
    <FormDialog
      open
      onOpenChange={(open) => (open ? undefined : onClose())}
      title={t("Ramadan dates")}
      description={t("Set them to what was announced where you are.")}
      pending={pending}
      onSubmit={() => onSave(shift, days)}
    >
      <div className="space-y-2">
        <Label htmlFor="ramadan-start">{t("First day")}</Label>
        <select
          id="ramadan-start"
          className={select}
          value={shift}
          onChange={(event) => setShift(Number(event.target.value))}
        >
          {[-1, 0, 1].map((value) => (
            <option key={value} value={value}>
              {fmtDate(format(addDays(calculated, value), "yyyy-MM-dd"))}
            </option>
          ))}
        </select>
      </div>
      <div className="space-y-2">
        <Label htmlFor="ramadan-days">{t("Days in the month")}</Label>
        <select
          id="ramadan-days"
          className={select}
          value={days}
          onChange={(event) => setDays(Number(event.target.value))}
        >
          <option value={29}>29</option>
          <option value={30}>30</option>
        </select>
      </div>
    </FormDialog>
  );
}

/* ------------------------------------------------------------- the log */

/**
 * The four things to log for one day, and the month to choose the day from.
 * A tick makes the habit the first time. An unticked day is just empty.
 */
function DayLog({
  date,
  today,
  month,
  onPick,
}: {
  date: string;
  today: string;
  month: RamadanMonth;
  onPick: (date: string) => void;
}) {
  const queryClient = useQueryClient();
  const { fmtDate } = usePreferences();
  const habits = useQuery(habitsQuery());
  const from = format(addDays(noon(month.start), -1), "yyyy-MM-dd");
  const logs = useQuery(habitLogsSinceQuery(from));

  const toggle = useMutation({
    mutationFn: async ({ key, done }: { key: RamadanKey; done: boolean }) => {
      const item = RAMADAN_ITEMS.find((entry) => entry.key === key)!;
      let habit = ramadanHabit(habits.data ?? [], key);
      if (done) return habit ? unlogHabit(habit.id, date) : undefined;
      if (!habit) habit = await createHabit(newRamadanHabit(key, t(item.label)));
      else if (!habit.active) await updateHabit(habit.id, { active: true });
      await logHabit(habit!.id, date);
    },
    onError: (error) => toast.error(toError(error).message),
    // Both keys settle before the button frees up, so a habit is never made twice.
    onSettled: () =>
      Promise.all([
        queryClient.invalidateQueries({ queryKey: habitKeys.all }),
        queryClient.invalidateQueries({ queryKey: habitKeys.logs }),
      ]),
  });

  if (habits.isLoading || logs.isLoading) return <LoadingState rows={3} />;
  if (habits.error || logs.error)
    return (
      <ErrorState
        error={habits.error ?? logs.error}
        onRetry={() => {
          void habits.refetch();
          void logs.refetch();
        }}
      />
    );

  const datesOf = (key: RamadanKey) => {
    const habit = ramadanHabit(habits.data ?? [], key);
    return new Set(
      (logs.data ?? []).filter((log) => log.habit_id === habit?.id).map((log) => log.log_date),
    );
  };
  const logged = Object.fromEntries(
    RAMADAN_ITEMS.map((item) => [item.key, datesOf(item.key)]),
  ) as Record<RamadanKey, Set<string>>;
  const dates = ramadanDates(month);
  const inMonth = (key: RamadanKey) => dates.filter((day) => logged[key].has(day)).length;

  return (
    <section className="space-y-3" aria-label={t("Your Ramadan")}>
      <h2 className="section-title">{date === today ? t("Today") : fmtDate(date)}</h2>
      <ul className="grid gap-2 sm:grid-cols-2">
        {RAMADAN_ITEMS.map((item) => {
          const pending = toggle.isPending && toggle.variables.key === item.key;
          const done = pending ? !toggle.variables.done : logged[item.key].has(date);
          const count = inMonth(item.key);
          return (
            <li key={item.key}>
              <button
                type="button"
                aria-pressed={done}
                disabled={toggle.isPending}
                onClick={() => toggle.mutate({ key: item.key, done })}
                className="system-card flex min-h-14 w-full items-center gap-3 px-4 py-2 text-start transition-[scale,background-color] duration-150 ease-out hover:bg-accent active:scale-[0.99]"
              >
                <EntityIcon icon={item.icon} color={item.color} />
                <span className="min-w-0 flex-1">
                  <span className="block truncate text-sm font-medium">{t(item.label)}</span>
                  {count ? (
                    <span className="block text-xs tabular-nums text-muted-foreground">
                      {`${t("Days logged")}: ${count}`}
                    </span>
                  ) : null}
                </span>
                <span
                  aria-hidden="true"
                  className={cn(
                    "flex size-7 shrink-0 items-center justify-center rounded-full border",
                    done ? "border-primary bg-primary text-primary-foreground" : "border-border",
                  )}
                >
                  {done ? <Check className="size-4" /> : null}
                </span>
              </button>
            </li>
          );
        })}
      </ul>

      {today >= month.start ? (
        <div className="stat-card space-y-3 p-4">
          <p className="text-xs text-muted-foreground">
            {t("Tap a day to fill it in. A check means you logged a fast.")}
          </p>
          <div className="grid grid-cols-7 gap-1.5 sm:grid-cols-10">
            {dates.map((day, index) => {
              const fasted = logged.fasting.has(day);
              return (
                <button
                  key={day}
                  type="button"
                  disabled={day > today}
                  aria-pressed={day === date}
                  aria-label={`${t("Day")} ${index + 1}, ${fmtDate(day)}${fasted ? `, ${t("Fasting")}` : ""}`}
                  onClick={() => onPick(day)}
                  className={cn(
                    "flex min-h-11 flex-col items-center justify-center rounded-lg border text-xs tabular-nums disabled:opacity-40",
                    day === date ? "border-primary font-semibold" : "border-border",
                    fasted ? "bg-secondary text-foreground" : "text-muted-foreground",
                  )}
                >
                  {index + 1}
                  {fasted ? <Check className="size-3" aria-hidden="true" /> : null}
                </button>
              );
            })}
          </div>
        </div>
      ) : null}
    </section>
  );
}

/* ----------------------------------------------------------- the Quran */

function QuranCard({
  today,
  month,
  page,
  saving,
  onSave,
}: {
  today: string;
  month: RamadanMonth;
  page: number;
  saving: boolean;
  onSave: (page: number) => void;
}) {
  const [text, setText] = useState<string | null>(null);
  const value = text ?? (page ? String(page) : "");
  const number = Number(value || 0);
  const valid = Number.isInteger(number) && number >= 0 && number <= QURAN_PAGES;
  const pace = pagesADay(page, month, today);
  return (
    <section className="stat-card space-y-3 p-4 sm:p-5">
      <div>
        <h2 className="text-sm font-semibold">{t("Where I am in the Quran")}</h2>
        <p className="mt-0.5 text-xs text-muted-foreground">
          {page
            ? `${t("Page")} ${page} ${t("of")} ${QURAN_PAGES} · ${t("Juz")} ${juzOf(page)}`
            : t("Page numbers are the Madinah mushaf's, 604 pages.")}
        </p>
      </div>
      <form
        className="flex items-end gap-2"
        onSubmit={(event) => {
          event.preventDefault();
          if (!valid) return;
          onSave(number);
          setText(null);
        }}
      >
        <div className="space-y-2">
          <Label htmlFor="quran-page">{t("Last page I read")}</Label>
          <Input
            id="quran-page"
            type="number"
            inputMode="numeric"
            min={0}
            max={QURAN_PAGES}
            className="h-11 w-28 tabular-nums"
            value={value}
            onChange={(event) => setText(event.target.value)}
          />
        </div>
        <Button
          type="submit"
          variant="outline"
          className="h-11"
          disabled={!valid || saving || number === page}
        >
          {t("Save")}
        </Button>
      </form>
      {page ? (
        <p className="text-sm tabular-nums text-muted-foreground">
          {page === QURAN_PAGES
            ? t("You reached the last page.")
            : `${t("Pages left")}: ${QURAN_PAGES - page}`}
          {pace ? ` · ${t("to finish this month, about")} ${pace} ${t("a day")}` : ""}
        </p>
      ) : null}
    </section>
  );
}

/* ----------------------------------------------------- after the month */

/** After Ramadan: put the habits this tab made to rest, or keep them. */
function RestHabits() {
  const queryClient = useQueryClient();
  const habits = useQuery(habitsQuery());
  const list = habitsToRest(habits.data ?? []);
  const rest = useMutation({
    mutationFn: (id: string) => updateHabit(id, { active: false }),
    onSuccess: () => toast.success(t("Resting. What you logged stays.")),
    onError: (error) => toast.error(toError(error).message),
    onSettled: () => queryClient.invalidateQueries({ queryKey: habitKeys.all }),
  });
  if (!list.length) return null;
  return (
    <section className="stat-card space-y-3 p-4 sm:p-5">
      <div>
        <h2 className="text-sm font-semibold">{t("Keep any of these after Ramadan?")}</h2>
        <p className="mt-0.5 text-xs text-muted-foreground">
          {t("They stay in your habits until you rest them. What you logged is kept either way.")}
        </p>
      </div>
      <ul className="space-y-2">
        {list.map((habit) => (
          <li key={habit.id} className="flex items-center justify-between gap-3 text-sm">
            <span className="min-w-0 truncate">{habit.name}</span>
            <Button
              type="button"
              size="sm"
              variant="outline"
              disabled={rest.isPending}
              onClick={() => rest.mutate(habit.id)}
            >
              {t("Rest it")}
            </Button>
          </li>
        ))}
      </ul>
    </section>
  );
}
