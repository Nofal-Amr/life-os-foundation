import { describe, expect, it } from "vitest";

import { prayerTimesFor } from "@/lib/prayer";

import {
  currencyConflict,
  eveningOf,
  parseCapture,
  parseCaptures,
  type PrayerClock,
} from "./capture";

// A Thursday.
const today = new Date(2026, 9, 8, 10);

describe("parseCapture", () => {
  it("reads spending either way round", () => {
    expect(parseCapture("120 lunch", today)).toEqual({
      kind: "spending",
      amount: 120,
      note: "lunch",
    });
    expect(parseCapture("taxi 85.5", today)).toEqual({
      kind: "spending",
      amount: 85.5,
      note: "taxi",
    });
    expect(parseCapture("45", today)).toEqual({ kind: "spending", amount: 45, note: "" });
    expect(parseCapture("١٢٠ فطار", today)).toEqual({
      kind: "spending",
      amount: 120,
      note: "فطار",
    });
  });

  it("reads income with a plus", () => {
    expect(parseCapture("+500 bonus", today)).toEqual({
      kind: "income",
      amount: 500,
      note: "bonus",
    });
    expect(parseCapture("bonus +500", today)).toEqual({
      kind: "income",
      amount: 500,
      note: "bonus",
    });
  });

  it("makes everything else a task, with a due day if one is said", () => {
    expect(parseCapture("call mom", today)).toEqual({ kind: "task", title: "call mom", due: null });
    expect(parseCapture("call mom tomorrow", today)).toEqual({
      kind: "task",
      title: "call mom",
      due: "2026-10-09",
    });
    expect(parseCapture("pay rent sunday", today)).toEqual({
      kind: "task",
      title: "pay rent",
      due: "2026-10-11",
    });
    expect(parseCapture("اتصل بماما بكرة", today)).toEqual({
      kind: "task",
      title: "اتصل بماما",
      due: "2026-10-09",
    });
  });

  it("doesn't take times or numbered things as money", () => {
    expect(parseCapture("5 pm meeting", today)?.kind).toBe("task");
    expect(parseCapture("meet at 5", today)?.kind).toBe("task");
  });

  it("ignores empty input", () => {
    expect(parseCapture("   ", today)).toBeNull();
  });
});

/** "title | day | time | ?" for each item, to read many at once. */
const read = (text: string, now = today) =>
  parseCaptures(text, now).map((item) =>
    item.kind === "task"
      ? [item.title, item.due ?? "-", item.time ?? "-", ...(item.ask ? ["?"] : [])].join(" | ")
      : `${item.kind} ${item.amount} ${item.note}`,
  );

describe("hours", () => {
  it("never takes an hour as money", () => {
    expect(read("مذاكرة الساعة 5")).toEqual(["مذاكرة | 2026-10-08 | 17:00"]);
    expect(read("بكرة عندي دكتور الساعة 5 العصر")).toEqual(["عندي دكتور | 2026-10-09 | 17:00"]);
    expect(read("جيم ٧ الصبح بكرة")).toEqual(["جيم | 2026-10-09 | 07:00"]);
    expect(read("study at 5")).toEqual(["study | 2026-10-08 | 17:00"]);
    expect(read("مشي 5 دقايق")).toEqual(["مشي 5 دقايق | - | -"]);
    expect(read("5 دقايق مشي")).toEqual(["5 دقايق مشي | - | -"]);
    expect(read("جيم من 5 ل 7")).toEqual(["جيم من 5 ل 7 | - | -"]);
    expect(read("lunch 120")).toEqual(["spending 120 lunch"]);
  });

  it("reads hours as they're said", () => {
    expect(read("اجتماع بكرة الساعة خمسة ونص العصر")).toEqual(["اجتماع | 2026-10-09 | 17:30"]);
    expect(read("اجتماع بكرة الساعة تمانية إلا ربع بالليل")).toEqual([
      "اجتماع | 2026-10-09 | 19:45",
    ]);
    expect(read("dentist tomorrow at 5:30pm")).toEqual(["dentist | 2026-10-09 | 17:30"]);
    expect(read("standup tomorrow 14:00")).toEqual(["standup | 2026-10-09 | 14:00"]);
    expect(read("فيلم الساعة 12 بالليل")).toEqual(["فيلم | 2026-10-09 | 00:00"]);
    expect(read("صلاة العصر الساعة 3")).toEqual(["صلاة العصر | 2026-10-08 | 15:00"]);
  });

  it("asks when it could be morning or evening, and only then", () => {
    expect(read("جيم بكرة الساعة 7")).toEqual(["جيم | 2026-10-09 | 07:00 | ?"]);
    // At 10 am, 7 today can only be the evening.
    expect(read("جيم الساعة 7")).toEqual(["جيم | 2026-10-08 | 19:00"]);
    // At 11 pm, 7 with no day is tomorrow's, either one.
    expect(read("جيم الساعة 7", new Date(2026, 9, 8, 23))).toEqual([
      "جيم | 2026-10-09 | 07:00 | ?",
    ]);
    expect(eveningOf("07:30")).toBe("19:30");
  });
});

