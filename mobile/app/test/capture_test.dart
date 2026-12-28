// The website's own examples (src/data/capture.test.ts), so both read a sentence the same way.
import 'package:flutter_test/flutter_test.dart';
import 'package:lifeos/logic/capture.dart';

/// Months from 0, as the website's tests write them.
DateTime jsDate(int y, int m, int d, int h, [int min = 0]) => DateTime(y, m + 1, d, h, min);

// A Thursday.
final today = jsDate(2026, 9, 8, 10);

Map<String, DateTime>? prayers(String date) => {
  'fajr': DateTime.parse('$date 04:30:00'),
  'dhuhr': DateTime.parse('$date 12:45:00'),
  'asr': DateTime.parse('$date 16:00:00'),
  'maghrib': DateTime.parse('$date 18:30:00'),
  'isha': DateTime.parse('$date 19:45:00'),
};

String num(double v) => v == v.roundToDouble() ? v.toInt().toString() : '$v';

String show(Capture item) => switch (item) {
  TaskCapture() => [
    item.title,
    item.due ?? '-',
    item.time ?? '-',
    if (item.ask) '?',
  ].join(' | '),
  MoneyCapture() => '${item.income ? 'income' : 'spending'} ${num(item.amount)} ${item.note}',
};

final examples = <(String, DateTime, PrayerClock?, List<String>)>[
  ("مذاكرة الساعة 5", today, null, ["مذاكرة | 2026-10-08 | 17:00"]),
  ("بكرة عندي دكتور الساعة 5 العصر", today, null, ["عندي دكتور | 2026-10-09 | 17:00"]),
  ("جيم ٧ الصبح بكرة", today, null, ["جيم | 2026-10-09 | 07:00"]),
  ("study at 5", today, null, ["study | 2026-10-08 | 17:00"]),
  ("مشي 5 دقايق", today, null, ["مشي 5 دقايق | - | -"]),
  ("5 دقايق مشي", today, null, ["5 دقايق مشي | - | -"]),
  ("جيم من 5 ل 7", today, null, ["جيم من 5 ل 7 | - | -"]),
  ("lunch 120", today, null, ["spending 120 lunch"]),
  ("اجتماع بكرة الساعة خمسة ونص العصر", today, null, ["اجتماع | 2026-10-09 | 17:30"]),
  ("اجتماع بكرة الساعة تمانية إلا ربع بالليل", today, null, [ "اجتماع | 2026-10-09 | 19:45"]),
  ("dentist tomorrow at 5:30pm", today, null, ["dentist | 2026-10-09 | 17:30"]),
  ("standup tomorrow 14:00", today, null, ["standup | 2026-10-09 | 14:00"]),
  ("فيلم الساعة 12 بالليل", today, null, ["فيلم | 2026-10-09 | 00:00"]),
  ("صلاة العصر الساعة 3", today, null, ["صلاة العصر | 2026-10-08 | 15:00"]),
  ("جيم بكرة الساعة 7", today, null, ["جيم | 2026-10-09 | 07:00 | ?"]),
  ("جيم الساعة 7", today, null, ["جيم | 2026-10-08 | 19:00"]),
  ("جيم الساعة 7", jsDate(2026, 9, 8, 23), null, [ "جيم | 2026-10-09 | 07:00 | ?"]),
  ("كلم ماما يوم الحد", today, null, ["كلم ماما | 2026-10-11 | -"]),
  ("كلم ماما الجمعة الجاية", today, null, ["كلم ماما | 2026-10-09 | -"]),
  ("بعد بكرة اجتماع", today, null, ["اجتماع | 2026-10-10 | -"]),
  ("غدا مع احمد الساعة 2", today, null, ["غدا مع احمد | 2026-10-08 | 14:00"]),
  ("غدًا اجتماع", today, null, ["اجتماع | 2026-10-09 | -"]),
  ("كلم الاتنين", today, null, ["كلم الاتنين | - | -"]),
  ("صلاة الجمعة", today, null, ["صلاة الجمعة | 2026-10-09 | -"]),
  ("gym every sunday", today, null, ["gym every sunday | 2026-10-11 | -"]),
  ("مذاكرة الساعة 5، جيم الساعة 7، كلم ماما", today, null, ["مذاكرة | 2026-10-08 | 17:00","جيم | 2026-10-08 | 19:00","كلم ماما | - | -"]),
  ("مذاكرة الساعة خمسة وجيم الساعة سبعة وكلم ماما", today, null, ["مذاكرة | 2026-10-08 | 17:00","جيم | 2026-10-08 | 19:00","كلم ماما | - | -"]),
  ("مذاكرة الساعة 5 جيم الساعة 7 كلم ماما", today, null, ["مذاكرة | 2026-10-08 | 17:00","جيم | 2026-10-08 | 19:00","كلم ماما | - | -"]),
  ("study at 5 and gym at 7, call mom", today, null, [ "study | 2026-10-08 | 17:00", "gym | 2026-10-08 | 19:00", "call mom | - | -"]),
  ("120 غدا، كلم ماما بكرة", today, null, [ "spending 120 غدا", "كلم ماما | 2026-10-09 | -"]),
  ("12,5 coffee", today, null, ["spending 12.5 coffee"]),
  ("بكرة مذاكرة الساعة 5 العصر، جيم الساعة 7 بالليل", today, null, [ "مذاكرة | 2026-10-09 | 17:00", "جيم | 2026-10-09 | 19:00"]),
  ("جيم الساعة 5، ورشة الساعة 7، وليد بكرة", today, null, [ "جيم | 2026-10-08 | 17:00", "ورشة | 2026-10-08 | 19:00", "وليد | 2026-10-09 | -"]),
  ("أذاكر بعد العصر", today, prayers, ["أذاكر | 2026-10-08 | 16:20"]),
  ("بعد العصر أذاكر", today, prayers, ["أذاكر | 2026-10-08 | 16:20"]),
  ("أسلم التقرير قبل المغرب", today, prayers, ["أسلم التقرير | 2026-10-08 | 18:10"]),
  ("أكلم ماما بعد صلاة العشاء", today, prayers, ["أكلم ماما | 2026-10-08 | 20:05"]),
  ("study after asr", today, prayers, ["study | 2026-10-08 | 16:20"]),
  ("جيم بعد المغرب بساعة", today, prayers, ["جيم | 2026-10-08 | 19:30"]),
  ("جيم بعد المغرب بساعة ونص", today, prayers, ["جيم | 2026-10-08 | 20:00"]),
  ("جيم قبل المغرب بنص ساعة", today, prayers, ["جيم | 2026-10-08 | 18:00"]),
  ("جيم بعد العصر ب ١٠ دقايق", today, prayers, ["جيم | 2026-10-08 | 16:10"]),
  ("جيم بعد العصر بعشر دقايق", today, prayers, ["جيم | 2026-10-08 | 16:10"]),
  ("جيم بعد العصر على طول", today, prayers, ["جيم | 2026-10-08 | 16:00"]),
  ("gym 30 minutes after maghrib", today, prayers, ["gym | 2026-10-08 | 19:00"]),
  ("مشي 10 دقايق بعد العصر", today, prayers, ["مشي 10 دقايق | 2026-10-08 | 16:20"]),
  ("بكرة بعد الفجر أقرا", today, prayers, ["أقرا | 2026-10-09 | 04:50"]),
  ("كلم ماما يوم السبت بعد العصر", today, prayers, ["كلم ماما | 2026-10-10 | 16:20"]),
  ("أذاكر بعد العصر", jsDate(2026, 9, 8, 22), prayers, [ "أذاكر | 2026-10-09 | 16:20"]),
  ("غدا العيلة بعد صلاة الجمعة", today, prayers, ["غدا العيلة | 2026-10-09 | 13:05"]),
  ("بعد العصر أذاكر وبعد المغرب أكلم ماما", today, prayers, ["أذاكر | 2026-10-08 | 16:20","أكلم ماما | 2026-10-08 | 18:50"]),
  ("أذاكر بعد العصر وأكلم ماما بعد المغرب", today, prayers, ["أذاكر | 2026-10-08 | 16:20","أكلم ماما | 2026-10-08 | 18:50"]),
  ("أذاكر بعد العصر وبعد المغرب أكلم ماما", today, prayers, ["أذاكر | 2026-10-08 | 16:20","أكلم ماما | 2026-10-08 | 18:50"]),
  ("بكرة بعد العصر أذاكر، بعد المغرب جيم، 120 غدا", today, prayers, [ "أذاكر | 2026-10-09 | 16:20", "جيم | 2026-10-09 | 18:50", "spending 120 غدا"]),
  ("اجتماع بكرة الساعة 5 بعد الضهر", today, prayers, ["اجتماع | 2026-10-09 | 17:00"]),
  ("اجتماع بكرة 5 بعد الضهر", today, prayers, ["اجتماع | 2026-10-09 | 17:00"]),
  ("بكرة بعد العصر الساعة 5 اجتماع", today, prayers, ["اجتماع | 2026-10-09 | 17:00"]),
  ("أذاكر بعد العصر", today, null, ["أذاكر بعد العصر | - | -"]),
  ("أذاكر بعد العصر وأكلم ماما بكرة", today, (_) => null, [ "أذاكر بعد العصر | - | -", "أكلم ماما | 2026-10-09 | -"]),
  ("بعد بكرة اجتماع", today, prayers, ["اجتماع | 2026-10-10 | -"]),
  ("أكلمه بعد الجمعة", today, prayers, ["أكلمه بعد الجمعة | 2026-10-09 | -"]),
  ("بعد الشغل أنام", today, prayers, ["بعد الشغل أنام | - | -"]),
  ("صلاة العصر في المسجد", today, prayers, ["صلاة العصر في المسجد | - | -"]),
  // Isha is 19:45 here; taraweeh is taken as an hour and a half after it.
  ("أزور جدتي بعد التراويح", today, prayers, ["أزور جدتي | 2026-10-08 | 21:15"]),
  ("بعد صلاة التراويح بنص ساعة جيم", today, prayers, ["جيم | 2026-10-08 | 21:45"]),
  ("gym after taraweeh", today, prayers, ["gym | 2026-10-08 | 21:15"]),
  ("أتوضى قبل التراويح", today, prayers, ["أتوضى | 2026-10-08 | 19:25"]),
  ("درس الساعة 10 بعد التراويح", today, prayers, ["درس | 2026-10-08 | 22:00"]),
  ("شاي بعد الفطار", jsDate(2027, 1, 10, 9), prayers, ["شاي | 2027-02-10 | 18:50"]),
  ("شاي بعد الإفطار بساعة", jsDate(2027, 1, 10, 9), prayers, ["شاي | 2027-02-10 | 19:30"]),
  ("walk before iftar", jsDate(2027, 1, 10, 9), prayers, ["walk | 2027-02-10 | 18:10"]),
  ("الدوا بعد الفطار", today, prayers, ["الدوا بعد الفطار | - | -"]),
];

