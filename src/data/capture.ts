/**
 * What you type or say, understood: "120 lunch" is spending, "+500 bonus" is
 * income, "call mom tomorrow" is a task due tomorrow, and "مذاكرة الساعة 5،
 * جيم الساعة 7" is two tasks at those hours. Plain rules, in English and
 * Egyptian Arabic, no guessing beyond what's said: the preview always shows
 * what will be saved, and an hour that could be morning or evening is asked.
 * "بعد العصر" is an hour too: that day's own prayer time, a little after it.
 */
import { addDays, nextDay, type Day } from "date-fns";
import { format } from "@/lib/dates";
import { ramadanMonth, ramadanPhase } from "./ramadan";
import type { PrayerName } from "./spirit";

/** The five prayer times of a date (yyyy-MM-dd), or null when there's no location to work them out. */
export type PrayerClock = (isoDate: string) => Record<PrayerName, Date> | null;

/** Minutes from the prayer: after it is positive, before it negative. */
export type NearPrayer = { prayer: PrayerName; minutes: number };

/**
 * "After Asr" with no number: long enough to have prayed, and not on top of the
 * prayer's own notification. "Before Maghrib" is the same, the other way.
 */
export const NEAR_PRAYER_MINUTES = 20;

export type Capture =
  | { kind: "spending"; amount: number; note: string }
  | { kind: "income"; amount: number; note: string }
  | {
      kind: "task";
      title: string;
      due: string | null;
      /** "HH:mm" on the due day, when an hour was said. */
      time?: string;
      /** The hour could be morning or evening: `time` is the morning one until the user picks. */
      ask?: true;
      /** The time comes from this prayer on that day. */
      near?: NearPrayer;
      /** A prayer was said but its time isn't known here: the words stay in the title. */
      noPrayerTimes?: true;
      /** Reads like thinking aloud, not a thing to do: left out unless the user adds it. */
      aside?: true;
    };

/* ------------------------------- words -------------------------------- */

type Token = { raw: string; n: string };
type Period = "am" | "noon" | "pm" | "night";

const NUMBER = String.raw`(\d+(?:[.,]\d{1,2})?)`;

/** Arabic-Indic digits to plain ones, so "١٢٠ غدا" works too. */
function plainDigits(text: string): string {
  return text
    .replace(/[٠-٩]/g, (d) => String(d.charCodeAt(0) - 0x0660))
    .replace(/[۰-۹]/g, (d) => String(d.charCodeAt(0) - 0x06f0));
}

/** One spelling for matching only: أ/إ/آ → ا, ة → ه, ى → ي, no vowel marks. */
function norm(word: string): string {
  return word
    .toLowerCase()
    .replace(/[\u064B-\u0652\u0640]/g, "")
    .replace(/[أإآ]/g, "ا")
    .replace(/ة/g, "ه")
    .replace(/ى/g, "ي")
    .replace(/[.!?؟]+$/, "");
}

const tokenize = (text: string): Token[] =>
  text
    .split(/\s+/)
    .filter(Boolean)
    .map((raw) => ({ raw, n: norm(raw) }));

const words = (tokens: Token[]) => tokens.map((token) => token.raw).join(" ");

const amount = (value: string) => Number(value.replace(",", "."));

const HOURS: Record<string, number> = {
  واحده: 1,
  الواحده: 1,
  اتنين: 2,
  اثنين: 2,
  تلاته: 3,
  ثلاثه: 3,
  اربعه: 4,
  خمسه: 5,
  سته: 6,
  سبعه: 7,
  تمانيه: 8,
  تمنيه: 8,
  ثمانيه: 8,
  تسعه: 9,
  عشره: 10,
  حداشر: 11,
  اتناشر: 12,
  اطناشر: 12,
};
const FRACTIONS: Record<string, number> = {
  ونص: 30,
  ونصف: 30,
  وربع: 15,
  وتلت: 20,
  وثلث: 20,
  وخمسه: 5,
  وعشره: 10,
};
const LESS: Record<string, number> = { ربع: 15, تلت: 20, ثلث: 20, خمسه: 5, عشره: 10 };

