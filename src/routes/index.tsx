import { Link, createFileRoute, redirect } from "@tanstack/react-router";
import { TryDemoButton } from "@/components/app/DemoBanner";
import {
  ArrowRight,
  Languages,
  RotateCcw,
  CalendarClock,
  Orbit,
  BellRing,
  CheckSquare,
  CloudOff,
  HeartPulse,
  LayoutDashboard,
  Lock,
  Moon,
  Smartphone,
  Wallet,
} from "lucide-react";
import { useState } from "react";

import { Button } from "@/components/ui/button";
import { currentUser } from "@/lib/session";
import { cn } from "@/lib/utils";
import { getLang, setLang, useT, t } from "@/lib/i18n";
import { parseCaptures } from "@/data/capture";

export const Route = createFileRoute("/")({
  ssr: false,
  head: () => ({
    meta: [
      { title: "Life OS · Your day, money, body and prayers in one calm place" },
      {
        name: "description",
        content:
          "A private personal system for tasks, money, health and prayer. It only shows what you logged, and it works offline.",
      },
    ],
  }),
  // Signed in already: straight to Today. getSession works offline too.
  beforeLoad: async () => {
    if (await currentUser()) throw redirect({ to: "/dashboard" });
  },
  component: Intro,
});

const SECTIONS = [
  {
    key: "today",
    label: "Today",
    icon: LayoutDashboard,
    title: "One next step, not a wall of lists",
    body: "Today picks the one thing to do next and keeps the rest out of the way. Week lays out what is due and what you already did. Time tracks how long things take, from gaming to deep work.",
    points: ["Next action", "Week view", "Timers for tasks and activities"],
  },
  {
    key: "do",
    label: "Do",
    icon: CheckSquare,
    title: "Tasks that fit the day you actually have",
    body: "Tasks, projects, goals and habits in one place. Split a big task across several days, shrink it into a first small step, or time it while you work.",
    points: ["Split across days", "Shrink it", "Projects and goals"],
  },
  {
    key: "money",
    label: "Money",
    icon: Wallet,
    title: "What you can still spend before payday",
    body: "Log spending in two taps and see what is left. Savings accounts stay separate, recurring costs show up before they land, and prepaid electricity readings show which price tier you are in.",
    points: ["Left to spend", "Separate accounts", "Electricity tiers"],
  },
  {
    key: "body",
    label: "Body",
    icon: HeartPulse,
    title: "Health from your own readings",
    body: "Meals in a tap, weight, sleep and medication. On Android, steps and sleep can come straight from Samsung Health, and you can import your past Samsung data.",
    points: ["Quick meals", "Samsung Health", "History charts"],
  },
  {
    key: "spirit",
    label: "Spirit",
    icon: Moon,
    title: "Prayers, logged the way they happened",
    body: "Mark each prayer as in jamaah, on time, clutch (just before the time ran out), late or missed. Prayer times come from your location, and a reminder can arrive before and at the time itself.",
    points: ["Four prayer statuses", "Prayer-time reminders", "History you can read"],
  },
] as const;

const PRINCIPLES = [
  {
    icon: CheckSquare,
    title: "Only what you logged",
    body: "No invented scores or targets. A chart with too little data says so instead of guessing.",
  },
  {
    icon: CloudOff,
    title: "Works offline",
    body: "Open it with no signal and it shows your last data. Changes wait and sync when you are back online.",
  },
  {
    icon: Lock,
    title: "Private to you",
    body: "Your entries are tied to your account and visible only to you.",
  },
  {
    icon: BellRing,
    title: "Gentle by default",
    body: "No streaks shouting at you. If you like a game, switch on the RPG skin for levels and XP worked out from your real logs.",
  },
] as const;

