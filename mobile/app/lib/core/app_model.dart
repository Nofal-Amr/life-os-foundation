import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../logic/capture.dart';
import '../logic/dates.dart';
import '../logic/money.dart';
import '../logic/prayer.dart';
import '../logic/tasks.dart';
import 'demo.dart';
import 'reminders.dart';
import 'row.dart';
import 'session.dart';
import 'store.dart';
import 'strings.dart';
import 'sync.dart';

typedef Undo = void Function();

/// What the screens read and do. Everything here acts on the phone at once.
class AppModel extends ChangeNotifier {
  AppModel({
    required this.store,
    required this.auth,
    required this.sync,
    required this.prefs,
    Reminders? reminders,
    DateTime Function()? clock,
  }) : reminders = reminders ?? Reminders(),
       _clock = clock ?? DateTime.now {
    store
      ..addListener(_changed)
      ..onLocalChange = sync.changed;
    sync.addListener(notifyListeners);
    auth.addListener(_authChanged);
    _wasSignedIn = auth.signedIn;
    _applySettings();
  }

  final Store store;
  final Auth auth;
  final Sync sync;
  final SharedPreferences prefs;
  final Reminders reminders;
  final DateTime Function() _clock;
  late bool _wasSignedIn;

  DateTime get now => _clock();
  String get today => isoDay(now);

  /* ------------------------------ settings ------------------------------ */

  /// "ar", "en", or null for the phone's own language.
  String? get language => prefs.getString('language');
  String get themeChoice => prefs.getString('theme') ?? 'system';
  bool get prayerNotices => prefs.getBool('prayerNotices') ?? true;
  int get prayerLead => prefs.getInt('prayerLead') ?? 0;

  /// Listening starts in Arabic unless the person switched it.
  bool get speakArabic => prefs.getBool('speakArabic') ?? true;

  Future<void> set(String key, Object? value) async {
    switch (value) {
      case null:
        await prefs.remove(key);
      case bool v:
        await prefs.setBool(key, v);
      case int v:
        await prefs.setInt(key, v);
      default:
        await prefs.setString(key, '$value');
    }
    _changed();
  }

  void _applySettings() {
    arabic = (language ?? PlatformDispatcher.instance.locale.languageCode) == 'ar';
    twelveHour = store.all('user_preferences').firstOrNull?['time_format'] != '24h';
  }

  void _changed() {
    _applySettings();
    _planReminders();
    notifyListeners();
  }

  void _planReminders() => reminders.plan(
    () => auth.signedIn
        ? planNotices(
            now: now,
            tasks: store.all('tasks'),
            reminders: store.all('reminders'),
            events: store.all('events'),
            prayers: hasLocation ? prayersOn : null,
            prayerNotices: prayerNotices,
            prayerLead: prayerLead,
          )
        : const [],
  );

  Future<void> _authChanged() async {
    final signedIn = auth.signedIn;
    if (signedIn != _wasSignedIn) {
      _wasSignedIn = signedIn;
      if (!signedIn && !auth.expired) await store.clear();
      if (signedIn && !auth.demo) unawaited(_startAccount());
    }
    _changed();
  }

  /// Someone else's rows never mix with this account's.
  Future<void> _startAccount() async {
    final user = auth.session!.userId;
    if (prefs.getString('account') != user) {
      await store.clear();
      await prefs.setString('account', user);
    }
    await sync.run();
  }

  Future<void> startDemo() async {
    await store.seed(demoData(now));
    await prefs.remove('account');
    await auth.startDemo();
  }

  /// Back in front: the day may have changed, and so may the other devices.
  void resumed() {
    _changed();
    unawaited(sync.resumed());
  }

  /* ------------------------------- prayers ------------------------------- */

  Item? get prayerSettings => store.all('prayer_settings').firstOrNull;
  bool get hasLocation =>
      prayerSettings?['latitude'] != null && prayerSettings?['longitude'] != null;

  final _prayerDays = <String, PrayerDay>{};
  String _prayerKey = '';

  PrayerDay? prayersOn(String day) {
    final s = prayerSettings;
    if (s == null || !hasLocation) return null;
    final key = '${s['latitude']},${s['longitude']},${s['calc_method']},${s['asr_school']}';
    if (key != _prayerKey) {
      _prayerDays.clear();
      _prayerKey = key;
    }
    return _prayerDays[day] ??= prayerTimesFor(
      toDouble(s['latitude']),
      toDouble(s['longitude']),
      s.text('calc_method'),
      s.text('asr_school'),
      day,
    );
  }

  /// The next prayer from [now], and when it is.
  ({String name, DateTime at})? get nextPrayer {
    for (var i = 0; i < 2; i++) {
      final day = prayersOn(isoDay(addDays(now, i)));
      if (day == null) return null;
      for (final name in prayerNames) {
        if (day[name].isAfter(now)) return (name: name, at: day[name]);
      }
    }
    return null;
  }

