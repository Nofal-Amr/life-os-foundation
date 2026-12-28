import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../core/app_model.dart';
import '../core/row.dart';
import '../core/strings.dart';
import '../logic/dates.dart';
import 'theme.dart';

/// A quiet surface that groups rows belonging together.
class Panel extends StatelessWidget {
  const Panel({super.key, required this.child, this.padding = EdgeInsets.zero, this.onTap});
  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: context.scheme.surfaceContainerLowest,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(18),
      side: BorderSide(color: context.life.line),
    ),
    clipBehavior: Clip.antiAlias,
    child: InkWell(onTap: onTap, child: Padding(padding: padding, child: child)),
  );
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key, this.trailing});
  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsetsDirectional.fromSTEB(4, 22, 0, 8),
    child: Row(
      children: [
        Expanded(
          child: Semantics(header: true, child: Text(text, style: context.type.titleSmall)),
        ),
        ?trailing,
      ],
    ),
  );
}

/// Nothing here yet: what goes here, and the one way to start.
class Nothing extends StatelessWidget {
  const Nothing(this.title, {super.key, this.detail, this.action, this.onAction});
  final String title;
  final String? detail, action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 24),
    child: Column(
      children: [
        Text(title, style: context.type.titleMedium, textAlign: TextAlign.center),
        if (detail != null) ...[
          const SizedBox(height: 6),
          Text(detail!, style: context.type.bodySmall, textAlign: TextAlign.center),
        ],
        if (action != null) ...[
          const SizedBox(height: 16),
          FilledButton.tonal(onPressed: onAction, child: Text(action!)),
        ],
      ],
    ),
  );
}

/// The round tick used for tasks and habits, with room for a thumb around it.
class Tick extends StatelessWidget {
  const Tick({super.key, required this.done, required this.onTap, required this.label, this.color});
  final bool done;
  final VoidCallback onTap;
  final String label;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final tint = color ?? context.scheme.primary;
    return Semantics(
      label: label,
      checked: done,
      button: true,
      excludeSemantics: true,
      child: InkResponse(
        onTap: () {
          HapticFeedback.mediumImpact();
          onTap();
        },
        radius: 26,
        child: SizedBox.square(
          dimension: 48,
          child: Center(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              curve: Curves.easeOutCubic,
              width: 24,
              height: 24,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: done ? tint : Colors.transparent,
                border: Border.all(color: done ? tint : context.scheme.outline, width: 2),
              ),
              child: AnimatedScale(
                scale: done ? 1 : 0,
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeOutBack,
                child: Icon(Icons.check_rounded, size: 16, color: context.scheme.surface),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Says what happened, with a way back.
void say(BuildContext context, String text, {Undo? undo}) {
  final messenger = ScaffoldMessenger.of(context);
  messenger
    ..clearSnackBars()
    ..showSnackBar(
      SnackBar(
        content: Text(text),
        duration: Duration(seconds: undo == null ? 3 : 6),
        persist: false,
        action: undo == null
            ? null
            : SnackBarAction(label: t('Undo', 'رجّعها'), onPressed: undo),
      ),
    );
}

Future<T?> openSheet<T>(BuildContext context, Widget child) => showModalBottomSheet<T>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  useRootNavigator: true,
  builder: (_) => Builder(
    builder: (context) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: child,
    ),
  ),
);

Future<void> openPage(BuildContext context, Widget page) =>
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));

/// The body of a form sheet: scrolls when the keyboard is up.
class SheetBody extends StatelessWidget {
  const SheetBody({super.key, required this.title, required this.children, this.trailing});
  final String title;
  final List<Widget> children;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Text(title, style: context.type.titleLarge)),
              ?trailing,
            ],
          ),
          const SizedBox(height: 14),
          ...children,
        ],
      ),
    ),
  );
}

/// One of a few choices, in a row that wraps.
class Choices<T> extends StatelessWidget {
  const Choices({super.key, required this.options, required this.value, required this.onChanged});
  final Map<T, String> options;
  final T value;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 8,
    children: [
      for (final MapEntry(:key, value: label) in options.entries)
        ChoiceChip(
          label: Text(label),
          selected: key == value,
          onSelected: (_) {
            HapticFeedback.selectionClick();
            onChanged(key);
          },
        ),
    ],
  );
}

class FieldLabel extends StatelessWidget {
  const FieldLabel(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsetsDirectional.only(start: 2, top: 16, bottom: 6),
    child: Text(text, style: context.type.labelMedium!.copyWith(color: context.life.muted)),
  );
}

/// Picks a day in one tap for the usual ones, or from a calendar.
class DayChoice extends StatelessWidget {
  const DayChoice({super.key, required this.value, required this.onChanged, this.allowNone = true});
  final String? value;
  final ValueChanged<String?> onChanged;
  final bool allowNone;

  @override
  Widget build(BuildContext context) {
    final now = context.read<AppModel>().now;
    final today = isoDay(now);
    final tomorrow = addDaysIso(today, 1);
    final other = value != null && value != today && value != tomorrow;
    return Wrap(
      spacing: 8,
      children: [
        for (final (day, label) in [
          (today, t('Today', 'النهارده')),
          (tomorrow, t('Tomorrow', 'بكره')),
          if (allowNone) (null, t('No date', 'من غير تاريخ')),
        ])
          ChoiceChip(
            label: Text(label),
            selected: value == day,
            onSelected: (_) => onChanged(day),
          ),
        ChoiceChip(
          avatar: const Icon(Icons.calendar_today_rounded, size: 16),
          label: Text(other ? shortDay(parseDay(value!)) : t('Pick', 'اختار')),
          selected: other,
          onSelected: (_) async {
            final picked = await pickDay(context, value);
            if (picked != null) onChanged(picked);
          },
        ),
      ],
    );
  }
}

