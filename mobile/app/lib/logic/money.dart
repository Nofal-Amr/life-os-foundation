import 'dart:math';

import '../core/row.dart';
import 'dates.dart';

/// Money rules, as on the website (src/data/finance.ts). Amounts are signed:
/// money out is negative. Every figure comes from rows the person entered.
double signedAmount(double value, String kind) => kind == 'expense' ? -value.abs() : value.abs();

double accountBalance(Item account, Iterable<Item> transactions, Iterable<Item> pockets) =>
    toDouble(account['opening_balance']) +
    pockets
        .where((p) => p['account_id'] == account['id'])
        .fold(0.0, (s, p) => s + toDouble(p['opening_balance'])) +
    transactions
        .where((t) => t['account_id'] == account['id'])
        .fold(0.0, (s, t) => s + toDouble(t['amount']));

bool countsToSpend(Item a) =>
    a['active'] != false && a['type'] != 'credit' && a['counts_toward_spendable'] != false;

/// Spent on dates starting with [prefix]: a day (2026-10-23) or a month (2026-10).
double spentDuring(Iterable<Item> transactions, String prefix) => transactions
    .where((t) => t['kind'] == 'expense' && '${t['date']}'.startsWith(prefix))
    .fold(0.0, (s, t) => s + toDouble(t['amount']).abs());

DateTime _inMonth(int year, int month, int day) =>
    DateTime(year, month, min(day, DateTime(year, month + 1, 0).day));

/// The next payday on or after [from], or null when nothing is set up.
DateTime? nextPayday(Item? config, DateTime from) {
  if (config == null) return null;
  final today = dayOf(from);
  if (config['schedule'] == 'monthly') {
    final day = toInt(config['pay_day']);
    if (day == null) return null;
    final here = _inMonth(today.year, today.month, day);
    return here.isBefore(today) ? _inMonth(today.year, today.month + 1, day) : here;
  }
  final anchor = config.day('anchor_date');
  final weeks = toInt(config['interval_weeks']) ?? 0;
  if (anchor == null) return null;
  var date = parseDay(anchor);
  if (weeks <= 0) return date.isBefore(today) ? null : date;
  while (date.isBefore(today)) {
    date = addDays(date, weeks * 7);
  }
  return date;
}

(int, String) recurringInterval(Item cost) {
  final unit = cost.text('interval_unit');
  if (unit != null && unit != 'hour') return (max(1, toInt(cost['interval_count']) ?? 1), unit);
  return switch (cost['frequency']) {
    'daily' => (1, 'day'),
    'weekly' => (1, 'week'),
    'yearly' => (1, 'year'),
    _ => (1, 'month'),
  };
}

String advanceDate(String date, (int, String) interval) {
  final d = parseDay(date);
  final (count, unit) = interval;
  return isoDay(switch (unit) {
    'day' => addDays(d, count),
    'week' => addDays(d, count * 7),
    'year' => addMonths(d, count * 12),
    _ => addMonths(d, count),
  });
}

String legacyFrequency((int, String) interval) => switch (interval) {
  (1, 'day') => 'daily',
  (1, 'week') => 'weekly',
  (1, 'month') => 'monthly',
  (1, 'year') => 'yearly',
  _ => 'custom',
};

/// A cost and how much of it falls due before payday (a weekly 600 four times is 2,400).
class UpcomingCost {
  const UpcomingCost(this.cost, this.times, this.total);
  final Item cost;
  final int times;
  final double total;
}

List<UpcomingCost> upcomingCosts(Iterable<Item> costs, DateTime? before) {
  if (before == null) return const [];
  final last = isoDay(before);
  final due = <UpcomingCost>[];
  for (final cost in costs) {
    var date = cost.day('next_due_date');
    if (cost['active'] == false || date == null) continue;
    var times = 0;
    while (date!.compareTo(last) <= 0 && times < 400) {
      times++;
      date = advanceDate(date, recurringInterval(cost));
    }
    if (times > 0) due.add(UpcomingCost(cost, times, toDouble(cost['amount']).abs() * times));
  }
  return due..sort((a, b) => '${a.cost['next_due_date']}'.compareTo('${b.cost['next_due_date']}'));
}

/// What's left until payday: money at hand, minus what's already committed
/// before then, minus the amount the person chose to keep aside.
class LeftToSpend {
  LeftToSpend({
    required Iterable<Item> accounts,
    required Iterable<Item> transactions,
    required Iterable<Item> pockets,
    required Iterable<Item> costs,
    required Item? config,
    required DateTime today,
  }) : liquid = accounts
           .where(countsToSpend)
           .fold(0.0, (s, a) => s + accountBalance(a, transactions, pockets)),
       payday = nextPayday(config, today),
       buffer = toDouble(config?['safety_buffer']) {
    upcoming = upcomingCosts(costs, payday);
    committed = upcoming.fold(0.0, (s, c) => s + c.total);
  }

  final double liquid, buffer;
  final DateTime? payday;
  late final List<UpcomingCost> upcoming;
  late final double committed;
  double get available => liquid - committed - buffer;
}