const PERIODS: Record<string, Period> = {
  am: "am",
  ص: "am",
  الصبح: "am",
  صباحا: "am",
  الفجر: "am",
  الضهر: "noon",
  الظهر: "noon",
  pm: "pm",
  م: "pm",
  العصر: "pm",
  المغرب: "pm",
  المسا: "pm",
  مساء: "pm",
  بالليل: "night",
  بليل: "night",
  ليلا: "night",
};
/** Period words that are never the thing itself (unlike "صلاة العصر"). */
const PLAIN_PERIODS = new Set(["الصبح", "صباحا", "بالليل", "بليل", "ليلا", "مساء"]);
/** "الفطار" is sunset in Ramadan and breakfast the rest of the year (see `readTokens`). */
const IFTAR = "<iftar>";
const IFTAR_WORDS = new Set(["الفطار", "الافطار", "iftar"]);
const TARAWEEH = new Set(["التراويح", "taraweeh", "tarawih"]);
/**
 * "After taraweeh" has no time of its own: mosques differ. It's counted from
 * Isha, and the preview says so ("90 min after Isha") before anything is saved.
 */
export const TARAWEEH_MINUTES = 90;
const PRAYERS: Record<string, PrayerName> = {
  الفجر: "fajr",
  الضهر: "dhuhr",
  الظهر: "dhuhr",
  العصر: "asr",
  المغرب: "maghrib",
  العشا: "isha",
  العشاء: "isha",
  fajr: "fajr",
  dhuhr: "dhuhr",
  duhr: "dhuhr",
  zuhr: "dhuhr",
  asr: "asr",
  maghrib: "maghrib",
  isha: "isha",
  [IFTAR]: "maghrib",
  التراويح: "isha",
  taraweeh: "isha",
  tarawih: "isha",
};
/** What a prayer says about an hour beside it: "الساعة 5 بعد الضهر". */
const PRAYER_PERIOD: Record<PrayerName, Period> = {
  fajr: "am",
  dhuhr: "noon",
  asr: "pm",
  maghrib: "pm",
  isha: "night",
};
const TIME_MARKERS = new Set(["الساعه", "at", "@", "by"]);
const BEFORE_TIME = new Set(["علي", "ع", "في", "من"]);

const TODAY = new Set(["today", "النهارده", "انهارده", "اليوم"]);
const TONIGHT = new Set(["tonight", "الليله", "الليلادي"]);
const TOMORROW = new Set(["tomorrow", "tmrw", "بكره", "بكرا", "غدا"]);
const EN_DAYS: Record<string, Day> = {
  sunday: 0,
  sun: 0,
  monday: 1,
  mon: 1,
  tuesday: 2,
  tue: 2,
  wednesday: 3,
  wed: 3,
  thursday: 4,
  thu: 4,
  friday: 5,
  fri: 5,
  saturday: 6,
  sat: 6,
};
const AR_DAYS: Record<string, Day> = {
  الاحد: 0,
  الحد: 0,
  الاتنين: 1,
  الاثنين: 1,
  التلات: 2,
  الثلاثاء: 2,
  التلاتاء: 2,
  الاربع: 3,
  الاربعاء: 3,
  الخميس: 4,
  الجمعه: 5,
  السبت: 6,
};
/** These also mean "the limit", "both", "the three", "the four": only days after "يوم". */
const NEEDS_YOM = new Set(["الحد", "الاتنين", "التلات", "الاربع"]);
const NEXT = new Set(["الجاي", "الجايه", "القادم"]);

/** A number of these is a duration or a count, never money. */
const UNIT =
  /^(am|pm|h|min|mins|minutes?|hours?|days?|times|kg|km|ص|م|دقيقه|دقايق|دقائق|ساعه|ساعات|ايام|يوم|مرات|كيلو)$/;

const ARABIC = /[\u0600-\u06FF]/;

/* -------------------------------- time -------------------------------- */

type Time = {
  hour: number;
  minute: number;
  period: Period | null;
  exact: boolean;
  start: number;
  end: number;
  /** Set when the time is a prayer's: `hour` and `minute` don't count then. */
  near?: NearPrayer;
  /** "بعد صلاة الجمعة": the day is said too. */
  friday?: boolean;
};

