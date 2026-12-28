import { describe, expect, it } from "vitest";

import { eveningOf, parseCapture, parseCaptures } from "./capture";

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