  void savePrayerSettings(Item patch) =>
      store.upsert('prayer_settings', (_) => true, const {}, patch);

  String? prayerStatus(String day, String name) {
    final log = _prayerLog(day, name);
    if (log == null) return null;
    final status = log.text('status');
    if (status != null) return status;
    if (log['completed'] == false) return 'missed';
    return log['on_time'] == false ? 'late' : 'on_time';
  }

  Item? _prayerLog(String day, String name) => store.firstWhere(
    'prayer_logs',
    (r) => r['prayer_name'] == name && r.day('prayer_date') == day,
  );

  void logPrayer(String day, String name, String? status) {
    final log = _prayerLog(day, name);
    if (status == null) {
      if (log != null) store.delete('prayer_logs', log.id);
      return;
    }
    store.upsert(
      'prayer_logs',
      (r) => r['prayer_name'] == name && r.day('prayer_date') == day,
      {'prayer_date': day, 'prayer_name': name},
      {
        'status': status,
        // Kept in step for the website's older screens.
        'completed': status != 'missed',
        'on_time': status == 'missed' ? null : status != 'late',
      },
    );
  }

  /* -------------------------------- tasks -------------------------------- */

  List<Item> get tasks => store.all('tasks').toList();

  Item addTask(String title, {String? due, String? time, Item extra = const {}}) =>
      store.insert('tasks', {
        'title': title,
        // With no date it waits in Unsorted, as on the website.
        'status': due == null && extra['parent_task_id'] == null ? 'inbox' : 'todo',
        'priority': 'medium',
        'due_date': due,
        'due_time': time,
        ...extra,
      });

  /// Finishes a task. A repeating one puts its next time in place.
  Undo completeTask(Item task) {
    final before = Map.of(task);
    Item? next;
    final repeat = task.text('repeat');
    if (repeat != null && !isStep(task)) {
      next = addTask(
        '${task['title']}',
        due: nextRepeatDate(task.day('due_date') ?? today, repeat),
        time: task.text('due_time'),
        extra: {
          for (final c in const [
            'description', 'priority', 'project_id', 'goal_id', 'capability_id', 'repeat',
            'estimated_minutes', 'estimate_unit', //
          ])
            if (task[c] != null) c: task[c],
        },
      );
    }
    store.update('tasks', task.id, {
      'status': 'completed',
      'completed_at': now.toUtc().toIso8601String(),
      if (next != null) 'repeat': null,
    });
    return () {
      if (next != null) store.delete('tasks', next.id);
      store.update('tasks', task.id, {
        'status': before['status'],
        'completed_at': null,
        if (next != null) 'repeat': before['repeat'],
      });
    };
  }

  void reopenTask(Item task) =>
      store.update('tasks', task.id, {'status': 'todo', 'completed_at': null});

  Undo moveTasks(List<Item> tasks, String? day) {
    final before = [for (final task in tasks) Map.of(task)];
    for (final task in before) {
      store.update('tasks', task.id, {
        'due_date': day,
        // An hour means nothing without a day.
        if (day == null) 'due_time': null,
        if (task['status'] == 'inbox' && day != null) 'status': 'todo',
        ...postponement(task, day),
      });
    }
    return () {
      for (final task in before) {
        store.update('tasks', task.id, {
          for (final c in const [
            'due_date', 'due_time', 'status', 'postponed_count', 'last_postponed_at',
            'original_due_date', //
          ])
            c: task[c],
        });
      }
    };
  }

  /// Deletes a row and, for a task, its steps (as the server does).
  Undo remove(String table, Item row) {
    final gone = [
      Map.of(row),
      if (table == 'tasks')
        for (final s in stepsOf(tasks, row.id)) Map.of(s),
    ];
    for (final r in gone.reversed) {
      store.delete(table, r.id);
    }
    return () {
      for (final r in gone) {
        store.restore(table, r);
      }
    };
  }

  /* -------------------------------- habits -------------------------------- */

  List<Item> get habits =>
      store.all('habits').where((h) => h['active'] != false).toList()
        ..sort((a, b) => '${a['created_at']}'.compareTo('${b['created_at']}'));

  Item? habitLog(String habit, String day) => store.firstWhere(
    'habit_logs',
    (l) => l['habit_id'] == habit && l.day('log_date') == day,
  );

  void toggleHabit(String habit, String day) {
    final log = habitLog(habit, day);
    log == null
        ? store.insert('habit_logs', {'habit_id': habit, 'log_date': day})
        : store.delete('habit_logs', log.id);
  }

  /* --------------------------------- money --------------------------------- */

  String get currency =>
      store.all('user_preferences').firstOrNull?.text('currency') ??
      store.all('accounts').firstOrNull?.text('currency') ??
      'EGP';

