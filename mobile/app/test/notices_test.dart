import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:lifeos/core/reminders.dart';
import 'package:lifeos/core/row.dart';
import 'package:lifeos/core/strings.dart';
import 'package:lifeos/logic/dates.dart';
import 'package:lifeos/logic/prayer.dart';

final now = DateTime(2026, 12, 28, 13, 20);

List<Notice> plan({
  List<Item> tasks = const [],
  List<Item> reminders = const [],
  List<Item> events = const [],
  PrayerDay? Function(String)? prayers,
  int lead = 0,
}) => planNotices(
  now: now,
  tasks: tasks,
  reminders: reminders,
  events: events,
  prayers: prayers,
  prayerLead: lead,
);

Item task(String id, String due, String? time, {String status = 'todo'}) =>
    {'id': id, 'title': id, 'due_date': due, 'due_time': time, 'status': status};

void main() {
  setUpAll(() async {
    arabic = false;
    await initializeDateFormatting();
  });

  test('a task rings at its hour, and only if it is open, timed and still to come', () {
    final notices = plan(
      tasks: [
        task('call', '2026-12-28', '18:00:00'),
        task('past', '2026-12-28', '09:00:00'),
        task('done', '2026-12-28', '19:00:00', status: 'done'),
        task('untimed', '2026-12-28', null),
        task('far', '2027-03-01', '10:00:00'),
      ],
    );
    expect(notices.map((n) => (n.title, n.at)), [('call', DateTime(2026, 12, 28, 18))]);
  });

  test('an event rings ten minutes before; one at midnight is all day and stays quiet', () {
    final notices = plan(
      events: [
        {'id': 'a', 'title': 'Client call', 'start_at': DateTime(2026, 12, 28, 15).toUtc().toIso8601String()},
        {'id': 'b', 'title': 'Holiday', 'start_at': DateTime(2026, 12, 29).toUtc().toIso8601String()},
      ],
    );
    expect(notices.map((n) => (n.title, n.at)), [('Client call', DateTime(2026, 12, 28, 14, 50))]);
  });

  test('five prayers a day in order, and the early ones only when asked for', () {
    final first = DateTime(2026, 12, 28);
    PrayerDay? day(String d) {
      final date = parseDay(d);
      DateTime at(int hour) => DateTime(date.year, date.month, date.day, hour, 10);
      return PrayerDay(
        {
          for (final (i, hour) in [5, 12, 15, 17, 18].indexed) prayerNames[i]: at(hour),
        },
        at(6),
        addDays(at(5), 1),
      );
    }

    final notices = plan(prayers: day);
    expect(notices.where((n) => isoDay(n.at) == isoDay(first)).map((n) => n.at.hour), [15, 17, 18]);
    expect(notices.where((n) => isoDay(n.at) == isoDay(addDays(first, 1))), hasLength(5));
    expect(notices.every((n) => n.prayer), isTrue);

    final early = plan(prayers: day, lead: 10);
    expect(early.first.at, DateTime(2026, 12, 28, 15));
    expect(early.length, notices.length * 2);
  });

  test('planning twice gives the same numbers, and no two notices share one', () {
    final tasks = [for (var i = 0; i < 300; i++) task('task $i', '2026-12-29', '10:00:00')];
    final a = plan(tasks: tasks), b = plan(tasks: tasks);
    expect(a.map((n) => n.id), b.map((n) => n.id));
    expect(a.map((n) => n.id).toSet(), hasLength(300));
  });

  test('a phone is never given more alarms than it accepts, and keeps the nearest', () {
    final tasks = [
      for (var i = 0; i < 600; i++) task('t$i', isoDay(addDays(now, 1 + i % 10)), '10:00:00'),
    ];
    final notices = plan(tasks: tasks);
    expect(notices, hasLength(400));
    expect(notices.last.at.isBefore(addDays(now, 8)), isTrue);
  });
}
