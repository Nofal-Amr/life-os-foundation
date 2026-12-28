import 'dart:math';

import 'package:flutter/services.dart';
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
import 'reminders.dart';
import 'task_editor.dart';

/// Something with a time on a day: an event, a task with an hour, a reminder.
class Entry {
  const Entry(this.table, this.row, this.start, [this.end]);
  final String table;
  final Item row;
  final DateTime start;
  final DateTime? end;
  bool get task => table == 'tasks';
  bool get allDay => table == 'events' && start.hour == 0 && start.minute == 0 && end == null;
}

List<Entry> entriesOn(AppModel app, String day) {
  final from = parseDay(day), to = addDays(from, 1);
  final list = <Entry>[
    for (final e in app.store.all('events'))
      if (toLocalTime(e['start_at']) case final start?)
        if (start.isBefore(to) &&
            (toLocalTime(e['end_at'])?.isAfter(from) ?? !start.isBefore(from)))
          Entry('events', e, start, toLocalTime(e['end_at'])),
    for (final x in app.store.all('tasks'))
      if (x.day('due_date') == day && x['due_time'] != null && x['status'] != 'cancelled')
        Entry('tasks', x, atTime(day, x.clock('due_time')!)),
    for (final r in app.store.all('reminders'))
      for (final at in upcomingTimes(
        r,
        from.subtract(const Duration(seconds: 1)),
        until: to.subtract(const Duration(seconds: 1)),
      ))
        Entry('reminders', r, at),
  ];
  return list..sort((a, b) => a.start.compareTo(b.start));
}

void openEntry(BuildContext context, Entry e) {
  switch (e.table) {
    case 'tasks':
      openTask(context, e.row);
    case 'events':
      openSheet<void>(context, EventForm(event: e.row));
    default:
      openSheet<void>(context, ReminderForm(reminder: e.row));
  }
}

/// One line of a day's plan: the hour, then what it is.
class EntryRow extends StatelessWidget {
  const EntryRow(this.entry, {super.key, this.timed = true});
  final Entry entry;

  /// Off for a task that belongs to the day but to no hour.
  final bool timed;

