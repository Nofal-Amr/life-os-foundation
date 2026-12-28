---
tags: [handoff]
updated: 2026-12-28
---

# Handoff for the next session

## Latest: 2026-12-28 (READ FIRST)
- **PR 97**: `main` was broken from 5 to 28 Dec because another project's `app.js`, `sw.js` and `package.json` were uploaded over the root. Removed; deploys work again.
- **Say it and it lands in the calendar**: the + box splits one sentence into several items, reads hours and days in Egyptian Arabic, asks morning or evening when unclear, and listens in Arabic (switch under the box). See Decisions.
- **Tasks added two or three times**: a save whose answer was lost on a weak connection was sent again as a new row, and pressing Create again on Import a plan started from the top. New rows now carry their id from the first send (`withClientIds` in `src/lib/offline.ts`), and importing is safe to repeat (`src/data/planImport.ts`). Also new: undo a whole plan, Delete copies and Select tasks on the Tasks page, "Delete its tasks too" on projects and goals. The owner's existing copies are theirs to delete.
- **My patterns** (Habits → My patterns): how often each habit was logged in the last 8 weeks, its quietest weekday, how often you came back the day after a day without it, and up to three ideas. `src/data/habitPatterns.ts`; needs two weeks of logs.
- **Coming back after days away** (Today): one small thing instead of the pile, "Clear the old dates" with Undo. `src/data/comeback.ts`, see Decisions. The daily phone notification still lists what is due as before.
- **"After Asr" is an hour** (+ box): "بعد العصر أذاكر", "قبل المغرب بساعة", "after asr" become a timed task from that day's own prayer times (the location and method in Settings), 20 minutes after or before unless a distance is said. The prayer shows in the preview only; the saved row holds a plain `due_time`, so moving the task to another day keeps the old hour. Following the prayer would need a column (ask the owner). With no location set, the words stay and no hour is made up. Not read yet: "every day after Fajr". Not yet tried on a real phone; that is the next step, with a new APK.
- **Ramadan mode** (Spirit → Ramadan, `src/data/ramadan.ts`): suhoor and iftar times with a countdown, last third of the night, four things to tick, the month to fill in, your page in the Quran, and a line on Today during the month. First day expected 8 Feb 2027. The suhoor reminder needs a new APK and hasn't been tried on a phone. Umm al-Qura's longer Isha gap in Ramadan (120 min instead of 90) is not applied. Food has a Ramadan week (Food → Plan), and the + box reads "بعد التراويح" and, in Ramadan, "بعد الفطار". Foods have ingredients with their cost, and the plan has a shopping list (`src/data/ingredients.ts`). Next: hours for meals and gym. The plans hold no hour; the existing `reminders` (daily or weekly) can ring for them with no database change, a real hour in the plan would need a column (ask the owner), and importing the owner's own two plans once they send them.
- **APK from GitHub** (asked for by the owner): `.github/workflows/android-apk.yml` builds the standard app on `main` and publishes it to the `android-latest` prerelease. Until the owner adds the secret `ANDROID_DEBUG_KEYSTORE`, each build has a new key and the old app must be uninstalled first.
- **New Android app in Flutter** (`mobile/app`, see its README and Decisions): Today, Tasks, Projects, Habits, Calendar, Reminders, Spirit, Money, Notes, My day, and adding by voice, all working offline and syncing with the same account. GitHub tests it, tries the APK on an emulator and publishes it to `flutter-latest`. Not tried on a real phone yet: speaking, Google sign-in, reminders overnight. Next, in order: the Ramadan tab, Body and Food, Gym, Work and Study, Goals and People, widgets, then Life Connect and SMS (the owner uses the Full build). A change to `src/data/capture.ts` needs the same change in `lib/logic/capture.dart`.
- Not done: "from 5 to 7" keeps its words but sets no time; "every Sunday" sets the next Sunday only; long rambling speech is split by rules, not understood. The Android web-view apps need a new APK to get this. The microphone has not been tried on a real phone in Arabic.

