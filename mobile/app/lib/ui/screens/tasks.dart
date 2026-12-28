import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/app_model.dart';
import '../../core/row.dart';
import '../../core/strings.dart';
import '../../logic/tasks.dart';
import '../theme.dart';
import '../widgets.dart';
import 'habits.dart';
import 'projects.dart';
import 'task_editor.dart';

/// Tasks, habits and projects side by side; swipe between them.
class TasksScreen extends StatelessWidget {
  const TasksScreen({super.key});

  @override
  Widget build(BuildContext context) => DefaultTabController(
    length: 3,
    child: SafeArea(
      bottom: false,
      child: Column(
        children: [
          TabBar(
            labelStyle: context.type.labelLarge,
            unselectedLabelStyle: context.type.labelLarge,
            dividerColor: context.life.line,
            tabs: [
              Tab(text: t('Tasks', 'المهام')),
              Tab(text: t('Habits', 'العادات')),
              Tab(text: t('Projects', 'المشاريع')),
            ],
          ),
          const Expanded(child: TabBarView(children: [_TaskList(), HabitList(), ProjectList()])),
        ],
      ),
    ),
  );
}

String groupLabel(TaskGroup g) => switch (g) {
  TaskGroup.earlier => t('From earlier', 'من قبل كده'),
  TaskGroup.today => t('Today', 'النهارده'),
  TaskGroup.upcoming => t('Coming up', 'جاي'),
  TaskGroup.noDate => t('No date', 'من غير تاريخ'),
  TaskGroup.doneToday => t('Done today', 'خلصت النهارده'),
};

class _TaskList extends StatefulWidget {
  const _TaskList();

  @override
  State<_TaskList> createState() => _TaskListState();
}

class _TaskListState extends State<_TaskList> with AutomaticKeepAliveClientMixin {
  String _search = '';

  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final app = context.watch<AppModel>();
    final all = app.tasks;
    final words = _search.trim().toLowerCase();
    if (words.isNotEmpty) {
      final found = [
        for (final x in all)
          if (!isStep(x) && '${x['title']} ${x['description'] ?? ''}'.toLowerCase().contains(words)) x,
      ]..sort((a, b) => (isOpen(a) ? 0 : 1) - (isOpen(b) ? 0 : 1));
      return _list([
        if (found.isEmpty)
          Nothing(t('No task has these words', 'مفيش مهمة فيها الكلام ده'))
        else
          PanelList(children: [for (final x in found.take(100)) _row(x)]),
      ]);
    }
    final groups = groupTasks(all, app.today);
    return _list([
      if (groups.isEmpty)
        Nothing(
          t('No tasks yet', 'لسه مفيش مهام'),
          detail: t('Say what is on your mind, all at once.', 'قول كل اللي في بالك مرة واحدة.'),
        ),
      for (final MapEntry(:key, :value) in groups.entries) ...[
        SectionTitle(groupLabel(key)),
        PanelList(children: [for (final x in value) _row(x, day: key != TaskGroup.today)]),
      ],
    ]);
  }

  Widget _row(Item task, {bool day = true}) =>
      TaskRow(task, showDay: day, onOpen: () => openTask(context, task));

  Widget _list(List<Widget> children) => RefreshIndicator(
    onRefresh: context.read<AppModel>().sync.run,
    child: ListView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
      children: [
        TextField(
          onChanged: (v) => setState(() => _search = v),
          textInputAction: TextInputAction.search,
          decoration: InputDecoration(
            hintText: t('Search tasks', 'دور في المهام'),
            prefixIcon: const Icon(Icons.search_rounded),
          ),
        ),
        ...children,
      ],
    ),
  );
}
