import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/app_model.dart';
import '../../core/row.dart';
import '../../core/strings.dart';
import '../../logic/tasks.dart';
import '../widgets.dart';

Future<void> openTask(BuildContext context, Item task) {
  // A step opens the task it belongs to.
  final app = context.read<AppModel>();
  final parent = app.store.find('tasks', task.text('parent_task_id'));
  return openSheet<void>(context, TaskEditor((parent ?? task).id));
}

const repeats = ['daily', 'weekdays', 'weekly', 'monthly'];

String repeatLabel(String? r) => switch (r) {
  'daily' => t('Every day', 'كل يوم'),
  'weekdays' => t('Weekdays', 'أيام الشغل'),
  'weekly' => t('Every week', 'كل أسبوع'),
  'monthly' => t('Every month', 'كل شهر'),
  _ => t('Once', 'مرة واحدة'),
};

/// A task and everything about it. Each change is kept as it's made.
class TaskEditor extends StatefulWidget {
  const TaskEditor(this.id, {super.key});
  final String id;

  @override
  State<TaskEditor> createState() => _TaskEditorState();
}

class _TaskEditorState extends State<TaskEditor> {
  late final Item _first = context.read<AppModel>().store.find('tasks', widget.id)!;
  late final _title = TextEditingController(text: '${_first['title']}');
  late final _notes = TextEditingController(text: _first.text('description'));
  final _step = TextEditingController();
  final _stepFocus = FocusNode();
  late bool _more = _first['repeat'] != null || _first['project_id'] != null || (_notes.text.isNotEmpty);

  @override
  void dispose() {
    _title.dispose();
    _notes.dispose();
    _step.dispose();
    _stepFocus.dispose();
    super.dispose();
  }

  void _set(Item patch) => context.read<AppModel>().store.update('tasks', widget.id, patch);

  void _addStep() {
    final title = _step.text.trim();
    if (title.isEmpty) return;
    final app = context.read<AppModel>();
    final count = stepsOf(app.tasks, widget.id).length;
    app.addTask(title, extra: {'parent_task_id': widget.id, 'position': count});
    _step.clear();
    _stepFocus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppModel>();
    final task = app.store.find('tasks', widget.id);
    if (task == null) return const SizedBox.shrink();
    final steps = stepsOf(app.tasks, widget.id);
    final day = task.day('due_date');
    final projects = app.store.all('projects').where(isLive).toList();

    return SheetBody(
      title: t('Task', 'مهمة'),
      trailing: IconButton(
        tooltip: t('Delete', 'امسح'),
        icon: const Icon(Icons.delete_outline_rounded),
        onPressed: () {
          final undo = app.remove('tasks', task);
          say(context, t('Deleted', 'اتمسحت'), undo: undo);
          Navigator.pop(context);
        },
      ),
      children: [
        TextField(
          controller: _title,
          textCapitalization: TextCapitalization.sentences,
          maxLines: null,
          textInputAction: TextInputAction.done,
          onChanged: (v) {
            if (v.trim().isNotEmpty) _set({'title': v.trim()});
          },
        ),
        FieldLabel(t('When', 'إمتى')),
        DayChoice(value: day, onChanged: (v) => app.moveTasks([task], v)),
        if (day != null)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TimeChoice(
              value: task.clock('due_time'),
              onChanged: (v) => _set({'due_time': v == null ? null : '$v:00'}),
            ),
          ),
        FieldLabel(t('Steps', 'خطوات')),
        for (final step in steps)
          Row(
            children: [
              Tick(
                done: !isOpen(step),
                label: '${step['title']}',
                onTap: () => isOpen(step) ? app.completeTask(step) : app.reopenTask(step),
              ),
              Expanded(child: Text('${step['title']}')),
              IconButton(
                icon: const Icon(Icons.close_rounded, size: 18),
                tooltip: t('Remove step', 'شيل الخطوة'),
                onPressed: () => app.remove('tasks', step),
              ),
            ],
          ),
        TextField(
          controller: _step,
          focusNode: _stepFocus,
          textInputAction: TextInputAction.next,
          onSubmitted: (_) => _addStep(),
          decoration: InputDecoration(
            hintText: t('A tiny first step', 'أول خطوة صغيرة'),
            suffixIcon: IconButton(
              icon: const Icon(Icons.add_rounded),
              tooltip: t('Add step', 'ضيف خطوة'),
              onPressed: _addStep,
            ),
          ),
        ),
        if (!_more)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton(
              onPressed: () => setState(() => _more = true),
              child: Text(t('More options', 'خيارات أكتر')),
            ),
          )
        else ...[
          FieldLabel(t('Importance', 'الأهمية')),
          Choices<String>(
            options: {
              'low': t('Low', 'قليلة'),
              'medium': t('Normal', 'عادية'),
              'high': t('High', 'عالية'),
              'critical': t('Urgent', 'مستعجلة'),
            },
            value: '${task['priority']}',
            onChanged: (v) => _set({'priority': v}),
          ),
          FieldLabel(t('Repeats', 'بتتكرر')),
          Choices<String?>(
            options: {null: repeatLabel(null), for (final r in repeats) r: repeatLabel(r)},
            value: task.text('repeat'),
            onChanged: (v) => _set({'repeat': v}),
          ),
          if (projects.isNotEmpty) ...[
            FieldLabel(t('Project', 'المشروع')),
            Choices<String?>(
              options: {null: t('None', 'من غير'), for (final p in projects) p.id: '${p['name']}'},
              value: task.text('project_id'),
              onChanged: (v) => _set({'project_id': v}),
            ),
          ],
          FieldLabel(t('Notes', 'ملاحظات')),
          TextField(
            controller: _notes,
            minLines: 2,
            maxLines: 8,
            onChanged: (v) => _set({'description': v.trim().isEmpty ? null : v}),
          ),
        ],
      ],
    );
  }
}