describe("days in Egyptian Arabic", () => {
  it("reads weekdays and the day after tomorrow", () => {
    expect(read("كلم ماما يوم الحد")).toEqual(["كلم ماما | 2026-10-11 | -"]);
    expect(read("كلم ماما الجمعة الجاية")).toEqual(["كلم ماما | 2026-10-09 | -"]);
    expect(read("بعد بكرة اجتماع")).toEqual(["اجتماع | 2026-10-10 | -"]);
  });

  it("leaves words alone that only look like days", () => {
    expect(read("غدا مع احمد الساعة 2")).toEqual(["غدا مع احمد | 2026-10-08 | 14:00"]);
    expect(read("غدًا اجتماع")).toEqual(["اجتماع | 2026-10-09 | -"]);
    expect(read("كلم الاتنين")).toEqual(["كلم الاتنين | - | -"]);
    expect(read("صلاة الجمعة")).toEqual(["صلاة الجمعة | 2026-10-09 | -"]);
    expect(read("gym every sunday")).toEqual(["gym every sunday | 2026-10-11 | -"]);
  });
});

describe("several things in one sentence", () => {
  const three = ["مذاكرة | 2026-10-08 | 17:00", "جيم | 2026-10-08 | 19:00", "كلم ماما | - | -"];

  it("splits on commas, and on hours when speech has no commas", () => {
    expect(read("مذاكرة الساعة 5، جيم الساعة 7، كلم ماما")).toEqual(three);
    expect(read("مذاكرة الساعة خمسة وجيم الساعة سبعة وكلم ماما")).toEqual(three);
    expect(read("مذاكرة الساعة 5 جيم الساعة 7 كلم ماما")).toEqual(three);
    expect(read("study at 5 and gym at 7, call mom")).toEqual([
      "study | 2026-10-08 | 17:00",
      "gym | 2026-10-08 | 19:00",
      "call mom | - | -",
    ]);
  });

  it("mixes money and tasks, and keeps decimals whole", () => {
    expect(read("120 غدا، كلم ماما بكرة")).toEqual([
      "spending 120 غدا",
      "كلم ماما | 2026-10-09 | -",
    ]);
    expect(read("12,5 coffee")).toEqual(["spending 12.5 coffee"]);
  });

  it("carries an opening day to what follows", () => {
    expect(read("بكرة مذاكرة الساعة 5 العصر، جيم الساعة 7 بالليل")).toEqual([
      "مذاكرة | 2026-10-09 | 17:00",
      "جيم | 2026-10-09 | 19:00",
    ]);
  });

  it("keeps words that start with و", () => {
    expect(read("جيم الساعة 5، ورشة الساعة 7، وليد بكرة")).toEqual([
      "جيم | 2026-10-08 | 17:00",
      "ورشة | 2026-10-08 | 19:00",
      "وليد | 2026-10-09 | -",
    ]);
  });

  it("finds the things to do in a long spoken ramble, and sets thinking aloud aside", () => {
    const items = parseCaptures(
      "أوكي، أنا مش عارفة أبدأ منين، عندي onboarding للفريق الجديد بكرة الساعة 11 الصبح، محتاجة أكتب الـ guidelines وعندي meetings كتير، الامتحانات داخلة محتاجة أعمل جدول المذاكرة",
      today,
    );
    expect(items.map((item) => (item.kind === "task" ? [item.title, !!item.aside] : []))).toEqual([
      ["أنا مش عارفة أبدأ منين", true],
      ["عندي onboarding للفريق الجديد", false],
      ["محتاجة أكتب الـ guidelines", false],
      ["عندي meetings كتير", false],
      ["الامتحانات داخلة محتاجة أعمل جدول المذاكرة", false],
    ]);
    expect(items[1]).toMatchObject({ due: "2026-10-09", time: "11:00" });
  });

  it("can still read the whole line as one", () => {
    expect(parseCapture("buy milk, eggs", today)).toEqual({
      kind: "task",
      title: "buy milk, eggs",
      due: null,
    });
  });
});

