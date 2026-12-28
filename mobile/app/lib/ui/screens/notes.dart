import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/app_model.dart';
import '../../core/row.dart';
import '../../core/store.dart';
import '../../core/strings.dart';
import '../theme.dart';
import '../widgets.dart';

/// Notes locked on the website stay locked here: their text is never shown raw.
bool isLocked(Item note) => (note.text('body') ?? '').startsWith('lifeos-vault:');

List<Map<String, dynamic>>? checklistOf(Item note) {
  final list = note['checklist'];
  return list is List ? [for (final i in list) Map<String, dynamic>.from(i as Map)] : null;
}

class NotesScreen extends StatefulWidget {
  const NotesScreen({super.key});

  @override
  State<NotesScreen> createState() => _NotesScreenState();
}

class _NotesScreenState extends State<NotesScreen> {
  String _search = '';

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppModel>();
    final words = _search.trim().toLowerCase();
    final notes = app.store.all('notes').where((n) {
      if (n['archived'] == true) return false;
      if (words.isEmpty) return true;
      final list = checklistOf(n)?.map((i) => i['text']).join(' ') ?? '';
      return '${n['title']} ${isLocked(n) ? '' : n['body']} $list ${n['tags']}'.toLowerCase().contains(words);
    }).toList()
      ..sort((a, b) {
        final pin = (b['pinned'] == true ? 1 : 0) - (a['pinned'] == true ? 1 : 0);
        return pin != 0 ? pin : '${b['updated_at']}'.compareTo('${a['updated_at']}');
      });
    return Scaffold(
      appBar: AppBar(title: Text(t('Notes', 'النوتس'))),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => openPage(context, const NoteScreen()),
        icon: const Icon(Icons.edit_rounded),
        label: Text(t('New note', 'نوت جديدة')),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 110),
        children: [
          TextField(
            onChanged: (v) => setState(() => _search = v),
            decoration: InputDecoration(
              hintText: t('Search notes', 'دور في النوتس'),
              prefixIcon: const Icon(Icons.search_rounded),
            ),
          ),
          const SizedBox(height: 12),
          if (notes.isEmpty)
            Nothing(words.isEmpty ? t('No notes yet', 'لسه مفيش نوتس') : t('No note has these words', 'مفيش نوت فيها الكلام ده')),
          for (final n in notes)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Panel(
                onTap: () => isLocked(n)
                    ? say(context, t('This note is locked. Open it on the website.', 'النوت دي مقفولة. افتحها من الموقع.'))
                    : openPage(context, NoteScreen(id: n.id)),
                padding: const EdgeInsets.all(16),
                child: _preview(context, n),
              ),
            ),
        ],
      ),
    );
  }

  Widget _preview(BuildContext context, Item n) {
    final title = (n.text('title') ?? '').trim();
    final list = checklistOf(n);
    final body = isLocked(n)
        ? t('Locked', 'مقفولة')
        : list != null
        ? ''
        : (n.text('body') ?? '').trim();
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (title.isNotEmpty) Text(title, style: context.type.titleMedium),
              if (list != null && !isLocked(n))
                for (final i in list.take(4))
                  Row(
                    spacing: 8,
                    children: [
                      Icon(
                        i['done'] == true ? Icons.check_circle_rounded : Icons.circle_outlined,
                        size: 15,
                        color: context.life.muted,
                      ),
                      Expanded(
                        child: Text('${i['text']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: context.type.bodySmall),
                      ),
                    ],
                  ),
              if (body.isNotEmpty)
                Text(
                  body,
                  maxLines: 5,
                  overflow: TextOverflow.ellipsis,
                  style: title.isEmpty ? context.type.bodyLarge : context.type.bodySmall,
                ),
            ],
          ),
        ),
        if (n['pinned'] == true)
          Icon(Icons.push_pin_rounded, size: 16, color: context.life.muted, semanticLabel: t('Pinned', 'مثبتة')),
      ],
    );
  }
}

/// Writing a note. It saves itself; an empty one leaves nothing behind.
class NoteScreen extends StatefulWidget {
  const NoteScreen({super.key, this.id});
  final String? id;

  @override
  State<NoteScreen> createState() => _NoteScreenState();
}

