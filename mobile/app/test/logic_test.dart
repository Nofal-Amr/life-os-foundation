import 'package:flutter_test/flutter_test.dart';
import 'package:lifeos/logic/dates.dart';
import 'package:lifeos/logic/money.dart';
import 'package:lifeos/logic/tasks.dart';

void main() {
  group('tasks', () {
    test('steps stay with their task, and late things come first', () {
      final tasks = [
        {'id': 'a', 'title': 'later', 'status': 'todo', 'due_date': '2026-12-30'},
        {'id': 'b', 'title': 'late', 'status': 'todo', 'due_date': '2026-12-20'},
        {'id': 'c', 'title': 'step', 'status': 'todo', 'parent_task_id': 'b'},
        {'id': 'd', 'title': 'none', 'status': 'inbox'},
      ];
      final groups = groupTasks(tasks, '2026-12-28');
      expect(groups.keys, [TaskGroup.earlier, TaskGroup.upcoming, TaskGroup.noDate]);
      expect(nextActions(tasks, '2026-12-28').first.item['id'], 'c');
    });

    test('a repeat lands on its next date', () {
      expect(nextRepeatDate('2027-01-31', 'monthly'), '2027-02-28');
      // Thursday to Sunday: Friday and Saturday are the weekend.
      expect(nextRepeatDate('2026-12-31', 'weekdays'), '2027-01-03');
    });

    test('only moving a date later counts as moving it', () {
      final task = {'id': 'a', 'due_date': '2026-12-28', 'postponed_count': 1};
      expect(postponement(task, '2026-12-30')['postponed_count'], 2);
      expect(postponement(task, '2026-12-30')['original_due_date'], '2026-12-28');
      expect(postponement(task, '2026-12-27'), isEmpty);
    });
  });

  group('reminders', () {
    final first = DateTime(2027, 1, 31, 9);
    test('a monthly one on the 31st comes back to the 31st', () {
      final r = {'id': 'r', 'remind_at': first.toUtc().toIso8601String(), 'repeat': 'monthly'};
      final times = upcomingTimes(r, DateTime(2027, 1, 1), limit: 3);
      expect(times.map(isoDay), ['2027-01-31', '2027-02-28', '2027-03-31']);
    });
    test('done once stays done; done on a repeat is done for that time', () {
      final done = first.toUtc().toIso8601String();
      expect(upcomingTimes({'remind_at': done, 'done_at': done, 'repeat': 'none'}, DateTime(2027)), isEmpty);
      final next = upcomingTimes({'remind_at': done, 'done_at': done, 'repeat': 'daily'}, DateTime(2027));
      expect(isoDay(next.single), '2027-02-01');
    });
  });

  test('left to spend takes off what is due before payday and what is kept aside', () {
    final left = LeftToSpend(
      accounts: [
        {'id': 'w', 'type': 'cash', 'opening_balance': 1000},
        {'id': 'h', 'type': 'savings', 'opening_balance': 9000, 'counts_toward_spendable': false},
      ],
      transactions: [
        {'account_id': 'w', 'kind': 'expense', 'amount': -100, 'date': '2026-12-28'},
      ],
      pockets: const [],
      costs: [
        {'name': 'x', 'amount': -50, 'frequency': 'weekly', 'next_due_date': '2026-12-29'},
      ],
      config: {'schedule': 'monthly', 'pay_day': 5, 'safety_buffer': 200},
      today: DateTime(2026, 12, 28),
    );
    expect(isoDay(left.payday!), '2027-01-05');
    expect((left.liquid, left.committed, left.available), (900, 100, 600));
  });
}
