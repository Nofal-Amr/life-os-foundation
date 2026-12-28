---
tags:
  - decision
  - moc
updated: 2026-09-22
---

# Decisions

## No Capacitor

The Android app is a hand-built WebView (aapt2/javac/d8). Smaller, no Gradle, full control of the bridge. See [[Android app]].

## Vercel, not Lovable

Deploys from `main`. See [[Hosting and deploy]].

## Redesign in place

Kept the two Stitch looks; unified radii and cards, Hanken Grotesk, 12px floor, one mobile menu (bottom bar "More"), sliding tab underline. See [[Design system]].

## Derived links over new columns

Projects ↔ goals come from task links, so no migration was needed. See [[Data model#Links (derived, no extra columns)]].

## Guess, then let the user choose

Habit categories are guessed from names and marked "(guessed)". See [[Habits]].

## Games are opt-in

XP, levels and streaks only in the RPG skin, each explained. See [[Skins - Serious and RPG]].

## Conservative security headers

No script CSP yet (needs nonces for the inline theme script); everything else on. See [[Supabase and security]].

## Script CSP with nonces (2026-11-12)

Branch `fix/csp`: per-request nonce, `strict-dynamic`, production only. Replaces the conservative headers above once merged.

## Ship the web first, calm and simple (2026-11-12)

Native app paused until the owner approves the web design. Today shows one next action plus Log tiles; one + button; Reflect compiles single lines into the daily review. See [[Handoff - next session]].

## Benchmark every audit against 14 products (2026-11-12)

Learn principles, never merge apps: lead with faith, payday money and one-line capture; make areas opt-in; goals drive daily actions; evening ritual. Full report: `docs/research/2026-11-12-competitive-benchmark.md` (branch `docs/competitive-benchmark`).

## Prayer wake-up alarms on the phone's own clock (2026-11-12)

The alarm is a wake-up aid, mainly for a sleepy Fajr. It is **not** a replacement for the adhan: adhan sounds are only postponed (not for now) and stay on the roadmap. Beside each prayer (including Shurooq) one tap sets an alarm in the phone's Clock app, a few minutes before the prayer (default 10, chosen with a slider; for example 20 for Shurooq). "I am sleepy, open the app, tap the Fajr alarm." Android only, via the app bridge; the plain website says it needs the Android app. See [[Competitor - Azka Qibla Finder]].

## Relationships as a people graph (2026-11-13)

Obsidian-style map with "Me" at the centre: closest, family, relatives. Picking a person makes their side glow, and nothing hides. Each person has a check-in cadence, a contact log, a goal, a birthday and basic info. Reminder rules are editable by group or person, with exceptions (for example "no birthday reminders for cousins, except X"). Calm, with no scores. Session: relationships.

## Daily notes first, markdown plans in (2026-11-13)

Notes opens on today's dated note, which autosaves and syncs live across devices. A documented plan-markdown format (goal, then projects, then tasks with dates, priority and weeks) plus an importer with a preview. A copyable prompt makes ChatGPT or Claude output that format, for example the 4-week career plan. Sessions: notes-and-import; Google Calendar sync in gcal-sync (needs the owner's Google OAuth client).

## at-a-glance merged into main (2026-11-13)

The owner approved it, so the native app and the music remote move onto main. Session: merge-at-a-glance.

## Duha live for real accounts (2026-11-15)

The owner asked Claude to run the `prayer_duha` migration; applied and checked (the prayer log constraint allows `duha`). PR #46 switched `DUHA_IN_DATABASE` on.

## Logo direction, parked (2026-11-15)

The **life** part of the life-and-death cycle (also energy, power), from Arabic calligraphy, readable in English, not a literal plant. Owner liked the swelling pen-stroke ن with a diamond nuqta; wants an English link (ل = L candidate). Parked by the owner; see [[Logo - status]].

## Simplify before adding (2026-11-17)

Before new vision-plan features, check that everything works and make the app calm, even with every area on. The order is in `docs/superpowers/specs/2026-11-17-simplify-before-adding.md`. Week + Calendar become **Plan**; Daily review + Insights become **Review**; the "4 of 12" ring moves from Today to Review.

## Areas as segments (2026-11-17, idea)

Each area (Work, Spirit…) gets its own tasks, notes and the rest. Needs an `area` column (DB change, ask first).

## Gym (2026-11-17)

Gym stays inside Body. Tables applied with the owner's OK. Wanted next: plan, then log, and Galaxy Watch workouts via Health Connect.

## Quran text (2026-11-17)

Quran passages carry full standard tashkeel, from Tanzil's text, never typed by hand.

## Everything on GitHub (2026-11-17)

The owner must be able to continue without any AI: `docs/owner/README.md`, with the rules in `.claude/skills/life-os/`.

## Plan side and doing side (2026-11-17)

Food and Gym each have a **plan** (what you mean to do) and a **log** (what happened), plus a `.md` import like Import a plan. Tables applied with the owner's OK (`20261117120000_food_gym_plans.sql`). Gym is built (#65); Food's plan side is next. Planned vs logged is shown side by side, never scored.

## Exercise library (2026-11-17)

Gym uses free-exercise-db (public domain, 876 exercises with steps and photos), not a typed list. Text ships with the app; photos load on tap from the source, pinned to one commit. English first.

## Work: corrections and holidays (2026-11-17)

Admin corrections win over raw taps everywhere, the clock card included. A wrong tap can be removed (the original stays stored). Every tap shows; pay is first in → last out. Days still to come are never "absent". Company official holidays live in the rules JSON. The day-penalty size is the company's setting (VONKAI is at 30 = 3.33%; the owner wants 5% = 20, and sets it).

## Quran verse signs (2026-11-17)

Each verse ends with its number in ornate brackets (﴿١﴾); the basmala sits on its own line when it isn't a numbered verse.

## Egypt holidays (2026-11-17)

Nager.Date is the source, with its decree-shifted dates (moved to Thursday). Egypt's missing Islamic days (Eid al-Fitr, Arafah) are filled in from Umm al-Qura as expected dates. Don't guess the Thursday shift for future years.

## InBody (2026-11-17, next)

InBody results go into `health_samples` (`source: "inbody"`), no new table.

## Work and Study as spaces, no new tables (2026-11-18)
Work and Study each have Tasks, Notes, Ideas and Calendar tabs. Tasks live in one project per space, notes and ideas carry the `work`/`study` (+`idea`) tags. The main calendar shows or hides each space (Settings → Calendar), stored as `calendar:hide-work` / `calendar:hide-study` in `enabled_modules`. Work is an opt-in module and shows without a company. (PR 78)

## Move whole projects into a space (2026-11-18)
A project (with every task and subtask) can be moved to Work or Study and back: Projects ⋯ menu, or "Bring in a project" in the space's Tasks tab. Stored as `space:<work|study>:<projectId>` in `enabled_modules`; no task is touched, so moving back is lossless. Moving in switches the space on. (PR 83)

## Study schedule from a screenshot, the user's own AI (2026-11-18)
Like Bring a plan: copy a prompt, paste it with the screenshot into any AI chat, paste the answer back, check the list, add. Life OS sends nothing to an AI. "Read it on this phone" uses the on-device reader (tesseract) for clean lists; grids are better read by the AI chat. Format: `CLASS | weekday | HH:MM | HH:MM | course | room` and `EXAM | YYYY-MM-DD | HH:MM | course | name`. (PR 84)

## Attendance: admins can remove any single tap (2026-11-18)
A wrong tap mid-day (e.g. out 9:12, in 9:44) is removed with a correction whose value is `drop:<time>` (no DB change). The sheet, clock card and Excel all read it via `tapCorrection`. (PR 82)

## Evening ritual (2026-11-18)
"Close the day" from 6 pm on Today and in the daily review: tick what's done, move the rest to tomorrow, with Undo. (PR 80)

## Three Android builds (2026-11-18)
Full (the owner's: Life Connect + SMS and notification reading), Standard (Life Connect without SMS/notification reading) and Global (no Life Connect at all; the one for Google Play and other stores). Manifest markers `full:` and `connect:` decide what each build keeps. The native app will get the same split once it has Life Connect. (PR 89)

## Life Connect: sender role in its own field (2026-11-18)
Every Life Connect message names the sending phone in `by` ("main" or "sim"). `from` belongs to the payload (an SMS's number). Older apps that put the role in `from` are still understood. (PR 92)

## Life Connect: music remote and battery (2026-11-18)
The remote is a system media player (like KDE Connect's), so the lock screen, notification shade and volume keys control the SIM phone. The SIM phone's battery shows on the main phone with alerts at 20% and 10%, no more until it climbs back past 25%; charging clears the alert. Real readings only, no estimates. (PRs 87, 88)

## Space projects (2026-11-18)
A project belongs to one place: personal Projects, Work or Study. Projects shows a small "In Work: N projects" link instead of listing them twice. (PR 90)

## Offline layer: device copy first, then answer (2026-11-18)
A write that succeeds online updates the device copy before the app is told it's done, so the re-read after a save never shows old data. (PR 93)

## Say it and it lands in the calendar (2026-12-28)
The owner's answer to Planner 2027: one sentence, typed or spoken in Egyptian Arabic or English, becomes several items. An item with an hour is a **task with a time**, not an event: it shows at its hour in the calendar, can be ticked, and rings on Android. An hour that could be morning or evening is asked, never assumed. Everything is listed before it's saved. Plain rules on the device (`src/data/capture.ts`); nothing is sent to an AI.

## My patterns for habits (2026-12-28)
A second tab on Habits, not a new menu item. It leads with coming back after a day without a habit, which is where the owner wants Life OS to be better than the planners it's compared with. Counts from real logs only ("47 of 55 days"), no score, streak or colour verdict. Habits are grouped as "Most days" and "Some days".

## Coming back after days away (2026-12-28)

The owner put this before other features: when you've been away, one small step instead of a pile of late tasks.

- "Away" is four calendar days since Life OS was last opened on this device and since anything was logged on any device. A weekend off doesn't count. It needs at least three older tasks; fewer is an ordinary Today.
- Today shows one task, the smallest by the user's own estimate, steps and energy. The ring, the stuck card, the focus list and Close the day step back. It stays light for seven days or until "Show my whole Today".
- Nothing is moved by itself. "Clear the old dates" takes the date off the ticked tasks (repeating ones go to their next turn), with Undo. Urgent and high ones start unticked.
- No "you missed N" and no count of days away.
- Kept on the device (`lifeos:visits`), so no database change.

## Prayers as the clock for what you say (2026-12-28)
Chosen by the owner after a branding, a marketing and a design view on the flood of planners: build "after Asr" before anything else. A prayer gives a time; it is never a score. "After" and "before" mean 20 minutes unless said (Claude's choice, easy to change: `NEAR_PRAYER_MINUTES` in `src/data/capture.ts`).

## Ramadan mode (2026-12-28)
Asked for by the owner: a Ramadan tab inside Spirit with suhoor, tahajjud and the Quran, and food planning with ingredients, cost and meal times. The rest is Claude's choice and easy to change:

- The tab comes and goes by itself: two months before the first day until two weeks after Eid. While Ramadan is on, Today shows one line (the day, and suhoor or iftar next).
- Fasting, taraweeh, tahajjud and Quran are ordinary habits, made the first time each is ticked (`description` marks them), so there is no database change. A habit you already have under the same name is used instead. After the month the tab offers to rest the ones it made.
- Dates are Umm al-Qura's, correctable by a day each way and to 29 or 30 days. The correction and the page in the Quran sit in `enabled_modules` as `ramadan:<hijri year>:…`.
- Food has a second weekly plan, "Ramadan week", with suhoor, iftar and after iftar, apart from the usual one. The log still stores the four meals it always had (suhoor as breakfast, iftar as dinner, after iftar as snack) and only shows them under the Ramadan names on Ramadan dates, because the live `food_logs` rules aren't in the repo and older app versions read the same rows.
- "بعد التراويح" is 90 minutes after Isha, and the preview says so. "بعد الفطار" is after sunset in Ramadan only; the rest of the year it can mean breakfast, so it stays in the words.
- Ingredients (name, amount, cost for one serving) are lines at the top of a food's recipe text, so there is no new column. When all of them have a cost, their sum becomes the food's cost. Food → Plan → Shopping list adds up the shown week.
- An unticked day is just empty, never "missed". The Quran pace is plain arithmetic and says nothing once it passes two juz a day.

## 2026-12-28: a new Android app, in Flutter

The owner asked for a brand new app from scratch, not a web app, with nearly everything Life OS has and not a small hand-me-down version, and chose Flutter over Kotlin. This replaces "Kotlin, not Flutter" of 2026-11-12. It lives in `mobile/app`, installs beside the older apps (`app.lifeos.next`) and signs in to the same account. Parts are added in order; what it has and lacks is in `mobile/app/README.md`. Its rules (reading a sentence, prayer times, money until payday) are ports of `src/data`, tested with the website's own examples, so a rule changes in both places.