const sectionsAr = {
  today: [
    "ابدأ بخطوة واحدة",
    "شوف المهمة اللي تقدر تبدأها دلوقتي، وافتح مؤقت التركيز وقت ما تكون جاهز.",
    "خطوتك التالية",
    "خطة الأسبوع",
    "المؤقت",
  ],
  do: [
    "قسّم المهمة الكبيرة",
    "وزّع الخطوات على أيام مختلفة واربط المهام بالمشروع اللي بتشتغل عليه.",
    "خطوات صغيرة",
    "المشاريع",
    "الأهداف",
  ],
  money: [
    "فاضل كام لحد القبض؟",
    "سجّل مصاريفك وشوف المتبقي بعد الفواتير القادمة والمبلغ اللي حابب تحتفظ بيه.",
    "المتاح",
    "الحسابات",
    "الفواتير",
  ],
  body: [
    "صحتك من واقع تسجيلاتك",
    "سجّل وجباتك ونومك ووزنك. تقدر كمان تربط بيانات الخطوات والنوم من Samsung Health على أندرويد.",
    "الوجبات",
    "النوم",
    "سجل القياسات",
  ],
  spirit: [
    "نظّم يومك حول الصلاة",
    "شوف مواقيت الصلاة حسب موقعك وسجّل صلواتك واختار مواعيد التذكير.",
    "المواقيت",
    "التذكيرات",
    "الأذكار",
  ],
};
const principlesAr = [
  ["من تسجيلاتك بس", "لو البيانات مش كفاية لرسم اتجاه واضح، هنقول لك كده."],
  ["معاك من غير نت", "ارجع للصفحات المحفوظة على جهازك. التعديلات بتتزامن لما الاتصال يرجع."],
  ["خصوصيتك", "تسجيلاتك الشخصية مرتبطة بحسابك. إنت بتختار إيه تشاركه في المساحات المشتركة."],
  ["على مهلك", "مفيش عقوبة على الأيام اللي فاتتك. تقدر تختار وضع اللعب من الإعدادات."],
];

function Intro() {
  useT();
  const ar = getLang() === "ar";
  return (
    <div className="min-h-[100dvh] bg-background text-foreground">
      <header className="mx-auto flex max-w-6xl items-center justify-between px-4 py-4 md:px-8">
        <span
          dir="ltr"
          className="inline-flex items-center gap-2 text-lg font-semibold tracking-tight"
        >
          <Orbit className="size-6 text-primary" aria-hidden="true" />
          Life OS
        </span>
        <div className="flex items-center gap-1 sm:gap-3">
          <Button
            type="button"
            variant="ghost"
            className="min-h-11 gap-1.5 px-2"
            lang={ar ? "en" : "ar"}
            onClick={() => setLang(ar ? "en" : "ar")}
          >
            <Languages className="size-4" aria-hidden="true" />
            {ar ? "English" : "العربية"}
          </Button>
          <Button asChild variant="ghost" size="sm">
            <Link to="/auth">{t("Sign in")}</Link>
          </Button>
        </div>
      </header>

      <main>
        <Hero key={ar ? "ar" : "en"} />
        <Principles />
        <Everywhere />
        <Closing />
      </main>

      <footer className="mx-auto flex max-w-6xl flex-wrap items-center justify-between gap-2 border-t border-border px-4 py-6 text-sm text-muted-foreground md:px-8">
        <span>{t("Life OS")}</span>
        <nav className="flex flex-wrap gap-4">
          <Link to="/privacy" className="underline-offset-4 hover:text-foreground hover:underline">
            {t("Privacy")}
          </Link>
          <Link to="/terms" className="underline-offset-4 hover:text-foreground hover:underline">
            {t("Terms")}
          </Link>
          <Link to="/auth" className="underline-offset-4 hover:text-foreground hover:underline">
            {t("Sign in")}
          </Link>
        </nav>
      </footer>
    </div>
  );
}

function CapturePreview() {
  const ar = getLang() === "ar";
  const example = ar
    ? "بكرة اجتماع الساعة ٩ الصبح، صرفت ٥٠ مواصلات"
    : "Meeting tomorrow at 9am, 50 transport";
  const [line, setLine] = useState(example);
  const items = parseCaptures(line);
  return (
    <section
      aria-label={ar ? "تجربة التسجيل" : "Capture preview"}
      className="relative min-w-0 rounded-[1.6rem] border border-primary/20 bg-card p-4 shadow-[0_18px_60px_-32px_var(--primary)] sm:p-6"
    >
      <div className="mb-4 flex items-center justify-between gap-2">
        <h2 className="font-semibold">{t("Quick capture")}</h2>
        <button
          type="button"
          onClick={() => setLine(example)}
          className="inline-flex min-h-10 items-center gap-1.5 text-sm text-muted-foreground hover:text-foreground"
        >
          <RotateCcw aria-hidden="true" className="size-3.5" />
          {ar ? "رجّع المثال" : "Reset example"}
        </button>
      </div>
      <textarea
        aria-label={ar ? "جرّب جملة" : "Try a sentence"}
        dir="auto"
        maxLength={220}
        rows={2}
        value={line}
        onChange={(e) => setLine(e.target.value)}
        className="w-full resize-none rounded-xl border border-primary/30 bg-primary/5 px-4 py-3 text-base leading-relaxed outline-none focus-visible:ring-2 focus-visible:ring-primary"
      />
      <ul aria-live="polite" className="min-h-32 divide-y divide-border/70">
        {items.map((item, index) => {
          const Icon = item.kind === "task" ? CalendarClock : Wallet;
          const label = item.kind === "task" ? item.title : item.note;
          const detail =
            item.kind === "task"
              ? [
                  t("Task"),
                  item.due,
                  item.ask ? (ar ? "صباحًا أم مساءً؟" : "AM or PM?") : item.time,
                ]
                  .filter(Boolean)
                  .join(" · ")
              : t(item.kind === "income" ? "Income" : "Spending") + " · " + item.amount;
          return (
            <li key={index} className="flex min-h-16 items-center gap-3 py-2">
              <span className="grid size-9 shrink-0 place-items-center rounded-xl bg-primary/10 text-primary">
                <Icon className="size-4" aria-hidden="true" />
              </span>
              <div className="min-w-0">
                <bdi className="block font-medium [overflow-wrap:anywhere]">{label}</bdi>
                <span className="block text-sm text-muted-foreground">{detail}</span>
              </div>
            </li>
          );
        })}
      </ul>
      <p className="mt-3 flex items-center gap-2 text-xs leading-relaxed text-muted-foreground">
        <Lock className="size-3.5 shrink-0" aria-hidden="true" />
        {ar
          ? "جرّب جملة من عندك. المعاينة دي مش بتتحفظ."
          : "Edit the example to try it. This preview isn’t saved."}
      </p>
    </section>
  );
}