describe("times given by a prayer", () => {
  // The same hours every day, to read the answers easily.
  const prayers: PrayerClock = (date) => {
    const at = (time: string) => new Date(`${date}T${time}:00`);
    return {
      fajr: at("04:30"),
      dhuhr: at("12:45"),
      asr: at("16:00"),
      maghrib: at("18:30"),
      isha: at("19:45"),
    };
  };
  const near = (text: string, now = today, clock: PrayerClock | null = prayers) =>
    parseCaptures(text, now, clock).map((item) =>
      item.kind === "task"
        ? [item.title, item.due ?? "-", item.time ?? "-", ...(item.ask ? ["?"] : [])].join(" | ")
        : `${item.kind} ${item.amount} ${item.note}`,
    );

  it("puts it a little after or before that prayer", () => {
    expect(near("أذاكر بعد العصر")).toEqual(["أذاكر | 2026-10-08 | 16:20"]);
    expect(near("بعد العصر أذاكر")).toEqual(["أذاكر | 2026-10-08 | 16:20"]);
    expect(near("أسلم التقرير قبل المغرب")).toEqual(["أسلم التقرير | 2026-10-08 | 18:10"]);
    expect(near("أكلم ماما بعد صلاة العشاء")).toEqual(["أكلم ماما | 2026-10-08 | 20:05"]);
    expect(near("study after asr")).toEqual(["study | 2026-10-08 | 16:20"]);
    expect(parseCapture("أذاكر بعد العصر", today, prayers)).toMatchObject({
      near: { prayer: "asr", minutes: 20 },
    });
  });

  it("keeps the distance that was said", () => {
    expect(near("جيم بعد المغرب بساعة")).toEqual(["جيم | 2026-10-08 | 19:30"]);
    expect(near("جيم بعد المغرب بساعة ونص")).toEqual(["جيم | 2026-10-08 | 20:00"]);
    expect(near("جيم قبل المغرب بنص ساعة")).toEqual(["جيم | 2026-10-08 | 18:00"]);
    expect(near("جيم بعد العصر ب ١٠ دقايق")).toEqual(["جيم | 2026-10-08 | 16:10"]);
    expect(near("جيم بعد العصر بعشر دقايق")).toEqual(["جيم | 2026-10-08 | 16:10"]);
    expect(near("جيم بعد العصر على طول")).toEqual(["جيم | 2026-10-08 | 16:00"]);
    expect(near("gym 30 minutes after maghrib")).toEqual(["gym | 2026-10-08 | 19:00"]);
    // How long it takes isn't how far from the prayer.
    expect(near("مشي 10 دقايق بعد العصر")).toEqual(["مشي 10 دقايق | 2026-10-08 | 16:20"]);
  });

  it("takes the day that was said, or the next time it comes", () => {
    expect(near("بكرة بعد الفجر أقرا")).toEqual(["أقرا | 2026-10-09 | 04:50"]);
    expect(near("كلم ماما يوم السبت بعد العصر")).toEqual(["كلم ماما | 2026-10-10 | 16:20"]);
    // At 10 pm, today's Asr has gone by.
    expect(near("أذاكر بعد العصر", new Date(2026, 9, 8, 22))).toEqual([
      "أذاكر | 2026-10-09 | 16:20",
    ]);
    expect(near("غدا العيلة بعد صلاة الجمعة")).toEqual(["غدا العيلة | 2026-10-09 | 13:05"]);
  });

  it("splits a sentence with several of them", () => {
    const two = ["أذاكر | 2026-10-08 | 16:20", "أكلم ماما | 2026-10-08 | 18:50"];
    expect(near("بعد العصر أذاكر وبعد المغرب أكلم ماما")).toEqual(two);
    expect(near("أذاكر بعد العصر وأكلم ماما بعد المغرب")).toEqual(two);
    expect(near("أذاكر بعد العصر وبعد المغرب أكلم ماما")).toEqual(two);
    expect(near("بكرة بعد العصر أذاكر، بعد المغرب جيم، 120 غدا")).toEqual([
      "أذاكر | 2026-10-09 | 16:20",
      "جيم | 2026-10-09 | 18:50",
      "spending 120 غدا",
    ]);
  });

  it("lets a clock hour win, with the prayer saying which half of the day", () => {
    expect(near("اجتماع بكرة الساعة 5 بعد الضهر")).toEqual(["اجتماع | 2026-10-09 | 17:00"]);
    expect(near("اجتماع بكرة 5 بعد الضهر")).toEqual(["اجتماع | 2026-10-09 | 17:00"]);
    expect(near("بكرة بعد العصر الساعة 5 اجتماع")).toEqual(["اجتماع | 2026-10-09 | 17:00"]);
  });

  it("makes no hour up when prayer times aren't known", () => {
    expect(near("أذاكر بعد العصر", today, null)).toEqual(["أذاكر بعد العصر | - | -"]);
    expect(near("أذاكر بعد العصر وأكلم ماما بكرة", today, () => null)).toEqual([
      "أذاكر بعد العصر | - | -",
      "أكلم ماما | 2026-10-09 | -",
    ]);
    expect(parseCapture("أذاكر بعد العصر", today)).toMatchObject({ noPrayerTimes: true });
  });

  it("counts after taraweeh from Isha", () => {
    // Isha is 19:45 here; taraweeh is taken as an hour and a half after it.
    expect(near("أزور جدتي بعد التراويح")).toEqual(["أزور جدتي | 2026-10-08 | 21:15"]);
    expect(near("بعد صلاة التراويح بنص ساعة جيم")).toEqual(["جيم | 2026-10-08 | 21:45"]);
    expect(near("gym after taraweeh")).toEqual(["gym | 2026-10-08 | 21:15"]);
    expect(near("أتوضى قبل التراويح")).toEqual(["أتوضى | 2026-10-08 | 19:25"]);
    expect(near("درس الساعة 10 بعد التراويح")).toEqual(["درس | 2026-10-08 | 22:00"]);
  });

  it("reads after iftar as sunset in Ramadan, and breakfast otherwise", () => {
    const ramadan = new Date(2027, 1, 10, 9);
    expect(near("شاي بعد الفطار", ramadan)).toEqual(["شاي | 2027-02-10 | 18:50"]);
    expect(near("شاي بعد الإفطار بساعة", ramadan)).toEqual(["شاي | 2027-02-10 | 19:30"]);
    expect(near("walk before iftar", ramadan)).toEqual(["walk | 2027-02-10 | 18:10"]);
    expect(near("الدوا بعد الفطار")).toEqual(["الدوا بعد الفطار | - | -"]);
  });

  it("leaves words alone that only look like it", () => {
    expect(near("بعد بكرة اجتماع")).toEqual(["اجتماع | 2026-10-10 | -"]);
    expect(near("أكلمه بعد الجمعة")).toEqual(["أكلمه بعد الجمعة | 2026-10-09 | -"]);
    expect(near("بعد الشغل أنام")).toEqual(["بعد الشغل أنام | - | -"]);
    expect(near("صلاة العصر في المسجد")).toEqual(["صلاة العصر في المسجد | - | -"]);
  });

  it("follows the real prayer time of each day", () => {
    const cairo: PrayerClock = (date) =>
      prayerTimesFor(30.0444, 31.2357, "Egyptian", "shafi", date);
    for (const now of [new Date(2026, 9, 8, 0, 1), new Date(2027, 1, 10, 0, 1)]) {
      const item = parseCapture("أذاكر بعد العصر", now, cairo);
      const day = item?.kind === "task" ? item.due! : "";
      const due = new Date(`${day}T${item?.kind === "task" ? item.time : ""}:00`);
      expect(due.getTime() - cairo(day)!.asr.getTime()).toBe(20 * 60_000);
    }
  });
});