type PrayerWords = {
  prayer: PrayerName;
  before: boolean;
  friday: boolean;
  end: number;
  /** Minutes the prayer itself takes, when "after" is counted from an earlier one. */
  lasts?: number;
};

/** "بعد العصر", "قبل صلاة المغرب", "وبعد العشا", "after asr". */
function prayerAt(tokens: Token[], i: number): PrayerWords | null {
  const side = /^(?:و?(بعد|قبل)|(after|before))$/.exec(tokens[i]?.n ?? "");
  if (!side) return null;
  const before = side[1] === "قبل" || side[2] === "before";
  let at = i + 1;
  const named = ["صلاه", "اذان"].includes(tokens[at]?.n ?? "");
  if (named) at += 1;
  const word = tokens[at]?.n ?? "";
  // "بعد الجمعة" is after the day; only "بعد صلاة الجمعة" is after the prayer.
  if (named && word === "الجمعه") return { prayer: "dhuhr", before, friday: true, end: at + 1 };
  const prayer = PRAYERS[word];
  if (!prayer) return null;
  const lasts = !before && TARAWEEH.has(word) ? { lasts: TARAWEEH_MINUTES } : {};
  return { prayer, before, friday: false, end: at + 1, ...lasts };
}

const MINUTES = /^(دقيقه|دقايق|دقائق|min|mins|minutes?)$/;

/** How far from the prayer: "بساعة ونص", "بنص ساعة", "ب 10 دقايق", "بشوية", "على طول". */
function distanceAt(tokens: Token[], i: number): { minutes: number; end: number } | null {
  const word = tokens[i]?.n ?? "";
  const next = tokens[i + 1]?.n ?? "";
  if (word === "بشويه") return { minutes: NEAR_PRAYER_MINUTES, end: i + 1 };
  if (word === "علطول") return { minutes: 0, end: i + 1 };
  if (word === "علي" && next === "طول") return { minutes: 0, end: i + 2 };
  if (word === "بساعه" || word === "بساعتين") {
    const hours = word === "بساعه" ? 60 : 120;
    return next in FRACTIONS
      ? { minutes: hours + FRACTIONS[next]!, end: i + 2 }
      : { minutes: hours, end: i + 1 };
  }
  const part = { بنص: 30, بربع: 15, بتلت: 20 }[word];
  if (part && next === "ساعه") return { minutes: part, end: i + 2 };
  const joined = /^ب(\d{1,3}|\p{L}+)$/u.exec(word);
  const at = word === "ب" ? i + 1 : i;
  const count = word === "ب" ? next : (joined?.[1] ?? "");
  const minutes = /^\d{1,3}$/.test(count)
    ? Number(count)
    : ({ خمس: 5, عشر: 10 }[count] ?? HOURS[count]);
  if (minutes && MINUTES.test(tokens[at + 1]?.n ?? "")) return { minutes, end: at + 2 };
  return null;
}

/** "30 minutes after asr", "an hour before maghrib": the distance said first. */
function distanceBefore(tokens: Token[], i: number): { minutes: number; end: number } | null {
  const word = tokens[i]?.n ?? "";
  const next = tokens[i + 1]?.n ?? "";
  if (/^\d{1,3}$/.test(word) && MINUTES.test(next)) return { minutes: Number(word), end: i + 2 };
  if ((word === "an" || word === "1") && next === "hour") return { minutes: 60, end: i + 2 };
  if (word === "half" && next === "an" && tokens[i + 2]?.n === "hour")
    return { minutes: 30, end: i + 3 };
  return null;
}

