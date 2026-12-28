import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import { Link, createFileRoute, useNavigate } from "@tanstack/react-router";
import { Check, Moon } from "lucide-react";
import { useEffect, useState } from "react";
import { addDays } from "date-fns";
import { format } from "@/lib/dates";
import { toast } from "sonner";
import { AreaHabits } from "@/components/app/AreaHabits";
import { AzkarSession } from "@/components/app/AzkarSession";
import { RamadanTab } from "@/components/app/Ramadan";
import { QiblaFinder } from "@/components/app/QiblaFinder";
import { Tasbih } from "@/components/app/Tasbih";

import { DateNav } from "@/components/app/DateNav";
import { PrayerDayList, PrayerStats } from "@/components/app/PrayerLog";
import { PrayerReminderSettings } from "@/components/app/PrayerReminders";
import { WakeAlarmSettings } from "@/components/app/WakeAlarm";
import { useCanSetAlarm, wakeAlarmHandler } from "@/hooks/useWakeAlarm";
import { PageHeader } from "@/components/app/PageHeader";
import { GlanceSection, RingStat } from "@/components/app/StatCards";
import { ErrorState, LoadingState } from "@/components/app/States";
import { Button } from "@/components/ui/button";
import { Switch } from "@/components/ui/switch";
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from "@/components/ui/card";
import {
  duhaStart,
  ASR_SCHOOLS,
  CALC_METHODS,
  PRAYER_LABELS,
  savePrayerSettings,
  prayerLabel,
  PRAYER_NAMES,
  clearPrayerLog,
  logPrayer,
  prayerLogsQuery,
  prayerSettingsQuery,
  spiritKeys,
  type PrayerName,
} from "@/data/spirit";
import { azkarDone, azkarMoment, dhikrLogsQuery, tasbihOn, type AzkarSet } from "@/data/azkar";
import { ramadanInSight, ramadanMonth } from "@/data/ramadan";
import { prayersOn } from "@/data/stats";
import { prayerCounts } from "@/data/week";
import { useModules } from "@/hooks/useModules";
import { usePreferences } from "@/hooks/usePreferences";
import { todayISO } from "@/lib/date";
import { getLang, t, useT } from "@/lib/i18n";
import { prayerTimesFor } from "@/lib/prayer";
import { hijriDate, nextPrayerAt, timeLeft } from "@/lib/prayerClock";
import { methodSuggestion } from "@/lib/prayerMethod";
import { toError } from "@/lib/supabase-helpers";

export const Route = createFileRoute("/_authenticated/spirit")({
  head: () => ({
    meta: [
      { title: "Spirit · Life OS" },
      {
        name: "description",
        content: "Prayer times for your location, with a simple record of each prayer.",
      },
      { property: "og:title", content: "Spirit · Life OS" },
      {
        property: "og:description",
        content: "Prayer times for your location, with a simple record of each prayer.",
      },
      { property: "og:type", content: "website" },
      { name: "twitter:card", content: "summary" },
    ],
  }),
  validateSearch: (search: Record<string, unknown>): { tab?: SpiritTab; time?: AzkarSet } => {
    const tab = SPIRIT_TABS.find((option) => option.value === search["tab"])?.value;
    const time = search["time"];
    return {
      ...(tab && tab !== "prayers" ? { tab } : {}),
      ...(time === "morning" || time === "evening" || time === "after_prayer" ? { time } : {}),
    };
  },
  component: SpiritPage,
});

const SPIRIT_TABS = [
  { value: "prayers", label: "Prayers" },
  { value: "ramadan", label: "Ramadan" },
  { value: "azkar", label: "Azkar" },
  { value: "tasbih", label: "Tasbih" },
  { value: "qibla", label: "Qibla" },
] as const;
type SpiritTab = (typeof SPIRIT_TABS)[number]["value"];

function lastSevenDates(from: string): Set<string> {
  const dates = new Set<string>();
  const base = new Date(`${from}T12:00:00`);
  for (let index = 0; index < 7; index += 1) {
    const date = new Date(base);
    date.setDate(base.getDate() - index);
    dates.add(format(date, "yyyy-MM-dd"));
  }
  return dates;
}