function Hero() {
  const ar = getLang() === "ar";
  const [active, setActive] = useState<(typeof SECTIONS)[number]["key"]>("today");
  const section = SECTIONS.find((item) => item.key === active)!;

  const translated = sectionsAr[section.key];
  return (
    <section className="mx-auto grid max-w-6xl gap-8 px-4 pb-14 pt-6 md:grid-cols-[1.05fr_1fr] md:items-center md:gap-12 md:px-8 md:pb-20 md:pt-16">
      <div className="animate-in fade-in slide-in-from-bottom-2 duration-500 ease-out">
        <h1 className="text-balance text-4xl font-semibold leading-[1.13] tracking-[-0.035em] rtl:leading-[1.45] rtl:tracking-normal md:text-6xl">
          {ar ? "يومك يبدأ" : "Your day starts"}{" "}
          <span className="text-primary">{ar ? "بخطوة واحدة." : "with one step."}</span>
        </h1>
        <p className="mt-5 max-w-[46ch] text-lg text-muted-foreground">
          {ar
            ? "اكتب مواعيدك ومصاريفك بالمصري أو بالإنجليزي. راجع اللي فهمه Life OS، واختار إيه يتحفظ."
            : "Type a plan or an expense in English or Egyptian Arabic. Check what Life OS picked up, then choose what to save."}
        </p>
        <div className="mt-6 flex flex-wrap gap-3">
          <Button asChild size="lg" className="px-6">
            <Link to="/auth" search={{ mode: "signup" } as never}>
              {t("Get started")}
              <ArrowRight className="size-4 rtl:rotate-180" aria-hidden="true" />
            </Link>
          </Button>
          <TryDemoButton />
        </div>
      </div>

      <CapturePreview />
      {/* The five sections of the app. Pick one to see what it does. */}
      <div className="min-w-0 rounded-2xl border border-border bg-card p-2 md:col-span-2">
        <div
          role="tablist"
          aria-label={t("Sections of Life OS")}
          className="grid grid-cols-5 gap-1 rounded-xl bg-muted p-1"
        >
          {SECTIONS.map(({ key, label, icon: Icon }) => {
            const selected = key === active;
            return (
              <button
                key={key}
                type="button"
                role="tab"
                id={`tab-${key}`}
                aria-selected={selected}
                aria-controls="section-panel"
                tabIndex={selected ? 0 : -1}
                onClick={() => setActive(key)}
                onKeyDown={(event) => {
                  const step = event.key === "ArrowRight" ? 1 : event.key === "ArrowLeft" ? -1 : 0;
                  if (!step) return;
                  event.preventDefault();
                  const index = SECTIONS.findIndex((item) => item.key === key);
                  const next =
                    SECTIONS[(index + (ar ? -step : step) + SECTIONS.length) % SECTIONS.length]!;
                  setActive(next.key);
                  document.getElementById(`tab-${next.key}`)?.focus();
                }}
                className={cn(
                  "flex min-h-14 flex-col items-center justify-center gap-1 rounded-lg px-1 text-xs transition-[color,background-color,scale] duration-150 ease-out active:scale-[0.97]",
                  selected
                    ? "bg-card font-medium text-foreground shadow-sm"
                    : "text-muted-foreground hover:text-foreground",
                )}
              >
                <Icon
                  className={cn("size-5", selected && "text-primary")}
                  strokeWidth={1.75}
                  aria-hidden="true"
                />
                {t(label)}
              </button>
            );
          })}
        </div>

        <div
          id="section-panel"
          role="tabpanel"
          aria-labelledby={`tab-${section.key}`}
          className="px-4 pb-5 pt-6 md:px-6"
        >
          {/* Keyed so each section eases in when picked. */}
          <div
            key={section.key}
            className="animate-in fade-in slide-in-from-bottom-1 duration-200 ease-out"
          >
            <h2 className="text-xl font-semibold tracking-[-0.015em]">
              {ar ? translated[0] : section.title}
            </h2>
            <p className="mt-3 text-sm leading-relaxed text-muted-foreground">
              {ar ? translated[1] : section.body}
            </p>
            <ul className="mt-5 flex flex-wrap gap-2">
              {(ar ? translated.slice(2) : section.points).map((point) => (
                <li
                  key={point}
                  className="rounded-full border border-border bg-background px-3 py-1.5 text-sm"
                >
                  {point}
                </li>
              ))}
            </ul>
          </div>
        </div>
      </div>
    </section>
  );
}

