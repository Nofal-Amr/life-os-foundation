# Life OS for Android

The new Android app, written from scratch in Flutter. It isn't the website in a
frame: every screen is drawn by the app, the data lives on the phone, and it
works with no internet. It signs in to the same account as the website and keeps
both in step.

Its id is `app.lifeos.next`, so it installs beside the older apps
(`mobile/android`, `mobile/native`) and changes nothing in them.

## What it does today

Today, Tasks, Projects, Habits, Calendar, Reminders, Spirit (prayers, azkar,
tasbih), Money, Notes, My day, adding by voice or typing in Egyptian Arabic and
English, reminders and prayer times that ring with the app closed.

Still only on the website: Body, Food, Gym, Work, Study, Goals, People, Ramadan,
Qibla, reading receipts and SMS, Life Connect, home screen widgets.

## Where things are

- `lib/logic/`: rules with no screen and no storage (dates, prayer times, reading a
  sentence, tasks, money). These follow the website's `src/data/*.ts` rule for
  rule; `test/capture_test.dart` holds the website's own examples. Change both together.
- `lib/core/`: the store on the phone (`store.dart`), sync (`sync.dart`), sign-in
  (`session.dart`), alarms (`reminders.dart`), and `app_model.dart`, which the screens use.
- `lib/ui/`: the look and the screens. Texts are written in place as `t(english, arabic)`.
- `assets/azkar.json` comes from `src/data/azkar.ts` through `mobile/native/tools/azkar-export.cjs`.

A change is saved on the phone first, then sent. Only the columns that changed are
sent, so an edit made on the website at the same time isn't overwritten.

## Working on it

```bash
flutter pub get
flutter analyze
TZ=Africa/Cairo flutter test                 # logic, sync, and every screen in both languages
SHOTS=/tmp/shots flutter test tool/pictures_test.dart   # pictures of every screen
flutter build apk --release
python3 tool/phone_check.py life-os-app.apk pictures/   # uses the APK on a running emulator
```

GitHub does all of this on every change (`.github/workflows/flutter-app.yml`). On
`main` the APK goes to the
[`flutter-latest`](https://github.com/Nofal-Amr/life-os-foundation/releases/tag/flutter-latest) page.