describe("Egyptian quick capture", () => {
  it.each([
    "٣ بيضات",
    "٢ لتر مياه",
    "٢٥٠ جرام فراخ",
    "٥٠ صفحة من الكتاب",
    "٣ مجموعات ضغط",
    "10 pushups",
    "مياه لتر ٢",
  ])("does not charge %s", (input) => {
    expect(parseCapture(input, today)?.kind).toBe("task");
  });
  it("accepts explicit expenses", () => {
    expect(parseCapture("دفعت ١٢٠ غدا", today)).toEqual({
      kind: "spending",
      amount: 120,
      note: "غدا",
    });
    expect(parseCapture("صرفت ٥٠ مواصلات", today)).toEqual({
      kind: "spending",
      amount: 50,
      note: "مواصلات",
    });
  });
  it("checks account and display units before saving", () => {
    expect(currencyConflict("دولار اشتراك", "EGP", "EGP")).toBe(true);
    expect(currencyConflict("USD", "USD", "EGP")).toBe(true);
    expect(currencyConflict("جنيه مواصلات", null, "EGP")).toBe(false);
    expect(currencyConflict("دولار اشتراك", "USD", "USD")).toBe(false);
  });
  it("keeps the second linked appointment on the spoken day", () => {
    expect(
      parseCaptures("عندي دكتور بكرة الساعة 5 العصر وجيم الساعة 8 بالليل", today),
    ).toMatchObject([
      { due: "2026-10-09", time: "17:00" },
      { due: "2026-10-09", time: "20:00" },
    ]);
    expect(parseCapture("بكرة الساعة 9ونص الصبح اجتماع", today)).toMatchObject({ time: "09:30" });
  });
});