  @override
  Widget build(BuildContext context) {
    final app = context.read<AppModel>();
    final e = entry;
    final past = (e.end ?? e.start).isBefore(app.now);
    return InkWell(
      onTap: () => openEntry(context, e),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 52),
        child: Row(
          children: [
            SizedBox(
              width: 74,
              child: Padding(
                padding: const EdgeInsetsDirectional.only(start: 14),
                child: Text(
                  !timed
                      ? ''
                      : e.allDay
                      ? t('All day', 'طول اليوم')
                      : clockText(e.start),
                  style: context.type.labelSmall,
                ),
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${e.row['title']}',
                      style: context.type.bodyLarge!.copyWith(
                        color: (e.task ? !isOpen(e.row) : past) ? context.life.muted : null,
                        decoration: e.task && !isOpen(e.row) ? TextDecoration.lineThrough : null,
                        decorationColor: context.life.muted,
                      ),
                    ),
                    if (e.end != null)
                      Text(t('until ${clockText(e.end!)}', 'لحد ${clockText(e.end!)}'), style: context.type.bodySmall),
                  ],
                ),
              ),
            ),
            if (e.task)
              Tick(
                done: !isOpen(e.row),
                label: '${e.row['title']}',
                onTap: () {
                  if (!isOpen(e.row)) return app.reopenTask(e.row);
                  final undo = app.completeTask(e.row);
                  say(context, t('Done: ${e.row['title']}', 'خلصت: ${e.row['title']}'), undo: undo);
                },
              )
            else
              Padding(
                padding: const EdgeInsetsDirectional.only(end: 16),
                child: Icon(
                  e.table == 'reminders' ? Icons.notifications_none_rounded : Icons.event_rounded,
                  size: 18,
                  color: context.life.muted,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// The calendar: a week to swipe through on top, the chosen day's hours below.
class CalendarScreen extends StatefulWidget {
  const CalendarScreen({super.key});

  @override
  State<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends State<CalendarScreen> {
  static const _middle = 10000;
  late final DateTime _anchor = dayOf(context.read<AppModel>().now);
  late DateTime _day = _anchor;
  late final _days = PageController(initialPage: _middle);
  bool _month = false;

  @override
  void dispose() {
    _days.dispose();
    super.dispose();
  }

  void _go(DateTime day) {
    setState(() {
      _day = dayOf(day);
      _month = false;
    });
    final page = _middle + daysBetween(_anchor, day);
    if (_days.hasClients) {
      final far = ((_days.page ?? 0) - page).abs() > 1.5;
      far
          ? _days.jumpToPage(page)
          : _days.animateToPage(page, duration: const Duration(milliseconds: 260), curve: Curves.easeOutCubic);
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppModel>();
    final today = dayOf(app.now);
    return SafeArea(
      bottom: false,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(20, 8, 8, 4),
            child: Row(
              children: [
                Expanded(child: Text(monthYear(_day), style: context.type.titleLarge)),
                if (_day != today)
                  TextButton(onPressed: () => _go(today), child: Text(t('Today', 'النهارده'))),
                IconButton(
                  onPressed: () => setState(() => _month = !_month),
                  icon: Icon(_month ? Icons.view_week_outlined : Icons.calendar_month_outlined),
                  tooltip: _month ? t('Show the week', 'اعرض الأسبوع') : t('Show the month', 'اعرض الشهر'),
                ),
              ],
            ),
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 240),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: _month
                ? MonthGrid(day: _day, onPick: _go, onMonth: (d) => setState(() => _day = d))
                : _WeekStrip(day: _day, onPick: _go),
          ),
          const Divider(),
          Expanded(
            child: PageView.builder(
              controller: _days,
              onPageChanged: (i) {
                HapticFeedback.selectionClick();
                setState(() => _day = addDays(_anchor, i - _middle));
              },
              itemBuilder: (_, i) => DayHours(addDays(_anchor, i - _middle)),
            ),
          ),
        ],
      ),
    );
  }
}

int weekStartOf(AppModel app) =>
    toInt(app.store.all('user_preferences').firstOrNull?['week_start']) ?? 6;

class _WeekStrip extends StatelessWidget {
  const _WeekStrip({required this.day, required this.onPick});
  final DateTime day;
  final ValueChanged<DateTime> onPick;

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppModel>();
    final first = addDays(day, -((day.weekday % 7 - weekStartOf(app)) % 7));
    return GestureDetector(
      onHorizontalDragEnd: (d) {
        final v = d.primaryVelocity ?? 0;
        if (v.abs() < 100) return;
        onPick(addDays(day, (v < 0) != arabic ? 7 : -7));
      },
      child: Padding(
        padding: const EdgeInsets.fromLTRB(10, 0, 10, 8),
        child: Row(
          children: [
            for (var i = 0; i < 7; i++) Expanded(child: _DayCell(addDays(first, i), day, onPick, name: true)),
          ],
        ),
      ),
    );
  }
}

class _DayCell extends StatelessWidget {
  const _DayCell(this.date, this.chosen, this.onPick, {this.name = false, this.faded = false});
  final DateTime date, chosen;
  final ValueChanged<DateTime> onPick;
  final bool name, faded;