class _NoteScreenState extends State<NoteScreen> {
  late final AppModel _app = context.read<AppModel>();
  late String? _id = widget.id;
  late final Item? _first = _app.store.find('notes', widget.id);
  late final _title = TextEditingController(text: _first?.text('title'));
  late final _body = TextEditingController(text: _first?.text('body'));
  late List<Map<String, dynamic>>? _list = _first == null ? null : checklistOf(_first);
  late bool _pinned = _first?['pinned'] == true;

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    super.dispose();
  }

  void _save() {
    final values = {
      'title': _title.text.trim(),
      'body': _body.text.isEmpty ? null : _body.text,
      'checklist': _list,
      'pinned': _pinned,
    };
    if (_id != null) {
      _app.store.update('notes', _id!, values);
    } else if (_title.text.trim().isNotEmpty ||
        _body.text.trim().isNotEmpty ||
        (_list?.any((i) => '${i['text']}'.trim().isNotEmpty) ?? false)) {
      _id = _app.store.insert('notes', {...values, 'tags': <String>[], 'archived': false}).id;
    }
  }

  void _toList() {
    final lines = _body.text.split('\n').where((l) => l.trim().isNotEmpty).toList();
    setState(() {
      _list = [
        for (final l in lines.isEmpty ? [''] : lines) {'id': Store.newId(), 'text': l.trim(), 'done': false},
      ];
      _body.clear();
    });
    _save();
  }

  void _toText() {
    setState(() {
      _body.text = _list!.map((i) => '${i['text']}').join('\n');
      _list = null;
    });
    _save();
  }

  @override
  Widget build(BuildContext context) {
    final list = _list;
    const plain = InputDecoration(
      filled: false,
      border: InputBorder.none,
      enabledBorder: InputBorder.none,
      focusedBorder: InputBorder.none,
      contentPadding: EdgeInsets.symmetric(vertical: 10),
    );
    return Scaffold(
      appBar: AppBar(
        actions: [
          IconButton(
            icon: Icon(list == null ? Icons.checklist_rounded : Icons.notes_rounded),
            tooltip: list == null ? t('Make it a checklist', 'خليها قايمة') : t('Make it text', 'خليها كلام'),
            onPressed: list == null ? _toList : _toText,
          ),
          IconButton(
            icon: Icon(_pinned ? Icons.push_pin_rounded : Icons.push_pin_outlined),
            tooltip: _pinned ? t('Unpin', 'شيل التثبيت') : t('Pin', 'ثبّت'),
            onPressed: () {
              setState(() => _pinned = !_pinned);
              _save();
            },
          ),
          IconButton(
            icon: const Icon(Icons.delete_outline_rounded),
            tooltip: t('Delete', 'امسح'),
            onPressed: () {
              final note = _app.store.find('notes', _id);
              if (note != null) {
                final undo = _app.remove('notes', note);
                say(context, t('Deleted', 'اتمسحت'), undo: undo);
              }
              Navigator.pop(context);
            },
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 40),
        children: [
          TextField(
            controller: _title,
            style: context.type.headlineSmall,
            textCapitalization: TextCapitalization.sentences,
            decoration: plain.copyWith(hintText: t('Title', 'العنوان')),
            onChanged: (_) => _save(),
          ),
          if (list == null)
            TextField(
              controller: _body,
              autofocus: widget.id == null,
              maxLines: null,
              minLines: 12,
              textCapitalization: TextCapitalization.sentences,
              decoration: plain.copyWith(hintText: t('Write…', 'اكتب…')),
              onChanged: (_) => _save(),
            )
          else ...[
            for (final item in list)
              Row(
                key: ValueKey(item['id']),
                children: [
                  Tick(
                    done: item['done'] == true,
                    label: '${item['text']}',
                    onTap: () {
                      setState(() => item['done'] = item['done'] != true);
                      _save();
                    },
                  ),
                  Expanded(
                    child: TextFormField(
                      initialValue: '${item['text']}',
                      autofocus: item['text'] == '',
                      textInputAction: TextInputAction.next,
                      decoration: plain,
                      onChanged: (v) {
                        item['text'] = v;
                        _save();
                      },
                      onFieldSubmitted: (_) => _addItem(),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded, size: 18),
                    tooltip: t('Remove', 'شيل'),
                    onPressed: () {
                      setState(() => list.remove(item));
                      _save();
                    },
                  ),
                ],
              ),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                onPressed: _addItem,
                icon: const Icon(Icons.add_rounded),
                label: Text(t('Add', 'ضيف')),
              ),
            ),
          ],
        ],
      ),
    );
  }

  void _addItem() => setState(() => _list!.add({'id': Store.newId(), 'text': '', 'done': false}));
}
