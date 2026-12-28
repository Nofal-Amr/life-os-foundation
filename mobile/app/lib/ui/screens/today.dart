import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/app_model.dart';
import '../../core/row.dart';
import '../../core/strings.dart';
import '../../logic/dates.dart';
import '../../logic/prayer.dart';
import '../../logic/tasks.dart';
import '../theme.dart';
import '../widgets.dart';
import 'calendar.dart';
import 'habits.dart';
import 'money.dart';
import 'review.dart';
import 'spirit.dart';
import 'task_editor.dart';

/// Today: where the day is, the one next thing, then what the day holds.
class TodayScreen extends StatelessWidget {
  const TodayScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppModel>();
    final tasks = app.tasks;
    final today = app.today;
    final groups = groupTasks(tasks, today);
    final next = nextActions(
      tasks,
      today,
    ).where((n) => (n.parent.day('due_date') ?? '9999').compareTo(today) <= 0).firstOrNull;
    final earlier = groups[TaskGroup.earlier] ?? const <Item>[];
    final plan = _plan(app, groups);
    final evening = app.now.hour >= 18;
    final open = carryOver(tasks, today);

    return RefreshIndicator(
      onRefresh: app.sync.run,
      child: ListView(
        padding: EdgeInsets.zero,
        children: [
          DaySky(onTap: () => openPage(context, const SpiritScreen())),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _NextCard(next),
                if (plan.isNotEmpty) ...[
                  SectionTitle(t("Today's plan", 'خطة النهارده')),
                  PanelList(indent: 74, children: plan),
                ],
                if (earlier.isNotEmpty) _Earlier(earlier),
                if (app.habits.isNotEmpty) ...[
                  SectionTitle(
                    t('Habits', 'العادات'),
                    trailing: TextButton(
                      onPressed: () => openPage(context, const HabitsScreen()),
                      child: Text(t('All', 'كلها')),
                    ),
                  ),
                  const _HabitStrip(),
                ],
                if (app.accounts.isNotEmpty) ...[const SizedBox(height: 14), const _MoneyLine()],
                if (evening && open.isNotEmpty) ...[const SizedBox(height: 14), _CloseDay(open)],
                const SizedBox(height: 14),
                Panel(
                  onTap: () => openPage(context, const ReviewScreen()),
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      Icon(Icons.edit_note_rounded, color: context.life.muted),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          t('Write one line about today', 'اكتب سطر عن يومك'),
                          style: context.type.bodyLarge,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Everything with a place in today, in the order it comes: timed first.
  List<Widget> _plan(AppModel app, Map<TaskGroup, List<Item>> groups) {
    final entries = [
      for (final e in entriesOn(app, app.today))
        if (!(e.task && !isOpen(e.row))) e,
    ];
    final untimed = [
      ...?groups[TaskGroup.today]?.where((x) => x['due_time'] == null),
      ...?groups[TaskGroup.doneToday],
    ];
    return [
      for (final e in entries) EntryRow(e),
      for (final task in untimed) EntryRow(Entry('tasks', task, parseDay(app.today)), timed: false),
    ];
  }
}

/// The sky over the day: the sun moves along it and the prayers mark it, because
/// that is how the day is told here ("after Asr", "before Maghrib").
class DaySky extends StatelessWidget {
  const DaySky({super.key, required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppModel>();
    final now = app.now;
    final day = app.prayersOn(app.today);
    final next = app.nextPrayer;
    final sky = context.life.sky;
    final at = (now.hour * 60 + now.minute) / 1440 * (sky.length - 1);
    final base = Color.lerp(sky[at.floor()], sky[min(at.floor() + 1, sky.length - 1)], at % 1)!;
    const ink = Colors.white;
    return Material(
      color: base,
      child: Ink(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color.lerp(base, Colors.black, 0.22)!, base],
          ),
        ),
        child: InkWell(
          onTap: onTap,
          child: SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    longDay(now),
                    style: context.type.headlineSmall!.copyWith(color: ink),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    next == null
                        ? t('Set your city to see prayer times', 'حدد مدينتك عشان تشوف مواقيت الصلاة')
                        : t(
                            '${prayerLabel(next.name, next.at)} at ${clockText(next.at)}, in ${durationText(next.at.difference(now))}',
                            '${prayerLabel(next.name, next.at)} ${clockText(next.at)}، بعد ${durationText(next.at.difference(now))}',
                          ),
                    style: context.type.bodyMedium!.copyWith(color: ink.withValues(alpha: 0.92)),
                  ),
                  if (day != null) ...[
                    const SizedBox(height: 10),
                    ExcludeSemantics(
                      child: SizedBox(
                        height: 92,
                        width: double.infinity,
                        child: CustomPaint(
                          painter: _SkyPainter(
                            day: day,
                            now: now,
                            next: next?.name,
                            label: context.type.labelSmall!.copyWith(color: ink),
                            rtl: arabic,
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SkyPainter extends CustomPainter {
  _SkyPainter({
    required this.day,
    required this.now,
    required this.next,
    required this.label,
    required this.rtl,
  });

  final PrayerDay day;
  final DateTime now;
  final String? next;
  final TextStyle label;
  final bool rtl;

  @override
  void paint(Canvas canvas, Size size) {
    const inset = 18.0, foot = 26.0;
    final from = day['fajr'].subtract(const Duration(minutes: 30));
    final to = day['isha'].add(const Duration(minutes: 30));
    final span = to.difference(from).inMinutes;
    // The day runs in the reading direction.
    double x(DateTime at) {
      final part = (at.difference(from).inMinutes / span).clamp(0.0, 1.0);
      final along = inset + part * (size.width - 2 * inset);
      return rtl ? size.width - along : along;
    }

    final horizon = size.height - foot;
    final rise = day.sunrise, set = day['maghrib'];
    // The sun's height: on the horizon at sunrise and Maghrib, highest between.
    double y(DateTime at) {
      final part = at.difference(rise).inMinutes / set.difference(rise).inMinutes;
      return horizon - sin(part.clamp(-0.12, 1.12) * pi) * (horizon - 12);
    }

    final line = Paint()
      ..color = Colors.white.withValues(alpha: 0.35)
      ..strokeWidth = 1;
    canvas.drawLine(Offset(0, horizon), Offset(size.width, horizon), line);

    final path = Path();
    for (var i = 0; i <= 60; i++) {
      final at = rise.add(Duration(seconds: set.difference(rise).inSeconds * i ~/ 60));
      i == 0 ? path.moveTo(x(at), y(at)) : path.lineTo(x(at), y(at));
    }
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = Colors.white.withValues(alpha: 0.4),
    );

    // Names that would touch are pushed apart, in the direction the day runs.
    final names = <(TextPainter, double)>[];
    for (final name in prayerNames) {
      final at = day[name];
      final isNext = name == next && at.isAfter(now);
      final spot = Offset(x(at), at.isBefore(rise) || !at.isBefore(set) ? horizon : y(at));
      canvas.drawCircle(
        spot,
        isNext ? 4.5 : 3,
        Paint()..color = Colors.white.withValues(alpha: isNext ? 1 : 0.75),
      );
      final text = TextPainter(
        text: TextSpan(
          text: prayerLabel(name, at),
          style: label.copyWith(
            fontWeight: isNext ? FontWeight.w700 : FontWeight.w500,
            color: Colors.white.withValues(alpha: isNext ? 1 : 0.85),
          ),
        ),
        textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
      )..layout();
      names.add((text, spot.dx - text.width / 2));
    }
    var edge = rtl ? 0.0 : size.width;
    for (final (text, wanted) in names.reversed) {
      final left = rtl
          ? max(wanted, edge)
          : min(wanted, edge - text.width);
      text.paint(canvas, Offset(left, horizon + 6));
      edge = rtl ? left + text.width + 8 : left - 8;
    }

    final up = now.isAfter(rise) && now.isBefore(set);
    if (up) {
      final sun = Offset(x(now), y(now));
      canvas
        ..drawCircle(sun, 14, Paint()..color = const Color(0x40FFE3A3))
        ..drawCircle(sun, 8, Paint()..color = const Color(0xFFFFE3A3));
    } else if (now.isAfter(from) && now.isBefore(to)) {
      canvas.drawCircle(Offset(x(now), horizon), 6, Paint()..color = const Color(0xFFDDE6F5));
    }
  }

  @override
  bool shouldRepaint(_SkyPainter old) =>
      old.now.minute != now.minute || old.day != day || old.next != next || old.rtl != rtl;
}

/// One thing to do now, small enough to start.
class _NextCard extends StatelessWidget {
  const _NextCard(this.next);
  final NextAction? next;

  @override
  Widget build(BuildContext context) {
    final app = context.read<AppModel>();
    final action = next;
    if (action == null) {
      return Panel(
        padding: const EdgeInsets.all(20),
        child: Text(
          t(
            'Nothing is waiting for you today. Tap the microphone when something comes up.',
            'مفيش حاجة مستنياك النهارده. لما ييجي في بالك حاجة، دوس على المايك.',
          ),
          style: context.type.bodyLarge,
        ),
      );
    }
    final task = action.item;
    final time = task.clock('due_time') ?? action.parent.clock('due_time');
    return Panel(
      onTap: () => openTask(context, action.parent),
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(t('Next', 'اللي عليه الدور'), style: context.type.bodySmall),
          const SizedBox(height: 4),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 250),
            layoutBuilder: (child, previous) => Stack(
              alignment: AlignmentDirectional.centerStart,
              children: [...previous, ?child],
            ),
            child: Text(
              '${task['title']}',
              key: ValueKey(task.id),
              style: context.type.headlineSmall,
            ),
          ),
          if (action.isStep || time != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                [
                  if (time != null) clockOf(time),
                  if (action.isStep)
                    t('a step of ${action.parent['title']}', 'خطوة من: ${action.parent['title']}'),
                ].join(' · '),
                style: context.type.bodySmall,
              ),
            ),
          const SizedBox(height: 16),
          Row(
            spacing: 10,
            children: [
              Expanded(
                child: FilledButton(
                  onPressed: () {
                    final undo = app.completeTask(task);
                    say(context, t('Done: ${task['title']}', 'خلصت: ${task['title']}'), undo: undo);
                  },
                  child: Text(t('Done', 'خلصت')),
                ),
              ),
              Expanded(
                child: OutlinedButton(
                  onPressed: () {
                    final undo = app.moveTasks([action.parent], addDaysIso(app.today, 1));
                    say(context, t('Moved to tomorrow', 'اتنقلت لبكره'), undo: undo);
                  },
                  child: Text(t('Tomorrow', 'بكره')),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Tasks whose day has passed wait here, folded, instead of piling up.
class _Earlier extends StatefulWidget {
  const _Earlier(this.tasks);
  final List<Item> tasks;

  @override
  State<_Earlier> createState() => _EarlierState();
}

class _EarlierState extends State<_Earlier> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final app = context.read<AppModel>();
    final n = widget.tasks.length;
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Panel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ListTile(
              onTap: () => setState(() => _open = !_open),
              title: Text(t('From earlier: $n', 'من قبل كده: $n')),
              trailing: AnimatedRotation(
                turns: _open ? 0.5 : 0,
                duration: const Duration(milliseconds: 200),
                child: const Icon(Icons.expand_more_rounded),
              ),
            ),
            if (_open) ...[
              for (final task in widget.tasks)
                TaskRow(task, onOpen: () => openTask(context, task)),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
                child: Wrap(
                  spacing: 8,
                  children: [
                    TextButton(
                      onPressed: () {
                        final undo = app.moveTasks(widget.tasks, app.today);
                        say(context, t('Moved to today', 'اتنقلوا للنهارده'), undo: undo);
                      },
                      child: Text(t('Move to today', 'انقلهم للنهارده')),
                    ),
                    TextButton(
                      onPressed: () {
                        final undo = app.moveTasks(widget.tasks, null);
                        say(context, t('Dates cleared', 'التواريخ اتشالت'), undo: undo);
                      },
                      child: Text(t('Clear the old dates', 'شيل التواريخ القديمة')),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _HabitStrip extends StatelessWidget {
  const _HabitStrip();

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppModel>();
    return PanelList(
      children: [
        for (final habit in app.habits)
          Padding(
            padding: const EdgeInsetsDirectional.only(start: 4, end: 16),
            child: Row(
              children: [
                Tick(
                  done: app.habitLog(habit.id, app.today) != null,
                  onTap: () => app.toggleHabit(habit.id, app.today),
                  label: '${habit['name']}',
                  color: context.entity(habit.text('color')),
                ),
                const SizedBox(width: 2),
                Expanded(child: Text('${habit['name']}', style: context.type.bodyLarge)),
              ],
            ),
          ),
      ],
    );
  }
}

class _MoneyLine extends StatelessWidget {
  const _MoneyLine();

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppModel>();
    final left = app.leftToSpend;
    final payday = left.payday;
    return Panel(
      onTap: () => openPage(context, const MoneyScreen()),
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  payday == null
                      ? t('Money at hand', 'معاك دلوقتي')
                      : t('Left until ${relativeDay(payday, app.now)}', 'فاضل لحد ${relativeDay(payday, app.now)}'),
                  style: context.type.bodySmall,
                ),
                Text(
                  '${amountText(left.available)} ${app.currencyName}',
                  style: context.type.titleLarge,
                ),
              ],
            ),
          ),
          Icon(Icons.chevron_right_rounded, color: context.life.muted),
        ],
      ),
    );
  }
}

/// In the evening, what's still open can move to tomorrow in one tap.
class _CloseDay extends StatelessWidget {
  const _CloseDay(this.open);
  final List<Item> open;

  @override
  Widget build(BuildContext context) {
    final app = context.read<AppModel>();
    return Panel(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(t('Close the day', 'قفّل اليوم'), style: context.type.titleMedium),
          const SizedBox(height: 4),
          Text(
            open.length == 1
                ? t('One thing is still open. It can wait for tomorrow.', 'فاضل حاجة واحدة. ممكن تستنى لبكره.')
                : t(
                    '${open.length} things are still open. They can wait for tomorrow.',
                    'فاضل ${open.length} حاجات. ممكن يستنوا لبكره.',
                  ),
            style: context.type.bodySmall,
          ),
          const SizedBox(height: 12),
          OutlinedButton(
            onPressed: () {
              final undo = app.moveTasks(open, addDaysIso(app.today, 1));
              say(context, t('Moved to tomorrow. Good night.', 'اتنقلوا لبكره. تصبح على خير.'), undo: undo);
            },
            child: Text(t('Move to tomorrow', 'انقلهم لبكره')),
          ),
        ],
      ),
    );
  }
}