  @override
  Widget build(BuildContext context) {
    final app = context.read<AppModel>();
    final selected = isoDay(date) == isoDay(chosen);
    final today = isoDay(date) == app.today;
    final entries = entriesOn(app, isoDay(date)).length;
    final color = selected
        ? context.scheme.onPrimary
        : today
        ? context.scheme.primary
        : context.scheme.onSurface.withValues(alpha: faded ? 0.45 : 1);
    return Semantics(
      button: true,
      selected: selected,
      label: '${longDay(date)}${entries > 0 ? t(', $entries planned', '، $entries في الخطة') : ''}',
      excludeSemantics: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => onPick(date),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (name)
              Padding(
                padding: const EdgeInsets.only(top: 6, bottom: 2),
                child: Text(weekdayShort(date), maxLines: 1, style: context.type.labelSmall),
              ),
            Container(
              width: 40,
              height: 40,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: selected ? context.scheme.primary : null,
                border: today && !selected ? Border.all(color: context.scheme.primary, width: 1.5) : null,
              ),
              child: Text('${date.day}', style: context.type.titleSmall!.copyWith(color: color)),
            ),
            SizedBox(
              height: 8,
              child: entries == 0
                  ? null
                  : Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      spacing: 3,
                      children: [
                        for (var i = 0; i < min(entries, 3); i++)
                          Container(
                            width: 4,
                            height: 4,
                            decoration: BoxDecoration(shape: BoxShape.circle, color: context.life.muted),
                          ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class MonthGrid extends StatelessWidget {
  const MonthGrid({super.key, required this.day, required this.onPick, required this.onMonth});
  final DateTime day;
  final ValueChanged<DateTime> onPick, onMonth;

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppModel>();
    final first = DateTime(day.year, day.month);
    final start = addDays(first, -((first.weekday % 7 - weekStartOf(app)) % 7));
    final weeks = ((daysBetween(start, DateTime(day.year, day.month + 1, 0)) + 1) / 7).ceil();
    return GestureDetector(
      onHorizontalDragEnd: (d) {
        final v = d.primaryVelocity ?? 0;
        if (v.abs() > 100) onMonth(DateTime(day.year, day.month + ((v < 0) != arabic ? 1 : -1)));
      },
      child: Padding(
        padding: const EdgeInsets.fromLTRB(10, 0, 10, 8),
        child: Column(
          children: [
            for (var w = 0; w < weeks; w++)
              Row(
                children: [
                  for (var i = 0; i < 7; i++)
                    Expanded(
                      child: _DayCell(
                        addDays(start, w * 7 + i),
                        day,
                        onPick,
                        name: w == 0,
                        faded: addDays(start, w * 7 + i).month != day.month,
                      ),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

/// A day hour by hour. Tap an empty hour to put something there.
class DayHours extends StatefulWidget {
  const DayHours(this.day, {super.key});
  final DateTime day;

  @override
  State<DayHours> createState() => _DayHoursState();
}

class _DayHoursState extends State<DayHours> {
  static const _hour = 64.0;
  late final ScrollController _scroll;

  @override
  void initState() {
    super.initState();
    final app = context.read<AppModel>();
    final isToday = isoDay(widget.day) == app.today;
    final first = entriesOn(app, isoDay(widget.day)).where((e) => !e.allDay).firstOrNull;
    final hour = isToday ? app.now.hour - 1 : min((first?.start.hour ?? 8) - 1, 8);
    _scroll = ScrollController(initialScrollOffset: max(0, hour) * _hour);
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppModel>();
    final day = isoDay(widget.day);
    final entries = entriesOn(app, day);
    final untimed = [
      for (final x in app.tasks)
        if (x.day('due_date') == day && x['due_time'] == null && isOpen(x) && !isStep(x)) x,
    ];
    final allDay = entries.where((e) => e.allDay).toList();
    final timed = entries.where((e) => !e.allDay).toList();
    final prayers = app.prayersOn(day);
    double y(DateTime at) =>
        (at.isBefore(widget.day) ? 0 : min(24 * 60, at.difference(widget.day).inMinutes)) / 60 * _hour;

    return Column(
      children: [
        if (untimed.isNotEmpty || allDay.isNotEmpty)
          Container(
            constraints: const BoxConstraints(maxHeight: 120),
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
            decoration: BoxDecoration(border: Border(bottom: BorderSide(color: context.life.line))),
            child: SingleChildScrollView(
              child: Wrap(
                spacing: 8,
                children: [
                  for (final e in allDay)
                    ActionChip(
                      avatar: const Icon(Icons.event_rounded, size: 16),
                      label: Text('${e.row['title']}'),
                      onPressed: () => openEntry(context, e),
                    ),
                  for (final x in untimed)
                    ActionChip(
                      avatar: const Icon(Icons.radio_button_unchecked_rounded, size: 16),
                      label: Text('${x['title']}'),
                      onPressed: () => openTask(context, x),
                    ),
                ],
              ),
            ),
          ),
        Expanded(
          child: SingleChildScrollView(
            controller: _scroll,
            padding: const EdgeInsets.only(top: 10, bottom: 28),
            child: LayoutBuilder(
              builder: (context, box) {
                const gutter = 70.0;
                final width = box.maxWidth - gutter - 12;
                return SizedBox(
                  height: 24 * _hour,
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          excludeFromSemantics: true,
                          onTapUp: (d) {
                            final half = (d.localPosition.dy / _hour * 2).floor().clamp(0, 47);
                            HapticFeedback.selectionClick();
                            openSheet<void>(
                              context,
                              EventForm(day: day, time: '${two(half ~/ 2)}:${half.isOdd ? '30' : '00'}'),
                            );
                          },
                        ),
                      ),
                      for (var h = 0; h < 24; h++) ...[
                        PositionedDirectional(
                          top: h * _hour,
                          start: gutter,
                          end: 0,
                          child: const IgnorePointer(child: Divider()),
                        ),
                        PositionedDirectional(
                          top: h * _hour - 9,
                          start: 0,
                          width: gutter - 8,
                          child: ExcludeSemantics(
                            child: Text(
                              clockText(DateTime(2000, 1, 1, h)),
                              textAlign: TextAlign.end,
                              style: context.type.labelSmall,
                            ),
                          ),
                        ),
                      ],
                      for (final box in layOut(timed))
                        PositionedDirectional(
                          top: y(box.entry.start) + 1,
                          start: gutter + width * box.column / box.columns,
                          width: width / box.columns - 3,
                          height: max(34, y(box.end) - y(box.entry.start) - 2),
                          child: _Block(box.entry),
                        ),
                      if (prayers != null)
                        for (final name in prayerNames)
                          PositionedDirectional(
                            top: y(prayers[name]) - 9,
                            end: 12,
                            child: IgnorePointer(
                              child: Container(
                                decoration: BoxDecoration(
                                  color: context.scheme.surface,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                padding: const EdgeInsets.symmetric(horizontal: 6),
                                child: Text(
                                  '${prayerLabel(name, widget.day)} ${clockText(prayers[name])}',
                                  style: context.type.labelSmall!.copyWith(color: context.entity('teal')),
                                ),
                              ),
                            ),
                          ),
                      if (day == app.today)
                        PositionedDirectional(
                          top: y(app.now) - 4,
                          start: gutter - 4,
                          end: 0,
                          child: IgnorePointer(
                            child: Row(
                              children: [
                                Container(
                                  width: 8,
                                  height: 8,
                                  decoration: BoxDecoration(
                                    color: context.scheme.primary,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                Expanded(child: Container(height: 2, color: context.scheme.primary)),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      ],
    );
  }
}

/// Where each entry goes when some overlap: side by side, never on top.
List<({Entry entry, DateTime end, int column, int columns})> layOut(List<Entry> entries) {
  // A block is at least half an hour tall, so that's what can overlap.
  DateTime endOf(Entry e) {
    final least = e.start.add(const Duration(minutes: 32));
    return e.end != null && e.end!.isAfter(least) ? e.end! : least;
  }

  final out = <({Entry entry, DateTime end, int column, int columns})>[];
  var group = <(Entry, int)>[];
  var ends = <DateTime>[];
  void close() {
    for (final (e, c) in group) {
      out.add((entry: e, end: endOf(e), column: c, columns: ends.length));
    }
    group = [];
    ends = [];
  }

  for (final e in entries) {
    if (ends.isNotEmpty && ends.every((x) => !x.isAfter(e.start))) close();
    var column = ends.indexWhere((x) => !x.isAfter(e.start));
    if (column < 0) {
      column = ends.length;
      ends.add(endOf(e));
    } else {
      ends[column] = endOf(e);
    }
    group.add((e, column));
  }
  close();
  return out;
}

class _Block extends StatelessWidget {
  const _Block(this.entry);
  final Entry entry;

  @override
  Widget build(BuildContext context) {
    final e = entry;
    final done = e.task && !isOpen(e.row);
    return Material(
      color: e.table == 'events' ? context.scheme.primaryContainer : context.scheme.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(9),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => openEntry(context, e),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 6,
            children: [
              if (e.table != 'events')
                Padding(
                  padding: const EdgeInsets.only(top: 3),
                  child: Icon(
                    e.table == 'reminders'
                        ? Icons.notifications_none_rounded
                        : done
                        ? Icons.check_circle_rounded
                        : Icons.radio_button_unchecked_rounded,
                    size: 15,
                  ),
                ),
              Expanded(
                child: Text(
                  '${e.row['title']}',
                  overflow: TextOverflow.fade,
                  style: context.type.labelMedium!.copyWith(
                    decoration: done ? TextDecoration.lineThrough : null,
                    color: e.table == 'events' ? context.scheme.onPrimaryContainer : null,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Add or change an event.
class EventForm extends StatefulWidget {
  const EventForm({super.key, this.event, this.day, this.time});
  final Item? event;
  final String? day, time;

  @override
  State<EventForm> createState() => _EventFormState();
}

class _EventFormState extends State<EventForm> {
  late final _title = TextEditingController(text: widget.event?.text('title'));
  late final _place = TextEditingController(text: widget.event?.text('description'));
  late String _day;
  String? _from, _to;

  @override
  void initState() {
    super.initState();
    final start = toLocalTime(widget.event?['start_at']);
    final end = toLocalTime(widget.event?['end_at']);
    _day = start != null ? isoDay(start) : widget.day ?? context.read<AppModel>().today;
    final allDay = start != null && end == null && start.hour == 0 && start.minute == 0;
    _from = start == null ? widget.time : (allDay ? null : hhmm(start));
    _to = end == null ? (start == null && _from != null ? _later(_from!) : null) : hhmm(end);
  }

  static String _later(String time) => hhmm(atTime('2000-01-01', time).add(const Duration(hours: 1)));

  @override
  void dispose() {
    _title.dispose();
    _place.dispose();
    super.dispose();
  }

  void _save() {
    final app = context.read<AppModel>();
    final start = _from == null ? parseDay(_day) : atTime(_day, _from!);
    var end = _from == null || _to == null ? null : atTime(_day, _to!);
    // An end before the start is past midnight.
    if (end != null && !end.isAfter(start)) end = addDays(end, 1);
    final values = {
      'title': _title.text.trim(),
      'description': _place.text.trim().isEmpty ? null : _place.text.trim(),
      'start_at': start.toUtc().toIso8601String(),
      'end_at': end?.toUtc().toIso8601String(),
    };
    final event = widget.event;
    event == null ? app.store.insert('events', values) : app.store.update('events', event.id, values);
    HapticFeedback.mediumImpact();
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final event = widget.event;
    return SheetBody(
      title: event == null ? t('New event', 'موعد جديد') : t('Event', 'موعد'),
      trailing: event == null
          ? null
          : IconButton(
              tooltip: t('Delete', 'امسح'),
              icon: const Icon(Icons.delete_outline_rounded),
              onPressed: () {
                final undo = context.read<AppModel>().remove('events', event);
                say(context, t('Deleted', 'اتمسح'), undo: undo);
                Navigator.pop(context);
              },
            ),
      children: [
        TextField(
          controller: _title,
          autofocus: event == null,
          textCapitalization: TextCapitalization.sentences,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(hintText: t('What is it?', 'إيه هو؟')),
        ),
        FieldLabel(t('Day', 'اليوم')),
        DayChoice(value: _day, allowNone: false, onChanged: (v) => setState(() => _day = v!)),
        FieldLabel(t('From, to', 'من، لحد')),
        Wrap(
          spacing: 8,
          children: [
            TimeChoice(
              value: _from,
              onChanged: (v) => setState(() {
                _from = v;
                _to = v == null ? null : _later(v);
              }),
            ),
            if (_from != null) TimeChoice(value: _to, onChanged: (v) => setState(() => _to = v)),
          ],
        ),
        FieldLabel(t('Place or notes', 'المكان أو ملاحظات')),
        TextField(controller: _place, minLines: 1, maxLines: 4),
        const SizedBox(height: 18),
        FilledButton(
          onPressed: _title.text.trim().isEmpty ? null : _save,
          child: Text(t('Save', 'احفظ')),
        ),
      ],
    );
  }
}
