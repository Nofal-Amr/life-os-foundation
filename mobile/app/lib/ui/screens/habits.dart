import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/app_model.dart';
import '../../core/row.dart';
import '../../core/strings.dart';
import '../../logic/dates.dart';
import '../theme.dart';
import '../widgets.dart';
import 'projects.dart';

class HabitsScreen extends StatelessWidget {
  const HabitsScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(t('Habits', 'العادات'))),
    body: const HabitList(),
  );
}

/// Each habit with its last seven days. A day without it is only empty: there
/// are no streaks to lose here.
class HabitList extends StatelessWidget {
  const HabitList({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppModel>();
    final today = dayOf(app.now);
    final habits = app.habits;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
      children: [
        if (habits.isEmpty)
          Nothing(
            t('No habits yet', 'لسه مفيش عادات'),
            detail: t('Start with one small thing.', 'ابدأ بحاجة واحدة صغيرة.'),
          ),
        for (final h in habits)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Panel(
              onTap: () => openSheet<void>(context, HabitForm(habit: h)),
              padding: const EdgeInsets.fromLTRB(8, 14, 8, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Text('${h['name']}', style: context.type.titleMedium),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      for (var i = 6; i >= 0; i--)
                        Expanded(child: _day(context, app, h, addDays(today, -i))),
                    ],
                  ),
                ],
              ),
            ),
          ),
        const SizedBox(height: 4),
        OutlinedButton(
          onPressed: () => openSheet<void>(context, const HabitForm()),
          child: Text(t('New habit', 'عادة جديدة')),
        ),
      ],
    );
  }

  Widget _day(BuildContext context, AppModel app, Item habit, DateTime day) => Column(
    children: [
      ExcludeSemantics(
        child: Text(
          isoDay(day) == app.today ? t('Today', 'النهارده') : weekdayShort(day),
          maxLines: 1,
          overflow: TextOverflow.visible,
          softWrap: false,
          style: context.type.labelSmall,
        ),
      ),
      Tick(
        done: app.habitLog(habit.id, isoDay(day)) != null,
        onTap: () => app.toggleHabit(habit.id, isoDay(day)),
        label: '${habit['name']}، ${longDay(day)}',
        color: context.entity(habit.text('color')),
      ),
    ],
  );
}

class HabitForm extends StatefulWidget {
  const HabitForm({super.key, this.habit});
  final Item? habit;

  @override
  State<HabitForm> createState() => _HabitFormState();
}

class _HabitFormState extends State<HabitForm> {
  late final _name = TextEditingController(text: widget.habit?.text('name'));
  late String _color = widget.habit?.text('color') ?? 'teal';

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = context.read<AppModel>();
    final habit = widget.habit;
    return SheetBody(
      title: habit == null ? t('New habit', 'عادة جديدة') : t('Habit', 'عادة'),
      children: [
        TextField(
          controller: _name,
          autofocus: habit == null,
          textCapitalization: TextCapitalization.sentences,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(hintText: t('Read 10 pages', 'اقرا 10 صفحات')),
        ),
        FieldLabel(t('Colour', 'اللون')),
        ColorChoice(value: _color, onChanged: (v) => setState(() => _color = v)),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: _name.text.trim().isEmpty
              ? null
              : () {
                  final values = {'name': _name.text.trim(), 'color': _color};
                  habit == null
                      ? app.store.insert('habits', {...values, 'active': true, 'frequency': 'daily', 'target': 1})
                      : app.store.update('habits', habit.id, values);
                  Navigator.pop(context);
                },
          child: Text(t('Save', 'احفظ')),
        ),
        if (habit != null)
          TextButton(
            // Its days are kept, as on the website.
            onPressed: () {
              app.store.update('habits', habit.id, {'active': false});
              say(
                context,
                t('Stopped. Its days are kept.', 'وقفت. أيامها محفوظة.'),
                undo: () => app.store.update('habits', habit.id, {'active': true}),
              );
              Navigator.pop(context);
            },
            child: Text(t('Stop this habit', 'وقّف العادة دي')),
          ),
      ],
    );
  }
}
