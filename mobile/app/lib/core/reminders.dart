import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

import '../logic/dates.dart';
import '../logic/prayer.dart';
import '../logic/tasks.dart';
import 'row.dart';
import 'strings.dart';

/// One notification to come.
class Notice {
  const Notice(this.key, this.at, this.title, this.body, {this.prayer = false});
  final String key, title, body;
  final DateTime at;
  final bool prayer;

  /// The same notice keeps the same number, so planning again never doubles it.
  int get id => key.codeUnits.fold(17, (h, c) => (h * 31 + c) & 0x7fffffff);
}

/// Everything that should ring from [now] on. Pure, so it can be tested: the
/// phone's alarms are always exactly this list.
List<Notice> planNotices({
  required DateTime now,
  required Iterable<Item> tasks,
  required Iterable<Item> reminders,
  required Iterable<Item> events,
  required PrayerDay? Function(String day)? prayers,
  bool prayerNotices = true,
  int prayerLead = 0,
  int eventLead = 10,
}) {
  final until = addDays(now, 14);
  final notices = <Notice>[];
  void add(Notice n) {
    if (n.at.isAfter(now) && !n.at.isAfter(until)) notices.add(n);
  }

  for (final task in tasks) {
    final day = task.day('due_date'), time = task.clock('due_time');
    if (!isOpen(task) || day == null || time == null) continue;
    add(Notice('task-${task.id}', atTime(day, time), '${task['title']}', t('Now', 'دلوقتي')));
  }
  for (final r in reminders) {
    for (final at in upcomingTimes(r, now, limit: 14, until: until)) {
      final note = (r.text('note') ?? '').trim();
      add(Notice('reminder-${r.id}-${isoDay(at)}', at, '${r['title']}', note.isEmpty ? t('Reminder', 'تذكير') : note));
    }
  }
  for (final e in events) {
    final start = toLocalTime(e['start_at']);
    // Midnight means "all day": nobody wants a phone ringing at midnight.
    if (start == null || (start.hour == 0 && start.minute == 0)) continue;
    add(
      Notice(
        'event-${e.id}',
        start.subtract(Duration(minutes: eventLead)),
        '${e['title']}',
        t('At ${clockText(start)}', 'الساعة ${clockText(start)}'),
      ),
    );
  }
  if (prayers != null && prayerNotices) {
    for (var i = 0; i < 14; i++) {
      final date = addDays(now, i);
      final day = prayers(isoDay(date));
      if (day == null) break;
      for (final name in prayerNames) {
        final at = day[name];
        final label = prayerLabel(name, date);
        add(Notice('prayer-$name-${isoDay(date)}', at, label, clockText(at), prayer: true));
        if (prayerLead > 0) {
          add(
            Notice(
              'lead-$name-${isoDay(date)}',
              at.subtract(Duration(minutes: prayerLead)),
              t('$label in $prayerLead min', '$label بعد $prayerLead دقيقة'),
              clockText(at),
              prayer: true,
            ),
          );
        }
      }
    }
  }
  notices.sort((a, b) => a.at.compareTo(b.at));
  // Some phones refuse more than 500 alarms from one app.
  return notices.take(400).toList();
}

/// Hands the plan to Android as exact alarms. They ring with the app closed and
/// with no internet, and Android puts them back after a restart.
class Reminders {
  final _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;
  Timer? _soon;

  AndroidFlutterLocalNotificationsPlugin? get _android =>
      _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();

  Future<void> start() async {
    if (defaultTargetPlatform != TargetPlatform.android) return;
    try {
      await _plugin.initialize(
        settings: const InitializationSettings(android: AndroidInitializationSettings('ic_notice')),
      );
      _ready = true;
    } catch (e) {
      debugPrint('Notifications are not available: $e');
    }
  }

  Future<bool> allowed() async => _ready && (await _android?.areNotificationsEnabled() ?? false);

  Future<bool> ask() async => _ready && (await _android?.requestNotificationsPermission() ?? false);

  /// Rings in a few seconds, so anyone can check that their phone lets it.
  Future<void> test() async => _ready
      ? _schedule(
          Notice(
            'test',
            DateTime.now().add(const Duration(seconds: 10)),
            t('Reminders work', 'التذكيرات شغالة'),
            t('This is how one looks.', 'هتوصلك بالشكل ده.'),
          ),
        )
      : null;

  void plan(List<Notice> Function() notices) {
    _soon?.cancel();
    if (_ready) _soon = Timer(const Duration(milliseconds: 800), () => _apply(notices()));
  }

  Future<void> _apply(List<Notice> notices) async {
    // Only what hasn't rung yet: notifications already showing stay.
    await _plugin.cancelAllPendingNotifications();
    for (final n in notices) {
      try {
        await _schedule(n);
      } catch (e) {
        debugPrint('Could not schedule ${n.key}: $e');
      }
    }
  }

  Future<void> _schedule(Notice n) => _plugin.zonedSchedule(
    id: n.id,
    title: n.title,
    body: n.body,
    scheduledDate: tz.TZDateTime.from(n.at, tz.UTC),
    androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
    notificationDetails: NotificationDetails(
      android: n.prayer
          ? AndroidNotificationDetails(
              'prayers',
              t('Prayer times', 'مواقيت الصلاة'),
              importance: Importance.high,
              priority: Priority.high,
              category: AndroidNotificationCategory.reminder,
            )
          : AndroidNotificationDetails(
              'reminders',
              t('Tasks and reminders', 'المهام والتذكيرات'),
              importance: Importance.max,
              priority: Priority.max,
              category: AndroidNotificationCategory.reminder,
            ),
    ),
  );
}
