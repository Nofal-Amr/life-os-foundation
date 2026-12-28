import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/app_model.dart';
import '../../core/row.dart';
import '../../core/strings.dart';
import '../../logic/dates.dart';
import '../../logic/tasks.dart';
import '../theme.dart';
import '../widgets.dart';
import 'task_editor.dart';

/// Reminders that aren't tasks: they ring, once or again and again.
class RemindersScreen extends StatelessWidget {
  const RemindersScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppModel>();
    final ahead = <(Item, DateTime)>[];
    final past = <Item>[];
    for (final r in app.store.all('reminders')) {
      final next = upcomingTimes(r, app.now).firstOrNull;
      next == null ? past.add(r) : ahead.add((r, next));
    }
    ahead.sort((a, b) => a.$2.compareTo(b.$2));
    past.sort((a, b) => '${b['remind_at']}'.compareTo('${a['remind_at']}'));
    Widget row(Item r, String detail) => ListTile(
      title: Text('${r['title']}'),
      subtitle: Text(detail, style: context.type.bodySmall),
      onTap: () => openSheet<void>(context, ReminderForm(reminder: r)),
    );
    return Scaffold(
      appBar: AppBar(title: Text(t('Reminders', 'التذكيرات'))),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => openSheet<void>(context, const ReminderForm()),
        icon: const Icon(Icons.add_rounded),
        label: Text(t('New reminder', 'تذكير جديد')),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 110),
        children: [
          if (ahead.isEmpty)
            Nothing(
              t('Nothing will ring', 'مفيش حاجة هترن'),
              detail: t('A reminder rings at its time, even with no internet.', 'التذكير بيرن في وقته حتى من غير نت.'),
            )
          else
            PanelList(
              indent: 16,
              children: [
                for (final (r, at) in ahead)
                  row(
                    r,
                    [
                      relativeDay(at, app.now),
                      clockText(at),
                      if ((r['repeat'] ?? 'none') != 'none') repeatLabel(r.text('repeat')),
                    ].join(' · '),
                  ),
              ],
            ),
          if (past.isNotEmpty) ...[
            SectionTitle(t('Already rang', 'رنّت قبل كده')),
            PanelList(
              indent: 16,
              children: [
                for (final r in past.take(20)) row(r, shortDay(toLocalTime(r['remind_at']) ?? app.now)),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class ReminderForm extends StatefulWidget {
  const ReminderForm({super.key, this.reminder});
  final Item? reminder;

  @override
  State<ReminderForm> createState() => _ReminderFormState();
}

class _ReminderFormState extends State<ReminderForm> {
  late final _title = TextEditingController(text: widget.reminder?.text('title'));
  late String _day, _time;
  late String _repeat = widget.reminder?.text('repeat') ?? 'none';

  @override
  void initState() {
    super.initState();
    final at =
        toLocalTime(widget.reminder?['remind_at']) ??
        context.read<AppModel>().now.add(const Duration(hours: 1));
    _day = isoDay(at);
    _time = widget.reminder == null ? '${two(at.hour)}:00' : hhmm(at);
  }

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final app = context.read<AppModel>();
    final values = {
      'title': _title.text.trim(),
      'remind_at': atTime(_day, _time).toUtc().toIso8601String(),
      'repeat': _repeat,
      'done_at': null,
    };
    final r = widget.reminder;
    r == null ? app.store.insert('reminders', values) : app.store.update('reminders', r.id, values);
    Navigator.pop(context);
    await app.reminders.ask();
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.reminder;
    final gone = _repeat == 'none' && !atTime(_day, _time).isAfter(context.read<AppModel>().now);
    return SheetBody(
      title: r == null ? t('New reminder', 'تذكير جديد') : t('Reminder', 'تذكير'),
      trailing: r == null
          ? null
          : IconButton(
              tooltip: t('Delete', 'امسح'),
              icon: const Icon(Icons.delete_outline_rounded),
              onPressed: () {
                final undo = context.read<AppModel>().remove('reminders', r);
                say(context, t('Deleted', 'اتمسح'), undo: undo);
                Navigator.pop(context);
              },
            ),
      children: [
        TextField(
          controller: _title,
          autofocus: r == null,
          textCapitalization: TextCapitalization.sentences,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(hintText: t('Remind me to…', 'فكّرني…')),
        ),
        FieldLabel(t('When', 'إمتى')),
        DayChoice(value: _day, allowNone: false, onChanged: (v) => setState(() => _day = v!)),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TimeChoice(value: _time, allowNone: false, onChanged: (v) => setState(() => _time = v!)),
        ),
        FieldLabel(t('Repeats', 'بيتكرر')),
        Choices<String>(
          options: {for (final v in ['none', ...repeats]) v: repeatLabel(v)},
          value: _repeat,
          onChanged: (v) => setState(() => _repeat = v),
        ),
        const SizedBox(height: 18),
        if (gone)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Text(t('That time has passed. Pick a later one.', 'الوقت ده عدّى. اختار وقت بعده.'), style: context.type.bodySmall),
          ),
        FilledButton(
          onPressed: _title.text.trim().isEmpty || gone ? null : _save,
          child: Text(t('Save', 'احفظ')),
        ),
      ],
    );
  }
}