function SpiritPage() {
  const queryClient = useQueryClient();
  const settings = useQuery(prayerSettingsQuery());
  const canAlarm = useCanSetAlarm();
  const logs = useQuery(prayerLogsQuery());
  const { fmtTime, fmtDate } = usePreferences();
  const [date, setDate] = useState(todayISO());
  const [showSunrise, setShowSunrise] = useState(() => {
    try {
      return localStorage.getItem("spirit:sunrise") !== "0";
    } catch {
      return true;
    }
  });
  const toggleSunrise = (value: boolean) => {
    setShowSunrise(value);
    try {
      localStorage.setItem("spirit:sunrise", value ? "1" : "0");
    } catch {
      // Not remembered.
    }
  };
  const search = Route.useSearch();
  const navigate = useNavigate({ from: "/spirit" });
  const tab: SpiritTab = search.tab ?? "prayers";
  const { enabled } = useModules();
  // The Ramadan tab comes with the month: two months before it to two weeks after.
  const inSight = ramadanInSight(ramadanMonth(todayISO(), enabled), todayISO());
  const tabs = SPIRIT_TABS.filter((option) => option.value !== "ramadan" || inSight);
  const setTab = (next: SpiritTab) =>
    void navigate({
      search: (old) => {
        const { tab: _previous, ...rest } = old;
        return next === "prayers" ? rest : { ...rest, tab: next };
      },
      replace: true,
    });

  if (settings.isLoading || logs.isLoading) {
    return (
      <>
        <PageHeader title="Spirit" description="Prayer times and your own record." />
        <LoadingState rows={4} />
      </>
    );
  }

  if (settings.error || logs.error) {
    return (
      <>
        <PageHeader title="Spirit" description="Prayer times and your own record." />
        <ErrorState
          error={settings.error ?? logs.error}
          onRetry={() => {
            settings.refetch();
            logs.refetch();
          }}
        />
      </>
    );
  }

  const config = settings.data;
  const hasLocation = config?.latitude != null && config?.longitude != null;
  const times = hasLocation
    ? prayerTimesFor(
        Number(config.latitude),
        Number(config.longitude),
        config.calc_method,
        config.asr_school,
        date,
      )
    : null;
  const nextPrayer = date === todayISO() && times ? String(times.nextPrayer()).toLowerCase() : null;
  // Wake-up alarms: from today's view only, using today's and tomorrow's times.
  const tomorrowTimes =
    hasLocation && date === todayISO()
      ? prayerTimesFor(
          Number(config.latitude),
          Number(config.longitude),
          config.calc_method,
          config.asr_school,
          format(addDays(new Date(`${date}T12:00:00`), 1), "yyyy-MM-dd"),
        )
      : null;
  const onAlarm = wakeAlarmHandler(
    canAlarm,
    times && tomorrowTimes ? { ...prayerDates(times), sunrise: times.sunrise } : null,
    tomorrowTimes ? { ...prayerDates(tomorrowTimes), sunrise: tomorrowTimes.sunrise } : null,
    fmtTime,
  );

  const dayLogs = (logs.data ?? []).filter((log) => log.prayer_date === date);
  const doneCount = dayLogs.filter((log) => prayerCounts(log)).length;
  const prayers = prayersOn(logs.data ?? [], date);
  const weekDates = lastSevenDates(date);
  const weekLogged = (logs.data ?? []).filter(
    (log) => weekDates.has(log.prayer_date) && prayerCounts(log),
  ).length;

  return (
    <>
      <PageHeader title="Spirit" description="Prayers, azkar, tasbih and the Qibla." />

      <div
        className="mb-5 flex gap-1 overflow-x-auto rounded-lg bg-secondary p-1"
        role="tablist"
        aria-label="Spirit"
      >
        {tabs.map((option) => (
          <button
            key={option.value}
            type="button"
            role="tab"
            aria-selected={tab === option.value}
            onClick={() => setTab(option.value)}
            className={
              "min-h-10 flex-1 rounded-md px-2 text-sm font-medium transition-colors sm:px-3 " +
              (tab === option.value ? "bg-card text-foreground shadow-sm" : "text-muted-foreground")
            }
          >
            {t(option.label)}
          </button>
        ))}
      </div>

      {tab === "ramadan" ? (
        <RamadanTab />
      ) : tab === "azkar" ? (
        <AzkarTab times={times} {...(search.time ? { initial: search.time } : {})} />
      ) : tab === "tasbih" ? (
        <TasbihTab />
      ) : tab === "qibla" ? (
        <QiblaFinder
          latitude={hasLocation ? Number(config.latitude) : null}
          longitude={hasLocation ? Number(config.longitude) : null}
          place={config?.city ?? null}
        />
      ) : (
        <div className="space-y-5">
          <PrayerClock
            date={date}
            times={times ? prayerDates(times) : null}
            tomorrowFajr={tomorrowTimes?.fajr ?? null}
            formatTime={fmtTime}
          />
          <DateNav value={date} onChange={setDate} />
          <AreaHabits category="spirit" title="Spirit habits" date={date} />

          <GlanceSection>
            <RingStat
              title={date === todayISO() ? "Prayers today" : `Prayers on ${fmtDate(date)}`}
              icon={Moon}
              done={prayers.done}
              total={prayers.total}
              center={`${prayers.done}/${prayers.total}`}
              headline={`${prayers.done} of ${prayers.total}`}
              detail="prayers logged as completed"
              tone={2}
              ringLabel={`${prayers.done} of ${prayers.total} prayers logged`}
            />
          </GlanceSection>

          {!hasLocation ? (
            <Card className="system-card">
              <CardHeader>
                <CardTitle className="text-base">{t("No location set yet")}</CardTitle>
                <CardDescription>
                  {t("Prayer times are calculated from your location. Set it once in Settings.")}
                </CardDescription>
              </CardHeader>
              <CardContent>
                <Button asChild>
                  <Link to="/settings" search={{ section: "prayer" }}>
                    {t("Open Settings")}
                  </Link>
                </Button>
              </CardContent>
            </Card>
          ) : (
            <section className="space-y-3">
              <div className="flex flex-wrap items-baseline justify-between gap-2">
                <p className="text-sm font-semibold">
                  {doneCount} {t("of 5 prayed")}
                  <span className="ms-2 font-normal text-muted-foreground">
                    {weekLogged} {t("of 35 over the last seven days")}
                  </span>
                </p>
                <span className="flex items-center gap-3 text-xs text-muted-foreground">
                  {config?.city
                    ? `${t("Times for")} ${config.city}`
                    : t("Times for your saved location")}
                  <label className="flex items-center gap-1.5">
                    <Switch
                      checked={showSunrise}
                      onCheckedChange={toggleSunrise}
                      aria-label="Show sunrise"
                    />
                    {t("Sunrise")}
                  </label>
                </span>
              </div>
              <PrayerDayList
                date={date}
                logs={logs.data ?? []}
                times={times ? prayerDates(times) : null}
                next={nextPrayer as PrayerName | null}
                formatTime={fmtTime}
                sunrise={showSunrise && times ? times.sunrise : null}
                duhaFrom={times ? duhaStart(times.sunrise) : null}
                onAlarm={onAlarm}
              />
              {date === todayISO() ? <WakeAlarmSettings /> : null}
              <MethodNote
                method={config?.calc_method ?? null}
                school={config?.asr_school ?? null}
                place={config?.city ?? null}
                latitude={Number(config?.latitude)}
                longitude={Number(config?.longitude)}
              />
            </section>
          )}

          <PrayerStats logs={logs.data ?? []} today={todayISO()} />
          <PrayerReminderSettings />
        </div>
      )}
    </>
  );
}