Future<String?> pickDay(BuildContext context, String? from) async {
  final now = context.read<AppModel>().now;
  final picked = await showDatePicker(
    context: context,
    initialDate: from == null ? now : parseDay(from),
    firstDate: DateTime(now.year - 5),
    lastDate: DateTime(now.year + 10),
  );
  return picked == null ? null : isoDay(picked);
}

Future<String?> pickTime(BuildContext context, String? from) async {
  final p = (from ?? hhmm(context.read<AppModel>().now)).split(':').map(int.parse).toList();
  final picked = await showTimePicker(
    context: context,
    initialTime: TimeOfDay(hour: p[0], minute: from == null ? 0 : p[1]),
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: !twelveHour),
      child: child!,
    ),
  );
  return picked == null ? null : '${two(picked.hour)}:${two(picked.minute)}';
}

/// An hour that can be set or cleared.
class TimeChoice extends StatelessWidget {
  const TimeChoice({super.key, required this.value, required this.onChanged, this.allowNone = true});
  final String? value;
  final ValueChanged<String?> onChanged;
  final bool allowNone;

  @override
  Widget build(BuildContext context) => InputChip(
    avatar: const Icon(Icons.schedule_rounded, size: 16),
    label: Text(value == null ? t('Add a time', 'حدد ساعة') : clockOf(value!)),
    selected: value != null,
    onPressed: () async {
      final picked = await pickTime(context, value);
      if (picked != null) onChanged(picked);
    },
    onDeleted: value == null || !allowNone ? null : () => onChanged(null),
    deleteButtonTooltipMessage: t('No time', 'من غير ساعة'),
  );
}

/// One task in any list: tick it, open it, or slide it to tomorrow.
class TaskRow extends StatelessWidget {
  const TaskRow(this.task, {super.key, required this.onOpen, this.showDay = true});
  final Item task;
  final VoidCallback onOpen;
  final bool showDay;

  @override
  Widget build(BuildContext context) {
    final app = context.read<AppModel>();
    final done = task['status'] == 'completed';
    final day = task.day('due_date'), time = task.clock('due_time');
    final project = app.store.find('projects', task.text('project_id'));
    final steps = app.store.all('tasks').where((s) => s['parent_task_id'] == task['id']).toList();
    final stepsDone = steps.where((s) => s['status'] == 'completed').length;
    final detail = [
      if (showDay && day != null) relativeDay(parseDay(day), app.now),
      if (time != null) clockOf(time),
      if (steps.isNotEmpty) t('$stepsDone of ${steps.length} steps', '$stepsDone من ${steps.length} خطوات'),
      if (project != null) '${project['name']}',
    ];

    void finish() {
      if (done) return app.reopenTask(task);
      final undo = app.completeTask(task);
      say(context, t('Done: ${task['title']}', 'خلصت: ${task['title']}'), undo: undo);
    }

    final row = InkWell(
      onTap: onOpen,
      child: Padding(
        padding: const EdgeInsetsDirectional.only(start: 4, end: 14),
        child: Row(
          children: [
            Tick(
              done: done,
              onTap: finish,
              label: '${task['title']}',
              color: project == null ? null : context.entity(project.text('color')),
            ),
            const SizedBox(width: 2),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 11),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${task['title']}',
                      style: context.type.bodyLarge!.copyWith(
                        color: done ? context.life.muted : null,
                        decoration: done ? TextDecoration.lineThrough : null,
                        decorationColor: context.life.muted,
                      ),
                    ),
                    if (detail.isNotEmpty) Text(detail.join(' · '), style: context.type.bodySmall),
                  ],
                ),
              ),
            ),
            if (const {'high', 'critical'}.contains(task['priority']) && !done)
              Icon(
                Icons.flag_rounded,
                size: 18,
                color: context.life.muted,
                semanticLabel: t('Important', 'مهمة'),
              ),
          ],
        ),
      ),
    );
    if (done) return row;
    return Dismissible(
      key: ValueKey('task-${task['id']}-$day'),
      background: _slide(context, Icons.check_rounded, t('Done', 'خلصت'), start: true),
      secondaryBackground: _slide(context, Icons.arrow_forward_rounded, t('Tomorrow', 'بكره'), start: false),
      confirmDismiss: (direction) async {
        await HapticFeedback.mediumImpact();
        if (!context.mounted) return false;
        if (direction == DismissDirection.startToEnd) {
          finish();
        } else {
          final undo = app.moveTasks([task], addDaysIso(app.today, 1));
          say(context, t('Moved to tomorrow', 'اتنقلت لبكره'), undo: undo);
        }
        // The list itself moves the row when the data changes.
        return false;
      },
      child: row,
    );
  }

  Widget _slide(BuildContext context, IconData icon, String label, {required bool start}) => Container(
    color: context.scheme.primaryContainer,
    alignment: start ? AlignmentDirectional.centerStart : AlignmentDirectional.centerEnd,
    padding: const EdgeInsets.symmetric(horizontal: 20),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 8,
      children: [
        Icon(icon, color: context.scheme.onPrimaryContainer),
        Text(label, style: context.type.labelLarge!.copyWith(color: context.scheme.onPrimaryContainer)),
      ],
    ),
  );
}

/// Rows with a hairline between them, inside one panel.
class PanelList extends StatelessWidget {
  const PanelList({super.key, required this.children, this.indent = 54});
  final List<Widget> children;
  final double indent;

  @override
  Widget build(BuildContext context) => Panel(
    child: Column(
      children: [
        for (final (i, child) in children.indexed) ...[
          if (i > 0) Divider(indent: indent),
          child,
        ],
      ],
    ),
  );
}
