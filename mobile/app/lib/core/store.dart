import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import 'row.dart';
import 'tables.dart';

/// A change made on this phone that the server doesn't have yet.
class Pending {
  Pending({required this.isNew, required this.columns, required this.deleted, required this.stamp});

  /// Never reached the server: sent whole. Otherwise only [columns] are sent, so
  /// a field edited on the website meanwhile isn't put back.
  final bool isNew;
  final Set<String> columns;
  final bool deleted;

  /// Tells a change made while an older one was being sent.
  final int stamp;
}

class _Entry {
  _Entry(this.row, [this.pending]);
  Item row;
  Pending? pending;
}

/// Everything the app shows, kept on the phone. Screens read it from memory, so
/// they open at once with or without internet; every change is written to the
/// phone's database before anything is sent.
class Store extends ChangeNotifier {
  Store._(this._db);

  final Database _db;
  final Map<String, Map<String, _Entry>> _tables = {for (final t in syncedTables) t.name: {}};
  int _stamp = 0;
  Future<void> _writes = Future.value();

  /// Called after a change made here, to send it and to reset the reminders.
  VoidCallback? onLocalChange;

  static const _uuid = Uuid();
  static String newId() => _uuid.v4();

  static Future<Store> open(DatabaseFactory factory, String path) async {
    final db = await factory.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: (db, _) => db.execute(
          'CREATE TABLE rows (tbl TEXT NOT NULL, id TEXT NOT NULL, json TEXT NOT NULL, '
          'is_new INTEGER NOT NULL DEFAULT 0, columns TEXT, deleted INTEGER NOT NULL DEFAULT 0, '
          'stamp INTEGER NOT NULL DEFAULT 0, PRIMARY KEY (tbl, id))',
        ),
      ),
    );
    final store = Store._(db);
    for (final r in await db.query('rows')) {
      final columns = r['columns'] as String?;
      final stamp = r['stamp'] as int;
      if (stamp > store._stamp) store._stamp = stamp;
      store._tables[r['tbl']]?[r['id'] as String] = _Entry(
        jsonDecode(r['json'] as String) as Item,
        columns == null
            ? null
            : Pending(
                isNew: r['is_new'] == 1,
                columns: columns.isEmpty ? {} : columns.split(',').toSet(),
                deleted: r['deleted'] == 1,
                stamp: stamp,
              ),
      );
    }
    return store;
  }

  /* ------------------------------ reading ------------------------------ */

  Iterable<Item> all(String table) =>
      _tables[table]!.values.where((e) => !(e.pending?.deleted ?? false)).map((e) => e.row);

  Item? find(String table, String? id) {
    final entry = id == null ? null : _tables[table]![id];
    return entry == null || (entry.pending?.deleted ?? false) ? null : entry.row;
  }

  Item? firstWhere(String table, bool Function(Item) test) {
    for (final row in all(table)) {
      if (test(row)) return row;
    }
    return null;
  }

  int get pendingCount =>
      _tables.values.fold(0, (sum, t) => sum + t.values.where((e) => e.pending != null).length);

  /* ------------------------------ writing ------------------------------ */

  /// Adds a row; an id and times are filled in. Returns the row as kept.
  Item insert(String table, Item values) {
    final now = DateTime.now().toUtc().toIso8601String();
    final row = {'id': newId(), 'created_at': now, 'updated_at': now, ...values};
    _put(table, row, isNew: true, columns: row.keys.toSet());
    return row;
  }

  /// Changes some columns of a row.
  void update(String table, String id, Item patch) {
    final entry = _tables[table]![id];
    if (entry == null || patch.isEmpty) return;
    _put(
      table,
      {...entry.row, ...patch, 'updated_at': DateTime.now().toUtc().toIso8601String()},
      isNew: entry.pending?.isNew ?? false,
      columns: {...?entry.pending?.columns, ...patch.keys},
    );
  }

  /// Changes the row [test] finds, or adds one with [identity] and [patch].
  void upsert(String table, bool Function(Item) test, Item identity, Item patch) {
    final existing = firstWhere(table, test);
    if (existing == null) {
      insert(table, {...identity, ...patch});
    } else {
      update(table, existing.id, patch);
    }
  }

  void delete(String table, String id) {
    final entry = _tables[table]![id];
    if (entry == null) return;
    entry.pending = Pending(isNew: false, columns: {}, deleted: true, stamp: ++_stamp);
    _save(table, id, entry);
    _changed();
  }

  /// Puts a row back exactly as it was before a change or a delete (Undo).
  void restore(String table, Item row) {
    final entry = _tables[table]![row.id];
    final wasDeleted = entry == null || (entry.pending?.deleted ?? false);
    _put(
      table,
      row,
      // A deleted row may already be gone from the server: send it whole again.
      isNew: wasDeleted || (entry.pending?.isNew ?? false),
      columns: row.keys.toSet(),
    );
  }

  void _put(String table, Item row, {required bool isNew, required Set<String> columns}) {
    final entry = _Entry(
      row,
      Pending(isNew: isNew, columns: columns, deleted: false, stamp: ++_stamp),
    );
    _tables[table]![row.id] = entry;
    _save(table, row.id, entry);
    _changed();
  }

  void _changed() {
    notifyListeners();
    onLocalChange?.call();
  }

  Map<String, Object?> _record(String table, String id, _Entry entry) => {
    'tbl': table,
    'id': id,
    'json': jsonEncode(entry.row),
    'is_new': (entry.pending?.isNew ?? false) ? 1 : 0,
    'columns': entry.pending?.columns.join(','),
    'deleted': (entry.pending?.deleted ?? false) ? 1 : 0,
    'stamp': entry.pending?.stamp ?? 0,
  };

  /// Database writes run one after another, in the order they were made.
  Future<void> _queue(Future<void> Function() work) =>
      _writes = _writes.then((_) => work()).catchError((Object e, StackTrace s) {
        FlutterError.reportError(FlutterErrorDetails(exception: e, stack: s, library: 'store'));
      });

  void _save(String table, String id, _Entry entry) {
    final record = _record(table, id, entry);
    _queue(() => _db.insert('rows', record, conflictAlgorithm: ConflictAlgorithm.replace));
  }

  void _drop(String table, String id) {
    _tables[table]!.remove(id);
    _queue(() => _db.delete('rows', where: 'tbl = ? AND id = ?', whereArgs: [table, id]));
  }

  /// Everything written so far is on disk.
  Future<void> flushed() => _writes;

  /* ------------------------------ syncing ------------------------------ */

  List<({Item row, Pending pending})> pendingOf(String table) => [
    for (final e in _tables[table]!.values)
      if (e.pending != null) (row: e.row, pending: e.pending!),
  ];

  /// The server has this change. Kept as pending if it changed again meanwhile.
  /// [saved] is the row as the server keeps it, when it chose the id.
  void markSent(String table, String id, int stamp, {Item? saved}) {
    final entry = _tables[table]![id];
    if (entry == null) return;
    final changedAgain = entry.pending?.stamp != stamp;
    if (!changedAgain && entry.pending!.deleted) {
      _drop(table, id);
      return;
    }
    final keptId = saved?.id ?? id;
    if (keptId != id) {
      _drop(table, id);
      // Another copy of the same row may have arrived already.
      entry.row = {...entry.row, 'id': keptId};
      _tables[table]![keptId] = entry;
    }
    if (changedAgain) {
      final p = entry.pending!;
      entry.pending = Pending(
        isNew: false,
        columns: p.columns,
        deleted: p.deleted,
        stamp: p.stamp,
      );
    } else {
      entry.pending = null;
      if (saved != null) entry.row = saved;
    }
    _save(table, keptId, entry);
  }

  /// Takes the server's rows, except over changes it hasn't been sent yet.
  Future<void> replaceFromServer(String table, List<Item> rows) async {
    final kept = _tables[table]!;
    final ids = {for (final r in rows) r.id};
    final gone = [
      for (final MapEntry(:key, :value) in kept.entries)
        if (value.pending == null && !ids.contains(key)) key,
    ];
    var changed = gone.isNotEmpty;
    final batch = _db.batch();
    for (final id in gone) {
      kept.remove(id);
      batch.delete('rows', where: 'tbl = ? AND id = ?', whereArgs: [table, id]);
    }
    for (final row in rows) {
      final entry = kept[row.id];
      if (entry?.pending != null) continue;
      if (entry != null && jsonEncode(entry.row) == jsonEncode(row)) continue;
      final fresh = _Entry(row);
      kept[row.id] = fresh;
      batch.insert(
        'rows',
        _record(table, row.id, fresh),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
      changed = true;
    }
    if (!changed) return;
    await _queue(() => batch.commit(noResult: true));
    notifyListeners();
  }

  /// Fills the phone with sample rows (demo mode); nothing is ever sent.
  Future<void> seed(Map<String, List<Item>> data) async {
    await clear();
    for (final MapEntry(key: table, value: rows) in data.entries) {
      if (_tables.containsKey(table)) await replaceFromServer(table, rows);
    }
  }

  /// Signing out leaves nothing behind on the phone.
  Future<void> clear() async {
    for (final t in _tables.values) {
      t.clear();
    }
    await _queue(() => _db.delete('rows'));
    notifyListeners();
  }
}