/** A time given by a prayer, starting at `i`. */
function nearPrayerAt(tokens: Token[], i: number): Time | null {
  const early = distanceBefore(tokens, i);
  // Only English says the distance first; "10 دقايق بعد العصر" is how long it takes.
  const lead = early && /^(after|before)$/.test(tokens[early.end]?.n ?? "") ? early : null;
  const said = prayerAt(tokens, lead?.end ?? i);
  if (!said) return null;
  const period = PRAYER_PERIOD[said.prayer];
  // "بعد العصر الساعة 5": the hour is the time, the prayer only says which half of the day.
  if (!said.friday && !lead && TIME_MARKERS.has(tokens[said.end]?.n ?? "")) {
    const clock = clockAt(tokens, said.end);
    if (clock) return { ...clock, period: clock.period ?? period, start: i };
  }
  const distance = lead ? null : distanceAt(tokens, said.end);
  let end = distance?.end ?? said.end;
  // "بعد العصر قبل المغرب" is one time, not two.
  if (!said.before && /^(قبل|before)$/.test(tokens[end]?.n ?? ""))
    end = prayerAt(tokens, end)?.end ?? end;
  const minutes = said.lasts
    ? said.lasts + ((lead ?? distance)?.minutes ?? 0)
    : ((lead ?? distance)?.minutes ?? NEAR_PRAYER_MINUTES);
  return {
    hour: 0,
    minute: 0,
    period: null,
    exact: false,
    start: i,
    end,
    near: { prayer: said.prayer, minutes: said.before ? -minutes : minutes },
    ...(said.friday ? { friday: true } : {}),
  };
}

/** An hour starting at `i`: "الساعة 5 ونص العصر", "at 5", "5:30pm", "7 الصبح". */
function clockAt(tokens: Token[], i: number): Time | null {
  let at = i;
  if (BEFORE_TIME.has(tokens[at]?.n ?? "") && tokens[at + 1]?.n === "الساعه") at += 1;
  const marked = TIME_MARKERS.has(tokens[at]?.n ?? "");
  if (marked) at += 1;
  const word = tokens[at]?.n;
  if (!word) return null;

  let hour: number;
  let minute = 0;
  let period: Period | null = null;
  let exact = false;
  let clock = false;
  const digits = /^(\d{1,2})(?::(\d{2}))?(am|pm|ص|م)?$/.exec(word);
  if (digits) {
    hour = Number(digits[1]);
    clock = digits[2] != null;
    minute = Number(digits[2] ?? 0);
    if (digits[3]) period = PERIODS[digits[3]]!;
    exact = hour > 12 || hour === 0 || (clock && digits[1]!.startsWith("0"));
  } else if (word in HOURS) hour = HOURS[word]!;
  else return null;
  if (hour > 23 || minute > 59) return null;

  let end = at + 1;
  const next = () => tokens[end]?.n ?? "";
  // "الساعة 5 دقايق" isn't an hour.
  if (!period && UNIT.test(next()) && !(next() in PERIODS)) return null;
  const spokenMinutes = marked || !digits;
  if (!clock && next() in FRACTIONS && (spokenMinutes || /^و(نص|نصف|ربع|تلت|ثلث)$/.test(next()))) {
    minute = FRACTIONS[next()]!;
    end += 1;
  } else if (!clock && next() === "الا" && (tokens[end + 1]?.n ?? "") in LESS) {
    minute = 60 - LESS[tokens[end + 1]!.n]!;
    hour = hour === 1 ? 12 : hour - 1;
    end += 2;
  }
  if (!period && next() in PERIODS) {
    period = PERIODS[next()]!;
    end += 1;
  } else if (!period && next() === "in" && tokens[end + 1]?.n === "the") {
    const part = tokens[end + 2]?.n;
    if (part === "morning") period = "am";
    if (part === "afternoon" || part === "evening") period = "pm";
    if (period) end += 3;
  } else if (!period && next() === "at" && tokens[end + 1]?.n === "night") {
    period = "night";
    end += 2;
  }
  if (!period) {
    const said = prayerAt(tokens, end);
    // "الساعة 5 بعد الضهر". With no "الساعة", only the afternoon is said this way.
    if (said && !said.friday && (marked || clock || (said.prayer === "dhuhr" && !said.before))) {
      period = PRAYER_PERIOD[said.prayer];
      end = said.end;
    }
  }
  // A bare number is only an hour when something says so.
  if (!marked && !clock && !period) return null;
  return { hour, minute, period, exact, start: i, end };
}

const timeAt = (tokens: Token[], i: number) => clockAt(tokens, i) ?? nearPrayerAt(tokens, i);

function findTimes(tokens: Token[]): Time[] {
  const found: Time[] = [];
  for (let i = 0; i < tokens.length; i++) {
    const time = timeAt(tokens, i);
    if (time) {
      found.push(time);
      i = time.end - 1;
    }
  }
  return found;
}