  String get currencyName => currency == 'EGP' ? t('EGP', 'جنيه') : currency;

  List<Item> get accounts =>
      store.all('accounts').where((a) => a['active'] != false).toList()
        ..sort((a, b) => '${a['created_at']}'.compareTo('${b['created_at']}'));

  LeftToSpend get leftToSpend => LeftToSpend(
    accounts: accounts,
    transactions: store.all('transactions'),
    pockets: store.all('account_pockets'),
    costs: store.all('recurring_costs'),
    config: store.all('payday_config').firstOrNull,
    today: now,
  );

  /// The account used last, so logging a coffee never asks.
  Item? get usualAccount {
    final list = accounts;
    final last = store.find('accounts', prefs.getString('lastAccount'));
    if (last != null && last['active'] != false) return last;
    return list.where((a) => a['type'] == 'cash').firstOrNull ?? list.firstOrNull;
  }

  Item addMoney({
    required double amount,
    required String kind,
    required String note,
    required Item account,
    String? category,
    String? day,
  }) {
    unawaited(prefs.setString('lastAccount', account.id));
    return store.insert('transactions', {
      'account_id': account.id,
      'amount': signedAmount(amount, kind),
      'kind': kind,
      'category_id': category ?? guessCategory(note, kind),
      'description': note.trim().isEmpty ? null : note.trim(),
      'date': day ?? today,
    });
  }

  /// The category the person last gave the same words; never a made-up one.
  String? guessCategory(String note, String kind) {
    final words = note.trim().toLowerCase();
    if (words.isEmpty) return null;
    Item? best;
    for (final r in store.all('transactions')) {
      if (r['kind'] != kind || r['category_id'] == null) continue;
      if ('${r['description']}'.trim().toLowerCase() != words) continue;
      if (best == null || '${r['date']}'.compareTo('${best['date']}') > 0) best = r;
    }
    return best?.text('category_id');
  }

  /// Paying a bill writes one real transaction and moves the bill to its next date.
  Undo payBill(Item cost, Item account) {
    final before = Map.of(cost);
    final paid = store.insert('transactions', {
      'account_id': account.id,
      'category_id': cost['category_id'],
      'amount': -toDouble(cost['amount']).abs(),
      'kind': 'expense',
      'description': cost['name'],
      'date': cost.day('next_due_date'),
    });
    final interval = recurringInterval(cost);
    final next = advanceDate(cost.day('next_due_date')!, interval);
    store.update('recurring_costs', cost.id, {
      'next_due_date': next,
      'next_due_at': '${next}T00:00:00',
      'frequency': legacyFrequency(interval),
    });
    return () {
      store
        ..delete('transactions', paid.id)
        ..update('recurring_costs', cost.id, {
          for (final c in const ['next_due_date', 'next_due_at', 'frequency']) c: before[c],
        });
    };
  }

  /* -------------------------------- capture -------------------------------- */

  PrayerClock? get prayerClock => hasLocation ? (day) => prayersOn(day)?.times : null;

  /// Saves what was typed or said. Returns how to take all of it back.
  Undo saveCaptures(List<Capture> items) {
    final added = <(String, String)>[];
    for (final item in items) {
      switch (item) {
        case TaskCapture():
          final time = item.time == null ? null : '${item.time}:00';
          added.add(('tasks', addTask(item.title, due: item.due, time: time).id));
        case MoneyCapture():
          final account =
              usualAccount ??
              store.insert('accounts', {
                'name': t('Wallet', 'المحفظة'),
                'type': 'cash',
                'opening_balance': 0,
                'active': true,
                'currency': currency,
              });
          final row = addMoney(
            amount: item.amount,
            kind: item.income ? 'income' : 'expense',
            note: item.note,
            account: account,
          );
          added.add(('transactions', row.id));
      }
    }
    return () {
      for (final (table, id) in added) {
        store.delete(table, id);
      }
    };
  }

  /* --------------------------------- review --------------------------------- */

  Item? reviewOn(String day) =>
      store.firstWhere('daily_reviews', (r) => r.day('review_date') == day);

  /// One line at a time: good, hard and grateful lines build that day's review;
  /// an idea becomes a note.
  void addReflection(String kind, String text) {
    final line = text.trim();
    if (line.isEmpty) return;
    if (kind == 'idea') {
      store.insert('notes', {'title': '', 'body': line, 'tags': <String>['idea']});
      return;
    }
    final before = (reviewOn(today)?.text(kind) ?? '').trimRight();
    store.upsert('daily_reviews', (r) => r.day('review_date') == today, {
      'review_date': today,
    }, {kind: before.isEmpty ? line : '$before\n$line'});
  }

  @override
  void dispose() {
    store.removeListener(_changed);
    sync.removeListener(notifyListeners);
    auth.removeListener(_authChanged);
    super.dispose();
  }
}
