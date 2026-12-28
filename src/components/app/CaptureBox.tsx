import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import {
  CalendarClock,
  CheckSquare,
  CornerDownLeft,
  Loader2,
  Mic,
  Plus,
  TrendingDown,
  TrendingUp,
  X,
} from "lucide-react";
import { useRef, useState } from "react";
import { toast } from "sonner";

import { Button } from "@/components/ui/button";
import { Textarea } from "@/components/ui/textarea";
import {
  currencyConflict,
  eveningOf,
  NEAR_PRAYER_MINUTES,
  parseCapture,
  parseCaptures,
  type Capture,
  type PrayerClock,
} from "@/data/capture";
import { accountsQuery, createTransaction, deleteTransaction, financeKeys } from "@/data/finance";
import { prayerLabel, prayerSettingsQuery } from "@/data/spirit";
import { createTasks, deleteTask, taskKeys } from "@/data/tasks";
import { usePreferences } from "@/hooks/usePreferences";
import { todayISO } from "@/lib/date";
import { getLang, t } from "@/lib/i18n";
import { prayerTimesFor } from "@/lib/prayer";
import { canListen, listen } from "@/lib/native";
import { toError } from "@/lib/supabase-helpers";
import { cn } from "@/lib/utils";

type VoiceLang = "ar-EG" | "en-US";
const VOICE_KEY = "lifeos:voice-lang";

/** The language to listen in: the last one picked here, else the app's or the device's. */
function readVoiceLang(): VoiceLang {
  try {
    const saved = localStorage.getItem(VOICE_KEY);
    if (saved === "ar-EG" || saved === "en-US") return saved;
  } catch {
    // No storage: decide from the languages below.
  }
  if (getLang() === "ar") return "ar-EG";
  const languages = typeof navigator === "undefined" ? [] : (navigator.languages ?? []);
  return languages.some((lang) => lang.startsWith("ar")) ? "ar-EG" : "en-US";
}

/** What the user changed in the preview, by place in the list. */
type Choices = { left: Record<number, boolean>; evening: Record<number, boolean>; one: boolean };
const NO_CHOICES: Choices = { left: {}, evening: {}, one: false };

/**
 * Type or say it how you'd say it: "120 lunch" logs spending, "مذاكرة الساعة 5،
 * كلم ماما" adds two tasks, the first at its hour in the calendar. The list
 * under the box is what will be saved; nothing is saved before Enter or Add.
 */