void main() {
  for (final (text, now, clock, expected) in examples) {
    test(text, () => expect(parseCaptures(text, now, clock).map(show).toList(), expected));
  }

  test('one line can be read whole', () {
    String one(String text) => show(parseCapture(text, today)!);
    expect(one('buy milk, eggs'), 'buy milk, eggs | - | -');
    expect(one('taxi 85.5'), 'spending 85.5 taxi');
    expect(one('45'), 'spending 45 ');
    expect(one('١٢٠ فطار'), 'spending 120 فطار');
    expect(one('bonus +500'), 'income 500 bonus');
    expect(one('pay rent sunday'), 'pay rent | 2026-10-11 | -');
    expect(parseCapture('   ', today), isNull);
  });

  test('a long spoken ramble gives the things to do, and sets thinking aloud aside', () {
    final items = parseCaptures(
      'أوكي، أنا مش عارفة أبدأ منين، عندي onboarding للفريق الجديد بكرة الساعة 11 الصبح، محتاجة أكتب الـ guidelines وعندي meetings كتير، الامتحانات داخلة محتاجة أعمل جدول المذاكرة',
      today,
    ).cast<TaskCapture>();
    expect(items.map((i) => i.aside), [true, false, false, false, false]);
    expect(show(items[1]), 'عندي onboarding للفريق الجديد | 2026-10-09 | 11:00');
  });

  test('a prayer with no known times is said, not made up', () {
    final item = parseCapture('أذاكر بعد العصر', today)! as TaskCapture;
    expect(item.noPrayerTimes, isTrue);
    expect(item.time, isNull);
    final known = parseCapture('أذاكر بعد العصر', today, prayers)! as TaskCapture;
    expect((known.nearPrayer, known.nearMinutes), ('asr', 20));
    expect(eveningOf('07:30'), '19:30');
  });
}
