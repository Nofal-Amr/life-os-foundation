import '../core/row.dart';
import 'dates.dart';

/// Task rules, as on the website (src/data/tasks.ts, focus.ts, comeback.ts).
/// Late things are "from earlier": never red, never "overdue".
const openStatuses = {'inbox', 'todo', 'in_progress', 'waiting'};

bool isOpen(Item t) => openStatuses.contains(t['status']);
bool isStep(Item t) => t['parent_task_id'] != null;

enum TaskGroup { earlier, today, upcoming, noDate, doneToday }

int _byWhen(Item a, Item b) {
  final byDay = (a.day('due_date') ?? '9999').compareTo(b.day('due_date') ?? '9999');
  if (byDay != 0) return byDay;
  final byTime = (a.clock('due_time') ?? '99').compareTo(b.clock('due_time') ?? '99');
  if (byTime != 0) return byTime;
  return ((a['position'] as num?) ?? 0).compareTo((b['position'] as num?) ?? 0);
}

/// Top-level tasks in the order to look at them; steps stay with their task.
Map<TaskGroup, List<Item>> groupTasks(Iterable<Item> tasks, String today) {
  final groups = <TaskGroup, List<Item>>{};
  for (final task in tasks.where((t) => !isStep(t)).toList()..sort(_byWhen)) {
    final due = task.day('due_date');
    final TaskGroup group;
    if (!isOpen(task)) {
      final done = toLocalTime(task['completed_at']);
      if (task['status'] != 'completed' || done == null || isoDay(done) != today) continue;
      group = TaskGroup.doneToday;
    } else if (due == null) {
      group = TaskGroup.noDate;
    } else if (due.compareTo(today) < 0) {
      group = TaskGroup.earlier;
    } else {
      group = due == today ? TaskGroup.today : TaskGroup.upcoming;
    }
    (groups[group] ??= []).add(task);
  }
  return {
    for (final g in TaskGroup.values)
      if (groups[g] != null) g: groups[g]!,
  };
}

List<Item> stepsOf(Iterable<Item> tasks, String parent) =>
    tasks.where((t) => t['parent_task_id'] == parent).toList()..sort((a, b) {
      final p = ((a['position'] as num?) ?? 0).compareTo((b['position'] as num?) ?? 0);
      return p != 0 ? p : '${a['created_at']}'.compareTo('${b['created_at']}');
    });

/// One thing to do: a task, or its first open step, so it's small enough to start.
class NextAction {
  const NextAction(this.item, this.parent);
  final Item item, parent;
  bool get isStep => item.id != parent.id;
}

const _priority = {'critical': 0, 'high': 1, 'medium': 2, 'low': 3};

/// Open tasks in the order to do them: what's dated today or before first, then
/// priority, then the shortest known estimate, then the oldest.
List<NextAction> nextActions(List<Item> tasks, String today) {
  int urgency(Item t) {
    final due = t.day('due_date');
    return due == null || due.compareTo(today) > 0 ? 2 : (due == today ? 1 : 0);
  }

  final open = [
    for (final t in tasks)
      if (!isStep(t) &&
          isOpen(t) &&
          t['status'] != 'waiting' &&
          (t.day('start_date') ?? '').compareTo(today) <= 0)
        NextAction(stepsOf(tasks, t.id).where(isOpen).firstOrNull ?? t, t),
  ];
  return open..sort((a, b) {
    for (final c in [
      urgency(a.parent) - urgency(b.parent),
      (_priority[a.parent['priority']] ?? 2) - (_priority[b.parent['priority']] ?? 2),
      (toInt(a.item['estimated_minutes']) ?? 1 << 30) - (toInt(b.item['estimated_minutes']) ?? 1 << 30),
      '${a.parent['created_at']}'.compareTo('${b.parent['created_at']}'),
    ]) {
      if (c != 0) return c;
    }
    return 0;
  });
}

/// The next date of a repeating task. Weekdays skip Friday and Saturday.
String nextRepeatDate(String from, String repeat) {
  final d = parseDay(from);
  switch (repeat) {
    case 'daily':
      return isoDay(addDays(d, 1));
    case 'weekly':
      return isoDay(addDays(d, 7));
    case 'monthly':
      return isoDay(addMonths(d, 1));
    default:
      var next = addDays(d, 1);
      while (next.weekday == DateTime.friday || next.weekday == DateTime.saturday) {
        next = addDays(next, 1);
      }
      return isoDay(next);
  }
}

/// Moving a date later is kept as plain information: how often, when, and the
/// date it was first meant for.
Item postponement(Item task, String? nextDue) {
  final due = task.day('due_date');
  if (nextDue == null || due == null || nextDue.compareTo(due) <= 0) return {};
  return {
    'postponed_count': (toInt(task['postponed_count']) ?? 0) + 1,
    'last_postponed_at': DateTime.now().toUtc().toIso8601String(),
    'original_due_date': task['original_due_date'] ?? due,
  };
}

/// Open tasks dated on or before [day], for closing the day.
List<Item> carryOver(Iterable<Item> tasks, String day) =>
    tasks
        .where((t) => isOpen(t) && !isStep(t) && (t.day('due_date')?.compareTo(day) ?? 1) <= 0)
        .toList()
      ..sort(_byWhen);

/* ------------------------------ reminders ------------------------------ */

/// The next times a reminder rings after [from]. For a repeat, "done" means done
/// for that time only. As on the website (src/data/userReminders.ts).
List<DateTime> upcomingTimes(Item reminder, DateTime from, {int limit = 1, DateTime? until}) {
  final repeat = reminder.text('repeat') ?? 'none';
  final first = toLocalTime(reminder['remind_at']);
  final done = toLocalTime(reminder['done_at']);
  if (first == null) return const [];
  bool inside(DateTime at) => until == null || !at.isAfter(until);
  if (repeat == 'none') return done == null && first.isAfter(from) && inside(first) ? [first] : const [];
  final times = <DateTime>[];
  var at = first;
  for (var i = 1; i < 4000 && times.length < limit && inside(at); i++) {
    final weekend =
        repeat == 'weekdays' && (at.weekday == DateTime.friday || at.weekday == DateTime.saturday);
    if (at.isAfter(from) && !weekend && (done == null || at.isAfter(done))) times.add(at);
    at = switch (repeat) {
      'weekly' => addDays(first, 7 * i),
      // Counted from the first one, so the 31st comes back after a short month.
      'monthly' => addMonths(first, i),
      _ => addDays(first, i),
    };
  }
  return times;
}

/// A project still in the lists: anything but finished or archived.
bool isLive(Item project) => !const {'completed', 'archived'}.contains(project['status']);