/** "من 5 ل 7", "from 5 to 7": kept in the words, since only a start could be saved. */
const RANGE =
  /(^| )(من|from) (الساعه )?\d{1,2}(:\d{2})?( (ص|م|am|pm))? ?(ل|لـ|لحد|الي|لغايه|حتي|to|until|till) ?(الساعه )?\d{1,2}/;

/* -------------------------------- days -------------------------------- */

type DayWord = { start: number; end: number; date: Date; tonight: boolean };

function dayAt(tokens: Token[], i: number, today: Date): DayWord | null {
  const word = tokens[i]!.n;
  const after = tokens[i + 1]?.n ?? "";
  const make = (length: number, date: Date, tonight = false) => ({
    start: i,
    end: i + length,
    date,
    tonight,
  });
  if (word === "بعد" && (TOMORROW.has(after) || after === "غد"))
    return ARABIC.test(after) ? make(2, addDays(today, 2)) : null;
  if (TODAY.has(word)) return make(1, today);
  if (TONIGHT.has(word)) return make(1, today, true);
  if (TOMORROW.has(word)) return make(1, addDays(today, 1));

  const prefixed = ["يوم", "on", "next"].includes(word);
  const name = prefixed ? after : word;
  const day = AR_DAYS[name] ?? EN_DAYS[name];
  if (day == null || (NEEDS_YOM.has(name) && word !== "يوم")) return null;
  let length = prefixed ? 2 : 1;
  if (NEXT.has(tokens[i + length]?.n ?? "")) length += 1;
  // "every Sunday", "كل يوم حد": still that day, but the words stay.
  return make(length, nextDay(today, day));
}

/**
 * The day said in these words. It leaves the title only from an end of it, so
 * "خطة بكرة مع احمد" keeps its meaning. English days count at the ends only.
 */
function takeDay(tokens: Token[], today: Date) {
  for (let i = 0; i < tokens.length; i++) {
    const day = dayAt(tokens, i, today);
    if (!day) continue;
    const atStart = day.start === 0;
    const atEnd = day.end === tokens.length;
    const arabic = ARABIC.test(tokens[i]!.n);
    // In Egypt "غدا" at the start is lunch; "tomorrow" is بكرة.
    if (tokens[i]!.n === "غدا" && !atEnd && !tokens[i]!.raw.includes("\u064B")) continue;
    const bareEnglishName = tokens[i]!.n in EN_DAYS;
    if (!arabic && !atEnd && (!atStart || bareEnglishName)) continue;
    const before = tokens[i - 1]?.n ?? "";
    const partOfName = ["every", "كل", "صلاه", "خطبه", "بعد", "قبل"].includes(before);
    const rest = [...tokens.slice(0, day.start), ...tokens.slice(day.end)];
    const strip = (atStart || atEnd) && !partOfName && rest.length > 0;
    return { day, rest: strip ? rest : tokens, leads: atStart };
  }
  return { day: null, rest: tokens, leads: false };
}

/* ------------------------------ splitting ------------------------------ */

/** Words that begin with و themselves, so it isn't "and". */
const STARTS_WITH_WAW =
  /^(ورش|واجب|وصل|وصول|ورق|ورد|وقت|وقف|ودي|وجب|وظيف|وزن|وزع|وضوء|ولد|ولاد|والد|وليد|وائل|وفاء|وسام|وثيق|وثائق|وكال|وكيل|وضب|وري|واحد|وحد|وشوش|وسط|وعد)/;
