import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/app_model.dart';
import '../../core/row.dart';
import '../../core/strings.dart';
import '../../logic/tasks.dart';
import '../theme.dart';
import '../widgets.dart';
import 'task_editor.dart';

class ProjectList extends StatelessWidget {
  const ProjectList({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppModel>();
    final projects = app.store.all('projects').where(isLive).toList()
      ..sort((a, b) => '${a['name']}'.compareTo('${b['name']}'));
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
      children: [
        if (projects.isEmpty)
          Nothing(
            t('No projects yet', 'لسه مفيش مشاريع'),
            detail: t('A project keeps the tasks of one big thing together.', 'المشروع بيلم مهام الحاجة الكبيرة في مكان واحد.'),
          )
        else
          PanelList(
            indent: 46,
            children: [
              for (final p in projects)
                ListTile(
                  leading: Icon(Icons.circle, size: 14, color: context.entity(p.text('color'))),
                  minLeadingWidth: 14,
                  title: Text('${p['name']}'),
                  subtitle: Text(_count(app, p), style: context.type.bodySmall),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => openPage(context, ProjectScreen(p.id)),
                ),
            ],
          ),
        const SizedBox(height: 12),
        OutlinedButton(
          onPressed: () => openSheet<void>(context, const ProjectForm()),
          child: Text(t('New project', 'مشروع جديد')),
        ),
      ],
    );
  }

  String _count(AppModel app, Item p) {
    final own = app.tasks.where((x) => x['project_id'] == p.id && !isStep(x)).toList();
    if (own.isEmpty) return t('No tasks yet', 'لسه مفيش مهام');
    final done = own.where((x) => !isOpen(x)).length;
    return t('$done of ${own.length} done', 'خلص $done من ${own.length}');
  }
}

class ProjectScreen extends StatelessWidget {
  const ProjectScreen(this.id, {super.key});
  final String id;

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppModel>();
    final project = app.store.find('projects', id);
    if (project == null) return const Scaffold();
    final own = app.tasks.where((x) => x['project_id'] == id && !isStep(x)).toList();
    final open = own.where(isOpen).toList();
    final done = own.where((x) => !isOpen(x)).toList();
    return Scaffold(
      appBar: AppBar(
        title: Text('${project['name']}'),
        actions: [
          IconButton(
            icon: const Icon(Icons.edit_outlined),
            tooltip: t('Edit', 'عدّل'),
            onPressed: () => openSheet<void>(context, ProjectForm(project: project)),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
        children: [
          _AddTask(id),
          const SizedBox(height: 12),
          if (open.isNotEmpty)
            PanelList(
              children: [for (final x in open) TaskRow(x, onOpen: () => openTask(context, x))],
            ),
          if (done.isNotEmpty) ...[
            SectionTitle(t('Done', 'خلصت')),
            PanelList(
              children: [for (final x in done) TaskRow(x, onOpen: () => openTask(context, x))],
            ),
          ],
        ],
      ),
    );
  }
}

class _AddTask extends StatefulWidget {
  const _AddTask(this.project);
  final String project;

  @override
  State<_AddTask> createState() => _AddTaskState();
}

class _AddTaskState extends State<_AddTask> {
  final _text = TextEditingController();
  final _focus = FocusNode();

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _add() {
    final title = _text.text.trim();
    if (title.isEmpty) return;
    context.read<AppModel>().addTask(title, extra: {'project_id': widget.project, 'status': 'todo'});
    _text.clear();
    _focus.requestFocus();
  }

  @override
  Widget build(BuildContext context) => TextField(
    controller: _text,
    focusNode: _focus,
    onSubmitted: (_) => _add(),
    decoration: InputDecoration(
      hintText: t('Add a task here', 'ضيف مهمة هنا'),
      suffixIcon: IconButton(
        icon: const Icon(Icons.add_rounded),
        tooltip: t('Add', 'ضيف'),
        onPressed: _add,
      ),
    ),
  );
}

class ColorChoice extends StatelessWidget {
  const ColorChoice({super.key, required this.value, required this.onChanged});
  final String value;
  final ValueChanged<String> onChanged;

  static String _name(String c) => switch (c) {
    'blue' => t('Blue', 'أزرق'),
    'teal' => t('Teal', 'تركواز'),
    'green' => t('Green', 'أخضر'),
    'amber' => t('Amber', 'كهرماني'),
    'coral' => t('Coral', 'مرجاني'),
    'rose' => t('Rose', 'وردي'),
    'violet' => t('Violet', 'بنفسجي'),
    _ => t('Grey', 'رمادي'),
  };

  @override
  Widget build(BuildContext context) => Wrap(
    children: [
      for (final MapEntry(:key, value: color) in context.life.entity.entries)
        Semantics(
          button: true,
          selected: key == value,
          label: _name(key),
          child: InkResponse(
            onTap: () => onChanged(key),
            radius: 24,
            child: SizedBox.square(
              dimension: 48,
              child: Center(
                child: Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(color: color, shape: BoxShape.circle),
                  child: key == value
                      ? Icon(Icons.check_rounded, size: 18, color: context.scheme.surface)
                      : null,
                ),
              ),
            ),
          ),
        ),
    ],
  );
}

class ProjectForm extends StatefulWidget {
  const ProjectForm({super.key, this.project});
  final Item? project;

  @override
  State<ProjectForm> createState() => _ProjectFormState();
}

class _ProjectFormState extends State<ProjectForm> {
  late final _name = TextEditingController(text: widget.project?.text('name'));
  late String _color = widget.project?.text('color') ?? 'blue';

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = context.read<AppModel>();
    final project = widget.project;
    return SheetBody(
      title: project == null ? t('New project', 'مشروع جديد') : t('Edit project', 'عدّل المشروع'),
      children: [
        TextField(
          controller: _name,
          autofocus: project == null,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(hintText: t('Name', 'الاسم')),
        ),
        FieldLabel(t('Colour', 'اللون')),
        ColorChoice(value: _color, onChanged: (v) => setState(() => _color = v)),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: _name.text.trim().isEmpty
              ? null
              : () {
                  final values = {'name': _name.text.trim(), 'color': _color};
                  project == null
                      ? app.store.insert('projects', {...values, 'status': 'active', 'priority': 'medium'})
                      : app.store.update('projects', project.id, values);
                  Navigator.pop(context);
                },
          child: Text(t('Save', 'احفظ')),
        ),
        if (project != null)
          TextButton(
            onPressed: () {
              app.store.update('projects', project.id, {'status': 'archived'});
              Navigator.of(context)
                ..pop()
                ..pop();
            },
            child: Text(t('Archive project', 'أرشف المشروع')),
          ),
      ],
    );
  }
}