/**
 * Today's azkar, opening on the set that fits the moment: after a prayer for
 * half an hour after its time, otherwise morning or evening.
 */
function AzkarTab({
  times,
  initial,
}: {
  times: ReturnType<typeof prayerTimesFor> | null;
  initial?: AzkarSet;
}) {
  const logs = useQuery(dhikrLogsQuery());
  const today = todayISO();
  const [moment] = useState(() => azkarMoment(new Date(), times ? prayerDates(times) : null));
  const [time, setTime] = useState<AzkarSet>(() => initial ?? moment.set);
  if (logs.isLoading) return <LoadingState rows={3} />;
  if (logs.error) return <ErrorState error={logs.error} onRetry={() => void logs.refetch()} />;
  return (
    <AzkarSession
      date={today}
      time={time}
      prayer={moment.prayer}
      onTimeChange={setTime}
      done={time !== "after_prayer" && azkarDone(logs.data ?? [], today, time)}
    />
  );
}

function TasbihTab() {
  const logs = useQuery(dhikrLogsQuery());
  const today = todayISO();
  return <Tasbih date={today} todayTotal={tasbihOn(logs.data ?? [], today)} />;
}

/**
 * The line at the top of Prayers: the Hijri date, and on today the next
 * prayer with the time left. Ticks every 30 seconds.
 */