const INTENT = /^و?(عندي|محتاج|محتاجه|محتاجين|عايز|عايزه|عاوز|عاوزه|لازم)$/;
const THEN = new Set(["وبعدين", "بعدين", "ثم", "then"]);
const FILLER = /^(اوكي|اوك|طيب|طب|يعني|امم+|اه|ok|okay|so|um+|well)$/;
const THINKING = /^و?(انا|مش|اصل|بحاول|باحاول|مثلا|i|i'm|im|not|maybe)$/;

/** "وجيم" → "جيم" where a new item starts. */
function dropAnd(tokens: Token[]): Token[] {
  const [first, ...rest] = tokens;
  if (!first) return tokens;
  if (first.n === "و" || first.n === "and") return rest;
  if (first.n.length > 2 && first.n.startsWith("و") && !STARTS_WITH_WAW.test(first.n))
    return [{ raw: first.raw.slice(1), n: first.n.slice(1) }, ...rest];
  return tokens;
}

/** Speech arrives without commas, so hours and "عندي/محتاج" also mark where items end. */
function splitClause(tokens: Token[], today: Date): Token[][] {
  const cuts = new Set<number>();
  tokens.forEach((token, i) => {
    if (i > 0 && (THEN.has(token.n) || (token.n.startsWith("و") && INTENT.test(token.n))))
      cuts.add(i);
  });

  const times = RANGE.test(tokens.map((token) => token.n).join(" ")) ? [] : findTimes(tokens);
  if (times.length) {
    const lead = tokens.slice(0, times[0]!.start);
    const day = lead.length ? dayAt(lead, 0, today) : null;
    const timeFirst = lead.length === 0 || (day != null && day.end === lead.length);
    times.forEach((time, index) => {
      if (timeFirst) {
        if (index > 0) cuts.add(time.start);
        return;
      }
      // "أذاكر بعد العصر وبعد المغرب أكلم ماما": this one opens the item after it.
      if (time.near && cuts.has(time.start)) return;
      let end = time.end;
      const trailing = end < tokens.length ? dayAt(tokens, end, today) : null;
      if (trailing) end = trailing.end;
      const next = tokens[end];
      if (!next) return;
      const joined = next.n === "and" || (next.n.startsWith("و") && !STARTS_WITH_WAW.test(next.n));
      if (joined || times.length > 1) cuts.add(end);
    });
  }

  const parts: Token[][] = [];
  let from = 0;
  for (const cut of [...cuts].sort((a, b) => a - b)) {
    parts.push(tokens.slice(from, cut));
    from = cut;
  }
  parts.push(tokens.slice(from));
  return parts;
}

/* ------------------------------ one item ------------------------------ */

const COUNT =
  /^(جرام|غرام|جم|كيلوجرام|مل|لتر|لترات|بيضات|بيضه|صفحه|صفحات|مجموعات|مجموعه|عدات|عده|خطوات|خطوه|g|grams?|ml|liters?|litres?|eggs?|pages?|sets?|reps?|push-?ups?|steps?)$/;

const UNITS: Record<string, string> = {
  جنيه: "EGP",
  جنيهات: "EGP",
  egp: "EGP",
  دولار: "USD",
  دولارات: "USD",
  usd: "USD",
  $: "USD",
  يورو: "EUR",
  eur: "EUR",
  "€": "EUR",
  gbp: "GBP",
  "£": "GBP",
  sar: "SAR",
  aed: "AED",
  kwd: "KWD",
  qar: "QAR",
  ريال: "?",
  درهم: "?",
  دينار: "?",
};

/** Never silently label an explicitly different currency with the display unit. */
export function currencyConflict(
  note: string,
  account: string | null | undefined,
  display: string | null | undefined,
) {
  const unit = (account || display)?.toUpperCase();
  if (!unit || unit !== display?.toUpperCase()) return true;
  return norm(note)
    .split(/\s+/)
    .some((word) => Object.hasOwn(UNITS, word) && UNITS[word] !== unit);
}

function readMoney(text: string): Capture | null {
  const explicit = /^(?:صرفت|دفعت)\s+(?=\d)/.test(text);
  if (explicit) text = text.replace(/^\S+\s+/, "");
  const parts = norm(text).split(/\s+/);
  if (COUNT.test(parts[1] ?? "") || COUNT.test(parts.at(-2) ?? "")) return null;
  // "+500 bonus" / "bonus +500": money in.
  const plusFirst = new RegExp(`^\\+\\s?${NUMBER}(?:\\s+(.+))?$`).exec(text);
  const plusLast = new RegExp(`^(.+?)\\s+\\+\\s?${NUMBER}$`).exec(text);
  if (plusFirst || plusLast) {
    const value = amount(plusFirst ? plusFirst[1]! : plusLast![2]!);
    const note = (plusFirst ? plusFirst[2] : plusLast![1]) ?? "";
    if (value > 0) return { kind: "income", amount: value, note: note.trim() };
  }
  // "120 lunch" / "lunch 120": money out, a number with words, nothing else.
  const leading = new RegExp(`^${NUMBER}(?:\\s+(.+))?$`).exec(text);
  if (leading && !UNIT.test(norm(leading[2]?.split(" ")[0] ?? ""))) {
    const value = amount(leading[1]!);
    if (value > 0) return { kind: "spending", amount: value, note: (leading[2] ?? "").trim() };
  }
  const trailing = new RegExp(`^(.+?)\\s+${NUMBER}$`).exec(text);
  if (trailing && !/(^|\s)(at|by|in|on|الساعه)$/.test(norm(trailing[1]!))) {
    const value = amount(trailing[2]!);
    if (value > 0) return { kind: "spending", amount: value, note: trailing[1]!.trim() };
  }
  return null;
}

const iso = (date: Date) => format(date, "yyyy-MM-dd");
const clockTime = (hour: number, minute: number) =>
  `${String(hour).padStart(2, "0")}:${String(minute).padStart(2, "0")}`;

/** The hour on a 24-hour clock; both readings when nothing says which half of the day. */
function hoursOf(time: Time, period: Period | null): { hour: number; nextDay: boolean }[] {
  const { hour } = time;
  const only = (value: number, next = false) => [{ hour: value, nextDay: next }];
  if (time.exact) return only(hour);
  if (period === "am") return only(hour % 12);
  if (period === "noon") return only(hour >= 10 ? hour : hour + 12);
  if (period === "pm") return only((hour % 12) + 12);
  // Night: 9 is 21:00; 12, 1 or 2 is already the next date.
  if (period === "night") return hour >= 5 && hour < 12 ? only(hour + 12) : only(hour % 12, true);
  if (hour === 12) return only(12);
  return [
    { hour, nextDay: false },
    { hour: hour + 12, nextDay: false },
  ];
}

function readItem(
  tokens: Token[],
  now: Date,
  inherited: Date | null,
  prayers: PrayerClock | null,
): { capture: Capture | null; leadingDay: Date | null } {
  const text = words(tokens);
  const money = (value: Token[]) => readMoney(words(value));
  const range = RANGE.test(tokens.map((token) => token.n).join(" "));
  const said = range ? undefined : findTimes(tokens)[0];
  // With no prayer times here, "بعد العصر" stays in the words and no hour is made up.
  const noPrayerTimes = !!said?.near && !prayers?.(iso(now));
  const time = noPrayerTimes ? undefined : said;

  if (!said && !range) {
    const spent = money(tokens);
    if (spent) return { capture: spent, leadingDay: null };
  }

  let period = time?.period ?? null;
  let rest = tokens;
  if (time) {
    let start = time.start;
    const before = tokens[start - 1]?.n ?? "";
    if (!period && before in PERIODS && before.length > 2) {
      period = PERIODS[before]!;
      if (PLAIN_PERIODS.has(before)) start -= 1;
    }
    rest = [...tokens.slice(0, start), ...tokens.slice(time.end)];
  }
  const { day, rest: titleTokens, leads } = takeDay(rest, now);
  const friday = time?.friday ? (now.getDay() === 5 ? now : nextDay(now, 5)) : null;
  if (day?.tonight && !period) period = "night";

  let due = day?.date ?? inherited;
  let clock: string | undefined;
  let ask = false;
  if (time?.near) {
    const near = time.near;
    const at = (date: Date) => {
      const prayer = prayers!(iso(date))![near.prayer];
      return new Date(prayer.getTime() + near.minutes * 60_000);
    };
    let when = at(day?.date ?? friday ?? inherited ?? now);
    // Said after it has gone by, with no day: the next one.
    if (when <= now && !day && !inherited) when = at(addDays(friday ?? now, friday ? 7 : 1));
    due = when;
    clock = clockTime(when.getHours(), when.getMinutes());
  } else if (time) {
    const base = due ?? now;
    const at = (option: { hour: number; nextDay: boolean }) => {
      const date = addDays(base, option.nextDay ? 1 : 0);
      return new Date(
        date.getFullYear(),
        date.getMonth(),
        date.getDate(),
        option.hour,
        time.minute,
      );
    };
    const options = hoursOf(time, period);
    // On today's date, an hour that has gone by isn't the one meant.
    const ahead = options.filter((option) => at(option) > now);
    const possible = ahead.length ? ahead : options;
    due = at(possible[0]!);
    // "الساعة 5" said late at night, with no day: tomorrow's.
    if (!ahead.length && !day && !inherited) due = addDays(due, 1);
    clock = clockTime(possible[0]!.hour, time.minute);
    ask = possible.length > 1;
  }

  const title = words(titleTokens).replace(/^[\s.:-]+|[\s.:-]+$/g, "") || text;
  const aside =
    !said && !day && THINKING.test(tokens[0]?.n ?? "") && !tokens.some((x) => INTENT.test(x.n));
  return {
    capture: title
      ? {
          kind: "task",
          title,
          due: due ? iso(due) : null,
          ...(clock ? { time: clock } : {}),
          ...(ask ? { ask: true as const } : {}),
          ...(time?.near ? { near: time.near } : {}),
          ...(noPrayerTimes ? { noPrayerTimes: true as const } : {}),
          ...(aside ? { aside: true as const } : {}),
        }
      : null,
    leadingDay: leads && day ? day.date : null,
  };
}

/* ------------------------------ the parser ------------------------------ */

const clean = (input: string) =>
  plainDigits(input)
    .replace(/(\d)(و(?:نص|نصف|ربع|تلت|ثلث))(?=\s|$)/g, "$1 $2")
    .trim();

/** The words, with "after iftar" read as after sunset while Ramadan is on. */
function readTokens(text: string, now: Date): Token[] {
  const tokens = tokenize(text);
  if (!tokens.some((token) => IFTAR_WORDS.has(token.n))) return tokens;
  const today = iso(now);
  const phase = ramadanPhase(ramadanMonth(today), today);
  if (phase.kind === "after" || (phase.kind === "before" && phase.daysUntil > 1)) return tokens;
  return tokens.map((token) => (IFTAR_WORDS.has(token.n) ? { ...token, n: IFTAR } : token));
}

/** Everything in what was typed or said, in order. */
export function parseCaptures(
  input: string,
  now = new Date(),
  prayers: PrayerClock | null = null,
): Capture[] {
  const clauses = clean(input)
    // A comma between digits is a decimal ("12,5"), not a list.
    .split(/\s*(?:[،؛;\n]|,(?!\d)|[.!?؟](?=\s))\s*/)
    .filter(Boolean);
  const items: Capture[] = [];
  let inherited: Date | null = null;
  for (const clause of clauses) {
    let clauseDay: Date | null = inherited;
    for (const part of splitClause(readTokens(clause, now), now)) {
      let tokens = part;
      while (tokens.length > 1 && (FILLER.test(tokens[0]!.n) || THEN.has(tokens[0]!.n)))
        tokens = tokens.slice(1);
      if (items.length) tokens = dropAnd(tokens);
      if (!tokens.length || (tokens.length === 1 && FILLER.test(tokens[0]!.n))) continue;
      const { capture, leadingDay } = readItem(tokens, now, clauseDay, prayers);
      if (!capture) continue;
      // "بكرة مذاكرة الساعة 5، جيم الساعة 7": the opening day covers what follows.
      if (leadingDay) inherited = clauseDay = leadingDay;
      else if (capture.kind === "task" && capture.time && capture.due) {
        // A day spoken mid-sentence carries only to linked times in that clause.
        const namedDay = takeDay(tokens, now).day;
        if (namedDay) clauseDay = namedDay.date;
      }
      items.push(capture);
    }
  }
  return items;
}

/** The whole line as one item, however many it could be. */
export function parseCapture(
  input: string,
  now = new Date(),
  prayers: PrayerClock | null = null,
): Capture | null {
  const tokens = readTokens(clean(input), now);
  return tokens.length ? readItem(tokens, now, null, prayers).capture : null;
}

/** The evening reading of an hour that was asked about. */
export function eveningOf(time: string): string {
  const [hour = 0, minute = 0] = time.split(":").map(Number);
  return clockTime((hour % 12) + 12, minute);
}