function Principles() {
  return (
    <section className="border-y border-border bg-card/40">
      <div className="mx-auto grid max-w-6xl gap-10 px-4 py-20 md:grid-cols-[0.8fr_1.2fr] md:px-8 md:py-24">
        <h2 className="max-w-[16ch] text-3xl font-semibold leading-tight tracking-[-0.025em] md:text-4xl">
          {t("Built to be honest with you.")}
        </h2>
        <dl className="grid gap-x-10 gap-y-9 sm:grid-cols-2">
          {PRINCIPLES.map(({ icon: Icon, title, body }, index) => (
            <div key={title}>
              <dt className="flex items-center gap-2.5 font-medium">
                <Icon className="size-[18px] text-primary" strokeWidth={1.75} aria-hidden="true" />
                {getLang() === "ar" ? principlesAr[index]?.[0] : title}
              </dt>
              <dd className="mt-2 text-sm leading-relaxed text-muted-foreground">
                {getLang() === "ar" ? principlesAr[index]?.[1] : body}
              </dd>
            </div>
          ))}
        </dl>
      </div>
    </section>
  );
}

function Everywhere() {
  return (
    <section className="mx-auto max-w-6xl px-4 py-20 md:px-8 md:py-24">
      <h2 className="max-w-[20ch] text-3xl font-semibold leading-tight tracking-[-0.025em] md:text-4xl">
        {t("On your laptop and in your pocket.")}
      </h2>
      <div className="mt-10 grid gap-4 md:grid-cols-3">
        <div className="stat-card p-4 sm:p-6 md:col-span-2">
          <Smartphone className="size-6 text-primary" strokeWidth={1.75} aria-hidden="true" />
          <h3 className="mt-4 text-lg font-semibold">
            {t("The web and the Android app stay in sync")}
          </h3>
          <p className="mt-2 max-w-[52ch] text-sm leading-relaxed text-muted-foreground">
            {t(
              "Log a meal on your phone and it is on your laptop the next time you open it. On Android you also get reminders for prayers and tasks, a timer in your notifications, and Samsung Health.",
            )}
          </p>
        </div>
        <div className="stat-card p-4 sm:p-6">
          <BellRing className="size-6 text-primary" strokeWidth={1.75} aria-hidden="true" />
          <h3 className="mt-4 text-lg font-semibold">{t("One button to log anything")}</h3>
          <p className="mt-2 text-sm leading-relaxed text-muted-foreground">
            {t(
              "Spending, a meal, a timer, a task, a note or a prayer, from any page in a tap or two.",
            )}
          </p>
        </div>
      </div>
    </section>
  );
}

function Closing() {
  return (
    <section className="mx-auto max-w-6xl px-4 pb-24 md:px-8">
      <div className="stat-card flex flex-col items-start gap-6 p-8 md:flex-row md:items-center md:justify-between md:p-10">
        <div>
          <h2 className="text-2xl font-semibold tracking-[-0.02em] md:text-3xl">
            {t("Start with a blank page.")}
          </h2>
          <p className="mt-2 max-w-[48ch] text-muted-foreground">
            {t(
              "Nothing is filled in for you. Setup lets you switch off what you don't need, and you can change it any time.",
            )}
          </p>
        </div>
        <Button asChild size="lg" className="px-6">
          <Link to="/auth" search={{ mode: "signup" } as never}>
            {t("Get started")}
            <ArrowRight className="size-4" aria-hidden="true" />
          </Link>
        </Button>
      </div>
    </section>
  );
}