## 2026-11-18, part 2
Read [[2026-11-18 - Life Connect fixes, three builds, space projects]]. Merged and live (CI green, live site 200):
- **PR 86** Life Connect: no crash when a setting (the OTP switch) is changed; the socket closes off the main thread.
- **PR 87** Music remote is a real player (MediaSession): play/pause/next/previous, phone volume keys and slider change the SIM phone's volume. "Show what's playing" needs notification access on the SIM phone (new checklist item).
- **PR 88** SIM phone battery on the main phone ("POCO battery 64%"), alerts at 20% and 10%, re-arms at 25%, cleared when charging.
- **PR 89** Three web-view builds: **Full** (`life-os-full.apk`, everything), **Standard** (`life-os-debug.apk`, no SMS/notification reading), **Global** (`life-os-global.apk`, no Life Connect at all, for the Play Store). `npm run build:android:global`.
- **PR 90** Work and Study get a Projects tab; a project moved there leaves personal Projects ("In Work: N projects" link).
- **PR 91** `PROJECT_FULL.md`: whole project in one file, secrets redacted. Regenerate with scratchpad `pf_build.py` (copy kept in `C:\Users\ASUS 030T\life-os-backup\2026-11-18\`).
- **PR 92** Forwarded SMS keep their real sender. The phone role now travels in its own `by` field (it used to overwrite `from`). Texts forwarded 17–18 Nov stay in one "sim" thread; their number is lost.
- **PR 93** Offline layer: a save now updates the phone's copy before answering, so lists no longer flick back to old data (the prayer "Log" flicker).

Not yet checked on the real phones: PRs 87, 88, 89, 92, 93. Full APK from `8fc07c6` was sent. Battery cost of the Full app on the POCO is estimated at 2–6%/day (unmeasured); if Settings → Battery shows more than 5%, lengthen the 25 s heartbeat.

Waiting on the owner (unchanged): PR 74 DB OK; native app catch-up (then port Life Connect and the Full/Standard/Global split there; the native app has no Life Connect today); optional: make the Global build Play-ready (release key, AAB).

## 2026-11-18, part 1
Merged and live on lifeos0.vercel.app (all CI green, live pages return 200):
- **PR 78** Work and Study as spaces (Tasks, Notes, Ideas, Calendar tabs; calendar show/hide in Settings).
- **PR 80** Close the day (evening ritual): from 6 pm, move unfinished tasks to tomorrow, with Undo.
- **PR 81** Arabic across the app: ~1,300 strings, Arabic dates (`src/lib/dates.ts`). English left in Arabic mode went 818 → 428, mostly demo data. Full-site sweep: 38 pages × 375/1280 px × en/ar × light/dark, 0 errors, 0 overflow.
- **PR 82** Work attendance: admins can remove any mid-day tap (`drop:<time>` correction); correction form opens fresh per day with the time filled in. Owner's 17 Nov has a wrong out 9:12 / in 9:44: the owner removes it in Sheets (the day opens on that option). Full Work test 55/55.
- **PR 83** Move a whole project (tasks + subtasks) into Work or Study and back.
- **PR 84** Study → Timetable → "Make my schedule": prompt for any AI chat + screenshot, paste the answer, preview, add; or read the screenshot on the phone.

Test scripts (headless, demo, Playwright msedge, `NODE_PATH` = main checkout node_modules) live in `.claude/worktrees/work-fix/.shots/`: `sweep.mjs` (whole site), `work-full.mjs`, `move.mjs`, `sched.mjs`, `close.mjs`, `spaces.mjs`; `merge-ar.mjs` adds Arabic strings from JSON.

Waiting on the owner:
- **PR 74** (excuses, incentives, allowances): DB OK needed for `20261117140000_work_excuses.sql` and `20261117150000_work_pay_items.sql`.
- **Native app catch-up**: schedule it or start now? (paused since 2026-11-12; missing everything the web gained since late October, plus fingerprint clock-in and workplace location.)
- Owner to-dos: fill `src/lib/legal.ts`, leaked-password protection + PKCE, Google Calendar client ID, production domain, base salary in Work → People. claude-mem needs `/login` (failing since 2026-10-20).

Still open from the plan: website error tracking (needs an outside service OK), prayer-anchored day timeline, purchase goals tied to payday, remaining short Arabic labels (achievements, some tabs, weekday arrays), photos next to to-dos (owner decision), InBody input, APKs from main were built and sent on 2026-11-18 (standard 0.3.1, Full 0.3.1, native 0.2, watch 1.0).

## Next, after 2026-11-17 part 2 (read [[2026-11-17 - Work fixes, Gym plan, verse signs, holidays]])

- **Merged today:** #63, #64, #65, #66, #67. The food and gym plans migration is applied.
- **Do next, in order:**
  1. **Food plan side:**
     - recipe and cost on foods;
     - a weekly menu (`meal_plan_items`);
     - "Ate it" on Today, with planned vs logged and no score;
     - `.md` import (foods with kcal, protein/carbs/fat, cost and recipe, plus the week's menu).

     Mirror Gym's tabs: Today · Plan · Foods.
  2. **InBody input** in Body → `health_samples` (`source: "inbody"`), with a trend. Check
     `external_id` uniqueness first.
  3. ~~Vacation allowance~~ **done (#69)**; VONKAI's day penalty is set to 5% (divisor 20), with
     the owner's OK.
  4. ~~New APK~~ **sent** (`life-os-debug.apk` from `f155531`). Waiting for the owner's phone test:
     Settings, Work fixes, Gym, azkar.
  5. **Egypt holidays:** if the owner still misses 23 July / 30 June, check the cached
     `holidays:EG:2026` and the Calendar settings.
- **The owner's own to-dos:** Google Calendar env vars (see the session note).
- **Then continue** "Next, after 2026-11-17" below (simplify plan, segments, Work items).

## Next, after 2026-11-17 (read [[2026-11-17 - Simplify, handbook, Settings]])

- **Done today:**
  - #60: full tashkeel on the Quran passages in the azkar.
  - #61: Settings is a list of ten parts, each inside `SectionBoundary`.
  - The Gym tables are applied.
- **Build a new standard APK** (`life-os-debug.apk`, never the Full one for phones) and have the
  owner try Settings. Does it still close the app? If so, get the crash report from Settings → Your
  data.
- **Simplify plan, owner approved** (`docs/superpowers/specs/2026-11-17-simplify-before-adding.md`).
  Settings is done. Next, in order:
  1. capture confirms where things went;
  2. Do opens on its list (the chart moves to Insights);
  3. areas at sign-up;
  4. the shorter More: **Plan** = Week + Calendar and **Review** = Daily review + Insights (approved);
  5. Today in four blocks, with the "4 of 12" ring moved to Review (approved);
  6. long pages fold;
  7. the evening ritual.

  The owner adds: it must not feel crowded even with **every** area on.

- **Segments (owner idea):** each area (Work, Spirit, Study…) shows its own tasks, notes, goals and
  events. This needs a nullable `area` column on tasks, projects, notes and events. Write the
  migration, show the exact SQL, wait for the OK. Then a `#work` capture tag and area tabs.
- **Gym, owner wants:** plan a workout (routines), then log what happened. Read Galaxy Watch workouts
  through Health Connect (`READ_EXERCISE` is already declared). Maybe show the plan on the watch app.
- **Work:**
  - let an employee ask for a correction of a wrong clock-in or out (admins can already correct in
    Sheets);
  - make the WhatsApp test option easier to find (Work → Rules → Test options, admin only);
  - S25 clock-in: get the exact message, and report fingerprint errors honestly in `WorkClock.java`.
- **Native app:** still paused until the web design is approved. It lacks everything from November.

## 2026-11-17

- **Owner: simplify before adding features.** Plan for approval:
  `docs/superpowers/specs/2026-11-17-simplify-before-adding.md` (Settings to a short list, capture
  says where things went, Do opens on its list, areas at sign-up, shorter More, Today in four
  blocks). All 31 pages load clean at 375/1280 (2026-11-17). Wait for the owner's answers to Q1–Q4.
- **Running without AI:** `docs/owner/README.md`; the rules are in `.claude/skills/life-os/` (PR #58).
- Play Protect blocks the Full APK when installed from a file; send the standard `life-os-debug.apk`.
- A **cloud session** merged #49–#55 on 2026-11-16 (WhatsApp import and test options, goal step
  plans, Today workload line, late-rule tolerance and ladder, ADO 5% day penalty, Gym). Details:
  [[Cloud session 2026-11-16]]. **Gym migration `20261116120000_gym.sql` is not applied**; waits for
  the owner's OK.
- **Why the apps lag the website:** the web-view app ships a copy of the website inside the APK
  (`assets/www`, served from `app.lifeos.local`), so it only changes when the APK is rebuilt and
  reinstalled. Data is shared (same Supabase); screens are not. The native app is its own code.
  Idea: build the APK in CI on every merge to `main` and attach it to a GitHub release, or let the
  app fetch a newer web bundle when online and keep the bundled one for offline.
- **Clock-in fails on the S25 Ultra, works on the Xiaomi:** cause not found yet. Need the exact
  message the card shows on the S25. Suspects: location granted as "Approximate" only, the
  `fused` provider on Samsung returning nothing within 20 s, poor indoor accuracy → "Location
  isn't clear", or an older APK on the S25. `WorkClock.java` reports every biometric error as
  "cancelled", which hides the real reason.

## 2026-11-15/16

- **Duha is live** for real accounts: migration `prayer_duha` applied at the owner's request and
  checked; PR #46 set `DUHA_IN_DATABASE = true`.
- **Phone layout compacted** (PR #47): Spirit is one even prayer list with the wake-up alarm inside
  each row; shared cards tightened; nothing hidden under the bottom bar. Debug APK rebuilt in
  `apps-latest/` (git-ignored locally).
- **Today calmer** (PR #48): People shows three at most, one row each (Called + ⋯ menu); the folded
  "Coming up" is now "Also this week" and leaves out tasks (they're under Today's focus).
- **Logo parked** by the owner: see `Brand/Logo - status.md` and `Brand/logo/concepts/round*.png`.
- Friend's prayer app analysis: [[Competitor - Azka Qibla Finder]].
- Vercel preview links need a Vercel login; check changes on the live site in demo mode after merge.
- Next: evening ritual (move unfinished to tomorrow + day summary); opt-in areas at sign-up;
  Relationships map closer default zoom on phones; People row titles truncate ("Check in with Uncl…")
  — consider showing just the name.

## Security and housekeeping, 2026-11-14

Done (each its own PR, CI green):

- #37: the three pending migrations that shared version `20261113120000` now have their own
  numbers (`google_calendar_sync` → `…120100`, `notes_realtime` → `…120200`). `src/migrations.test.ts`
  fails if two files share a version again.
- #38: `docs/phase1/PROGRESS.md` and `EXECUTION_PROMPT.md` are marked superseded. Don't act on them.
- #39: native app accepts only sign-in results it asked for (audit M5; `core/auth/CallbackGate.kt`).
- #40: Android release builds (`npm run build:android:release`): not debuggable, signed with the
  owner's key from `LIFEOS_KEYSTORE` (audit M4). Guide: `docs/android-release-signing.md`.
- #41: migration `20261114100000_project_images_private.sql` (audit M1). **Not applied.**

**Waiting on the owner:**

- **All five pending migrations are applied to production, each with the owner's OK:**
  `relationships` and `habit_goals` on 2026-11-13; `notes_realtime`, `project_images_private` and
  `google_calendar_sync` on 2026-11-15. Checked afterwards: row-level security is on, the
  `project-images` bucket is private, and the security advisor showed nothing new.
  Google Calendar still needs the owner's Google OAuth keys in Vercel.
- **Before applying any of them:** production's migration history doesn't match the files (the
  Phase 0 audit found 12 recorded against 25 files; there are now 30), and some live tables, a
  bucket and functions have no migration at all. The fix is a baseline generated from the live
  schema (read-only), checked by rebuilding it on a staging project, then the history marked to
  match. It needs a staging project and permission to read the production schema (the Supabase
  connector read-only, or a read-only database role).
- **Create the Android release key** (steps 1 and 2 of the signing guide). Until then, debug builds
  only, for the owner's own phone.
- **Audit M2 and M3 are not started.** Both change how every sign-in finishes (website PKCE; a
  one-time code or Android App Link instead of tokens in `lifeos://`). They need a test on a real
  phone, and App Links need the final domain.
- `.env` is still tracked; it is replaced with `.env.example` once the owner confirms Vercel has the
  build variables for Production and Preview.
- On the PC: `Test-Path "$env:USERPROFILE\.impeccable"` and `Test-Path ".impeccable"` in the repo
  folder, to see whether the removed design-tool hooks ever wrote files.

## Web simplification (redesign draft steps), 2026-11-13

Plan: `docs/superpowers/specs/2026-11-12-today-tasks-navigation-redesign.md`. Each step is its own branch and PR, cut from `origin/main`, checked green (tsc, vitest, eslint, build, headless demo at 375/1280).

- Done, merged: one row pattern on seven list screens (`ListRow`, PR #17).
- **Open, green, waiting to be merged** (the merge was refused by this session's permission check, so the owner or a session allowed to merge must do it):
  - #28 `ux/short-forms`: New task = Title, Due, Project; habit and project = Name; the rest under "More options" (`MoreOptions`, "3 set" hint, opens when editing).
  - #29 `ux/nav-groups`: More sheet and side menu grouped Plan / Library / Shared (`src/data/navGroups.ts`); Week and Time moved from Today's tabs into Plan; Import a plan listed. No address changed, so no redirects.
  - #31 `ux/week-ahead`: Week = the next seven days (tasks, events, bills expected) with "+ Plan" per day; the look back moved to Insights as "Week by week" (`WeekReview`).
  - #34 `ux/goal-links`: goals show linked habits with days logged in the last seven; tick habits in the goal's edit dialog. **Needs the owner to approve `supabase/migrations/20261114090000_habit_goals.sql`** (nullable `habits.goal_id`); hidden until then, safe to merge before.
- The four touch different files; #31 also touches `ListRow.tsx` (padding only).
- Next: opt-in areas at sign-up; evening ritual (move unfinished to tomorrow + day summary); then text sizes, Capabilities into goals, Categories opened from Transactions, Messages shown only once Life Connect is set up.
- Worktrees: `../lo-forms`, `../lo-nav`, `../lo-week`, `../lo-goals` (each with its own `bun install`). Python isn't installed; use node or sed for scripted edits.

## Relationships — demo-only, 2026-11-13

- `/relationships`: people map (Me in the centre, rings; select someone and their side glows), list view, person sheet (log, goal, birthday, check-in rhythm), reminder rules with exceptions, People card in Today (max 3 check-ins).
- Opt-in area: Settings → Areas → Relationships. On in the demo.
- `supabase/migrations/20261113120000_relationships.sql` is **applied** in production (2026-11-13), so Relationships works for real accounts. Switch it on under Settings → Areas.
- Follow-up: on a phone the full family map draws small; pinch to read outer names. Consider a closer default zoom.
- Docs: `docs/research/2026-11-13-relationships-benchmark.md`, `docs/superpowers/specs/2026-11-13-relationships-design.md`.

## 2026-11-13: `at-a-glance` is merged into `main`

- The owner approved it. `at-a-glance` (native Kotlin app at website parity for Today, Do, Money,
  Body, Spirit and Calendar, plus the Life Connect music remote) is now on `main` through a pull
  request. The branch itself is kept, not deleted.
- **Work continues on `main`:** branch every change from `origin/main`, one pull request per
  concern. Don't add new work to `at-a-glance`.
- **The native app (`mobile/native`) is still paused** until the owner approves the web design
  (see the `life-os` skill). Ship the website first. The notes below on the native app are kept
  for when it resumes.
- The music remote (`MediaRemote.java`, `MediaAlert.java`, `MusicRemote.tsx`) sits beside the
  security gate in `MainActivity` (`AuthCallbackGate`); it still needs a try on two real phones.

## Native Android app (Kotlin + Compose) — started 2026-10-23

Owner said yes to the rewrite: the web-view app "fails miserably". Pain, in order:

1. **Offline loading** (black screen, "trying to load") — worst.
2. Fingerprint clock-in.
3. Adding a location for a site / workplace.

Where it is: `mobile/native` (Gradle), `npm run build:native` → `mobile/android/build/life-os-native.apk`.

- Own app id `app.lifeos.kt`, installs beside the old app (`app.lifeos`) until it covers enough.
- Offline-first: Room database on the phone; screens only read it. `data/Sync.kt` pushes local
  changes (dirty rows) then pulls the server copy, on launch, resume, back-online and after each edit.
- Session kept on the phone (`data/Session.kt`); offline never signs out. A refused refresh does.
- Sign-in: email/password, or Google via the website (`/auth?handoff=native` →
  `lifeosnative://auth-callback#…`). Needs the website change in `src/routes/auth.tsx` deployed.
- Owner wants it **like the old app, not just tasks**: same five sections at the bottom
  (Today, Do, Money, Body, Spirit) + More for the tools.
- Every other table is synced generically (`data/Rows.kt`, `SYNCED_TABLES`, stored as JSON in
  `synced_rows`; upserts use each table's unique key). Add a table there to have it offline.
- Done: Today (next action, prayer, money left, due), Do (tasks), Money (left to spend, accounts,
  recent, add expense/income), Body (sleep, mood, water, trained, medication list, recent days),
  Spirit (five prayers with times from prayer_settings, status chips), More → Calendar (14-day
  agenda), Habits, Notes, Reminders (no ringing yet), Projects & goals. Work, Study, Messages,
  Insights, Together, Daily review still open the website.
- Tested on the emulator (Pixel_8_Pro_API_35): opens offline with tasks in ~1.3 s (release),
  tasks added offline survive a force-stop, 401 → refresh → sign-in. Not yet tested with a real account.

**Status 2026-10-24:** Today, Do, Money (pushed, 6a576e3), Body, Spirit (pushed, d0e622c) and Calendar (not pushed yet) are at website parity and remade (copy, critique, refine; see memory life-os-native-taste). 49 unit tests. Test in demo mode on the emulator against lifeos0.vercel.app demo; numbers must match.
**Next:** Week (web src/routes/_authenticated/week.tsx: a review of the week, day by day), then Work (fingerprint clock-in + sites from location), notifications (prayer + reminders + medication), widgets, then the remaining More tools. Then, Calendar/Week, Work (fingerprint + sites), notifications, widgets.
**Life Connect music remote (8a1e2ec, old web-view app):** main phone controls play/pause/skip/volume on the SIM phone (MediaRemote.java, MediaAlert.java, MusicRemote.tsx). Compiled, not yet tried on two real phones. Port it with the rest of Life Connect into the native app (phase 10).
**Owner wants work to continue automatically after a session reset: a new session should read this and keep going without asking.**

Phase 1 done (commit bba1767): architecture, refined flows, locked notes, prayer windows. Plan: docs/superpowers/specs/2026-10-23-native-android-design.md (widgets table at the end).

Next, in order:

1. Work: fingerprint clock in/out (`androidx.biometric` or the platform BiometricPrompt as in
   `mobile/android/src/app/lifeos/WorkClock.java`), add a site/workplace from current location
   (`work_places`: org_id, name, kind office|site, latitude, longitude, radius_m 20–500), `work_events` saved offline.
2. Reminders/prayer notifications, then Study, Daily review, Insights, Together, Messages.
3. Deeper pages inside sections (task edit/steps, budgets, recurring, food, resources, Spirit settings).
4. Port the Java extras (widgets, SMS spending).

## Ideas / open

- Today (web) still dense ("Coming up" twice) — simplify.
- Google Calendar sync (2026-11-13): built and merged behind "Not set up yet". It switches on when the owner adds GOOGLE_CLIENT_ID / GOOGLE_CLIENT_SECRET / GOOGLE_TOKEN_KEY in Vercel and approves `supabase/migrations/20261113120100_google_calendar_sync.sql`. Design: docs/superpowers/specs/2026-11-13-google-calendar-sync-design.md.
- Keep sessions short: one request at a time.