export function CaptureBox({ onDone }: { onDone: () => void }) {
  const queryClient = useQueryClient();
  const accounts = useQuery(accountsQuery());
  const prayerSettings = useQuery(prayerSettingsQuery()).data;
  const { currency, fmtMoney, fmtDate, fmtSlot, isLoading } = usePreferences();
  const [text, setTextState] = useState("");
  const [choices, setChoices] = useState<Choices>(NO_CHOICES);
  const [asked, setAsked] = useState(false);
  const [hearing, setHearing] = useState(false);
  const [voiceLang, setVoiceLang] = useState<VoiceLang>(readVoiceLang);
  // What an interrupted save already wrote, so trying again never doubles it.
  const written = useRef<{ tasks: string[] | null; money: Map<number, string> }>({
    tasks: null,
    money: new Map(),
  });
  /** Set at once on save, so a double tap can't save twice before the button is disabled. */
  const saving = useRef(false);
  const voice = canListen();
  const account = (accounts.data ?? []).find((item) => item.active && item.type !== "credit");

  const setText = (value: string) => {
    setTextState(value);
    setChoices(NO_CHOICES);
    setAsked(false);
    written.current = { tasks: null, money: new Map() };
  };

  // "بعد العصر" is read from that day's own prayer times, the ones Spirit shows.
  const prayers: PrayerClock = (date) => {
    if (prayerSettings?.latitude == null || prayerSettings.longitude == null) return null;
    const times = prayerTimesFor(
      Number(prayerSettings.latitude),
      Number(prayerSettings.longitude),
      prayerSettings.calc_method,
      prayerSettings.asr_school,
      date,
    );
    return Number.isNaN(times.fajr.getTime()) || Number.isNaN(times.isha.getTime()) ? null : times;
  };
  const now = new Date();
  const split = parseCaptures(text, now, prayers);
  const whole = choices.one ? parseCapture(text, now, prayers) : null;
  const items = (whole ? [whole] : split).map((capture, index) => {
    const aside = capture.kind === "task" && !!capture.aside && split.length > 1;
    const evening = choices.evening[index];
    const ask = capture.kind === "task" && !!capture.ask;
    return {
      index,
      capture:
        capture.kind === "task" && capture.time && evening
          ? { ...capture, time: eveningOf(capture.time) }
          : capture,
      out: choices.left[index] ?? aside,
      ask,
      open: ask && evening == null,
      evening,
    };
  });
  const chosen = items.filter((item) => !item.out);
  const mismatch = (c: Capture) =>
    c.kind !== "task" && (isLoading || currencyConflict(c.note, account?.currency, currency));
  const blocked = chosen.some(({ capture }) => mismatch(capture));
  const waiting = chosen.some((item) => item.open);
  const simple = split.length === 1 && !items[0]?.ask;

  const refresh = () => {
    void queryClient.invalidateQueries({ queryKey: taskKeys.all });
    void queryClient.invalidateQueries({ queryKey: financeKeys.transactions });
  };

  const undo = useMutation({
    mutationFn: async (ids: { tasks: string[]; money: string[] }) => {
      for (const id of ids.tasks) await deleteTask(id);
      for (const id of ids.money) await deleteTransaction(id);
    },
    onSettled: refresh,
    onError: (error) => toast.error(toError(error).message),
  });

  const save = useMutation({
    mutationFn: async (list: typeof chosen) => {
      const tasks = list.flatMap(({ capture }) => (capture.kind === "task" ? [capture] : []));
      const money = list.flatMap(({ capture, index }) =>
        capture.kind === "task" ? [] : [{ capture, index }],
      );
      // Checked first, so a missing account doesn't leave half of it saved.
      if (money.length && !account) throw new Error(t("Add an account in Money first."));
      const done = written.current;
      if (tasks.length && !done.tasks) {
        const rows = await createTasks(
          tasks.map((task) => ({
            title: task.title,
            description: null,
            status: "inbox" as const,
            priority: "medium" as const,
            due_date: task.due,
            // Left out when no hour was said, as before.
            ...(task.time ? { due_time: task.time } : {}),
            project_id: null,
            capability_id: null,
            goal_id: null,
          })),
        );
        done.tasks = (rows as unknown as { id: string }[]).map((row) => row.id);
      }
      for (const { capture, index } of money) {
        if (done.money.has(index)) continue;
        const row = await createTransaction({
          account_id: account!.id,
          category_id: null,
          amount: capture.kind === "income" ? Math.abs(capture.amount) : -Math.abs(capture.amount),
          kind: capture.kind === "income" ? "income" : "expense",
          description: capture.note || null,
          date: todayISO(),
        });
        done.money.set(index, row.id);
      }
      return { tasks: done.tasks ?? [], money: [...done.money.values()] };
    },
    onSuccess: (ids, list) => {
      const first = list[0]!.capture;
      const timed = list.filter(({ capture }) => capture.kind === "task" && capture.time).length;
      const message =
        list.length > 1
          ? `${t("Added")}: ${list.length}`
          : first.kind === "task"
            ? t("Task added.")
            : first.kind === "income"
              ? t("Income logged.")
              : t("Spending logged.");
      setText("");
      refresh();
      toast.success(message, {
        ...(timed ? { description: `${t("In the calendar")}: ${timed}` } : {}),
        action: { label: t("Undo"), onClick: () => undo.mutate(ids) },
      });
      onDone();
    },
    onError: (error) => {
      refresh();
      toast.error(toError(error).message);
    },
    onSettled: () => {
      saving.current = false;
    },
  });

  const submit = () => {
    if (blocked || !chosen.length || saving.current) return;
    if (waiting) {
      setAsked(true);
      return;
    }
    saving.current = true;
    save.mutate(chosen);
  };

  const describe = (capture: Capture) => {
    if (capture.kind === "task") {
      if (capture.noPrayerTimes)
        return {
          icon: CheckSquare,
          title: capture.title,
          detail: t("No hour yet: set your location in Settings to use prayer times"),
        };
      const near = capture.near;
      const when = [
        capture.due ? fmtDate(capture.due) : null,
        capture.time ? fmtSlot(capture.time) : null,
        near
          ? [
              near.minutes && Math.abs(near.minutes) !== NEAR_PRAYER_MINUTES
                ? `${Math.abs(near.minutes)} ${t("min")}`
                : null,
              t(near.minutes < 0 ? "before" : "after"),
              prayerLabel(near.prayer, capture.due),
            ]
              .filter(Boolean)
              .join(" ")
          : null,
      ].filter(Boolean);
      return {
        icon: capture.time ? CalendarClock : CheckSquare,
        title: capture.title,
        detail: when.length ? when.join(" · ") : t("Task, no day yet"),
      };
    }
    if (mismatch(capture))
      return {
        icon: TrendingDown,
        title: [capture.amount, capture.note].join(" "),
        detail:
          getLang() === "ar"
            ? "راجع العملة والحساب في صفحة المال قبل التسجيل."
            : "Check the currency and account in Money before logging.",
      };
    const income = capture.kind === "income";
    return {
      icon: income ? TrendingUp : TrendingDown,
      title: capture.note || t(income ? "Income" : "Spending"),
      detail: [
        `${t(income ? "Income" : "Spending")} ${fmtMoney(capture.amount)}`,
        ...(account ? [account.name] : []),
      ].join(" · "),
    };
  };

  return (
    <form
      className="mb-4 space-y-2"
      onSubmit={(event) => {
        event.preventDefault();
        submit();
      }}
    >
      <div className="flex items-start gap-2">
        <Textarea
          value={text}
          onChange={(event) => setText(event.target.value)}
          onKeyDown={(event) => {
            if (event.key !== "Enter" || event.shiftKey || event.nativeEvent.isComposing) return;
            event.preventDefault();
            submit();
          }}
          rows={1}
          placeholder={t("Study at 5, gym at 7, call mom · 120 lunch")}
          aria-label={t("Quick capture")}
          dir="auto"
          enterKeyHint="done"
          className="field-sizing-content max-h-40 min-h-12 flex-1 resize-none py-3 text-base"
        />
        {voice ? (
          <Button
            type="button"
            variant="outline"
            className="h-12 w-12 shrink-0"
            aria-label={t("Say it")}
            disabled={hearing}
            onClick={async () => {
              setHearing(true);
              try {
                const said = await listen(voiceLang);
                // A second go adds to the first, for thoughts that come in pieces.
                if (said) setText(text.trim() ? `${text.trim()}\n${said}` : said);
              } catch {
                toast.error(t("Voice input isn't available here."));
              } finally {
                setHearing(false);
              }
            }}
          >
            {hearing ? <Loader2 className="size-5 animate-spin" /> : <Mic className="size-5" />}
          </Button>
        ) : null}
      </div>

      {items.length ? (
        <ul className="space-y-1" aria-label={t("What will be saved")}>
          {items.map(({ index, capture, out, ask, open, evening }) => {
            const { icon: Icon, title, detail } = describe(capture);
            const time = capture.kind === "task" ? capture.time : undefined;
            const morning = split[index]?.kind === "task" ? split[index].time : undefined;
            const base = whole?.kind === "task" ? whole.time : morning;
            return (
              <li
                key={index}
                className={cn(
                  "flex min-h-11 items-center gap-2 px-1 text-sm",
                  out && "text-muted-foreground",
                )}
              >
                <Icon className="size-4 shrink-0 text-muted-foreground" aria-hidden="true" />
                <span className="min-w-0 flex-1">
                  <span className={cn("block break-words", out && "line-through")} dir="auto">
                    {title}
                  </span>
                  <span className="block text-xs text-muted-foreground">
                    {out
                      ? t("Left out")
                      : open && capture.kind === "task"
                        ? `${capture.due ? `${fmtDate(capture.due)} · ` : ""}${t("Morning or evening?")}`
                        : detail}
                  </span>
                </span>
                {ask && !out && time && base ? (
                  <span className="flex shrink-0 gap-1" role="group" aria-label={title}>
                    {[false, true].map((late) => (
                      <Button
                        key={String(late)}
                        type="button"
                        size="sm"
                        variant={evening === late ? "default" : "outline"}
                        aria-pressed={evening === late}
                        onClick={() =>
                          setChoices((now) => ({
                            ...now,
                            evening: { ...now.evening, [index]: late },
                          }))
                        }
                      >
                        {fmtSlot(late ? eveningOf(base) : base)}
                      </Button>
                    ))}
                  </span>
                ) : null}
                {items.length > 1 ? (
                  <Button
                    type="button"
                    variant="ghost"
                    size="icon"
                    className="size-10 shrink-0"
                    aria-label={`${t(out ? "Add" : "Leave out")}: ${title}`}
                    onClick={() =>
                      setChoices((now) => ({ ...now, left: { ...now.left, [index]: !out } }))
                    }
                  >
                    {out ? <Plus className="size-4" /> : <X className="size-4" />}
                  </Button>
                ) : null}
              </li>
            );
          })}
        </ul>
      ) : null}

      <p className="px-1 text-xs text-muted-foreground" aria-live="polite">
        {asked && waiting ? t("Pick morning or evening first.") : null}
      </p>

      <div className="flex flex-wrap items-center gap-2">
        {items.length ? (
          <Button type="submit" size="sm" disabled={blocked || !chosen.length || save.isPending}>
            {simple || chosen.length < 2 ? t("Add") : `${t("Add")} ${chosen.length}`}
            <CornerDownLeft className="size-3.5 rtl:-scale-x-100" aria-hidden="true" />
          </Button>
        ) : (
          <span className="px-1 text-xs text-muted-foreground">
            {t("Several things at once is fine. You check the list before it's saved.")}
          </span>
        )}
        {split.length > 1 ? (
          <Button
            type="button"
            size="sm"
            variant="ghost"
            onClick={() => setChoices({ ...NO_CHOICES, one: !choices.one })}
          >
            {t(choices.one ? "Split it up" : "Keep as one")}
          </Button>
        ) : null}
        {voice ? (
          <Button
            type="button"
            size="sm"
            variant="ghost"
            className="ms-auto text-muted-foreground"
            aria-label={`${t("Microphone language")}: ${voiceLang === "ar-EG" ? "العربية" : "English"}`}
            onClick={() => {
              const next: VoiceLang = voiceLang === "ar-EG" ? "en-US" : "ar-EG";
              setVoiceLang(next);
              try {
                localStorage.setItem(VOICE_KEY, next);
              } catch {
                // This visit only.
              }
            }}
          >
            <Mic className="size-3.5" aria-hidden="true" />
            {voiceLang === "ar-EG" ? "العربية" : "English"}
          </Button>
        ) : null}
      </div>
    </form>
  );
}