function PrayerClock({
  date,
  times,
  tomorrowFajr,
  formatTime,
}: {
  date: string;
  times: Record<PrayerName, Date> | null;
  tomorrowFajr: Date | null;
  formatTime: (date: Date) => string;
}) {
  useT();
  const lang = getLang();
  const [now, setNow] = useState(() => new Date());
  useEffect(() => {
    const id = window.setInterval(() => setNow(new Date()), 30_000);
    return () => window.clearInterval(id);
  }, []);
  const next = times && tomorrowFajr ? nextPrayerAt(now, times, tomorrowFajr) : null;
  return (
    <section className="stat-card flex flex-wrap items-baseline justify-between gap-x-4 gap-y-1 p-4">
      {next ? (
        <p className="text-base font-semibold" aria-live="polite">
          {prayerLabel(next.name, next.tomorrow ? null : date)}{" "}
          <span className="tabular-nums">
            {lang === "ar" ? "بعد" : "in"} {timeLeft(next.at.getTime() - now.getTime(), lang)}
          </span>
          <span className="ms-2 text-sm font-normal tabular-nums text-muted-foreground">
            {next.tomorrow ? `${t("Tomorrow")} · ` : ""}
            {formatTime(next.at)}
          </span>
        </p>
      ) : null}
      <p className="text-sm text-muted-foreground">
        {hijriDate(new Date(`${date}T12:00:00`), lang)}
      </p>
    </section>
  );
}

/**
 * Under the times: which method they come from (so they can be checked
 * against the local mosque), the local method when a different one is
 * saved, and a plain word on where the data goes.
 */
function MethodNote({
  method,
  school,
  place,
  latitude,
  longitude,
}: {
  method: string | null;
  school: string | null;
  place: string | null;
  latitude: number;
  longitude: number;
}) {
  const queryClient = useQueryClient();
  const methodName = (key: string | null) =>
    CALC_METHODS.find((item) => item.value === (key ?? "MuslimWorldLeague"))?.label ??
    "Muslim World League";
  const schoolName =
    ASR_SCHOOLS.find((item) => item.value === (school ?? "shafi"))?.label ?? ASR_SCHOOLS[0].label;
  const suggestion = methodSuggestion(method, place, latitude, longitude);
  const switchMethod = useMutation({
    mutationFn: (calc_method: string) => savePrayerSettings({ calc_method }),
    onSuccess: () => {
      void queryClient.invalidateQueries({ queryKey: spiritKeys.settings });
      toast.success(t("Prayer times updated."));
    },
    onError: (error) => toast.error(toError(error).message),
  });
  return (
    <div className="space-y-2 text-xs text-muted-foreground">
      <p>
        {t("Times")}: {t(methodName(method))} · {t("Asr")}: {t(schoolName)} ·{" "}
        <Link
          to="/settings"
          search={{ section: "prayer" }}
          className="underline underline-offset-2"
        >
          {t("Change")}
        </Link>
      </p>
      {suggestion ? (
        <div className="flex flex-wrap items-center justify-between gap-2 rounded-xl border border-border p-3 text-sm">
          <span>
            {t("Most mosques here use")} {t(methodName(suggestion))}.
          </span>
          <Button
            type="button"
            size="sm"
            variant="outline"
            disabled={switchMethod.isPending}
            onClick={() => switchMethod.mutate(suggestion)}
          >
            {t("Use it")}
          </Button>
        </div>
      ) : null}
      <p>
        {t(
          "Prayer times are worked out on this device. Your location and prayer record stay in your account and are never shared or sold.",
        )}
      </p>
    </div>
  );
}

/** The five prayer times as a plain record. */
function prayerDates(times: ReturnType<typeof prayerTimesFor>): Record<PrayerName, Date> {
  return {
    fajr: times.fajr,
    dhuhr: times.dhuhr,
    asr: times.asr,
    maghrib: times.maghrib,
    isha: times.isha,
  };
}
