import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'row.dart';
import 'session.dart';
import 'store.dart';
import 'tables.dart';

class ServerRefused implements Exception {
  const ServerRefused(this.status, this.message);
  final int status;
  final String message;
}

/// Sends what changed on this phone, then takes the server's copy. The screens
/// never wait for it.
class Sync extends ChangeNotifier {
  Sync(this._store, this._auth, {http.Client? client}) : _client = client ?? http.Client();

  final Store _store;
  final Auth _auth;
  final http.Client _client;

  bool running = false;
  bool offline = false;
  DateTime? lastSynced;

  /// What the server refused, by table, so it never fails silently.
  final Map<String, String> refused = {};

  Timer? _soon;
  bool _again = false;
  static const _page = 1000;

  /// After a change here: wait for the typing to settle, then send.
  void changed() {
    _soon?.cancel();
    _soon = Timer(const Duration(seconds: 2), () => run(pull: false));
  }

  /// Coming back to the app: take what changed elsewhere, at most once a minute.
  Future<void> resumed() async {
    final last = lastSynced;
    final fresh = last != null && DateTime.now().difference(last) < const Duration(minutes: 1);
    await run(pull: !fresh);
  }

  Future<void> run({bool pull = true}) async {
    if (_auth.demo || _auth.session == null) return;
    if (running) {
      _again = true;
      return;
    }
    running = true;
    notifyListeners();
    try {
      do {
        _again = false;
        await _push();
        if (pull) {
          await _pull();
          lastSynced = DateTime.now();
        }
        offline = false;
      } while (_again);
    } on ServerRefused {
      // Signed out by the server: Auth already says so.
    } catch (_) {
      offline = true;
    } finally {
      running = false;
      notifyListeners();
    }
  }

  Future<http.Response> _send(
    String method,
    String table, {
    Map<String, String> query = const {},
    Object? body,
    String? prefer,
  }) async {
    final uri = Uri.parse('$supabaseUrl/rest/v1/$table').replace(queryParameters: query.isEmpty ? null : query);
    Future<http.Response> once(String token) async {
      final request = http.Request(method, uri)
        ..headers.addAll({
          'apikey': supabaseKey,
          'Authorization': 'Bearer $token',
          'Accept': 'application/json',
          'Content-Type': 'application/json',
          'Prefer': ?prefer,
        });
      if (body != null) request.body = jsonEncode(body);
      return http.Response.fromStream(
        await _client.send(request),
      ).timeout(const Duration(seconds: 30));
    }

    var token = await _auth.token();
    if (token == null) throw const ServerRefused(401, 'signed out');
    var response = await once(token);
    if (response.statusCode == 401) {
      token = await _auth.token(force: true);
      if (token == null) throw const ServerRefused(401, 'signed out');
      response = await once(token);
    }
    final status = response.statusCode;
    if (status >= 500 || status == 429) throw Exception('server busy ($status)');
    if (status >= 400) {
      var message = '$status';
      try {
        message = (jsonDecode(utf8.decode(response.bodyBytes)) as Map)['message'] as String? ?? message;
      } catch (_) {}
      throw ServerRefused(status, message);
    }
    return response;
  }

  static const _serverOwned = {'created_at', 'updated_at'};

  Future<void> _push() async {
    refused.clear();
    // Deletes first and in reverse, so a log put back replaces the old one and
    // nothing is removed before the rows that point to it.
    for (final table in syncedTables.reversed) {
      for (final (:row, :pending) in _store.pendingOf(table.name)) {
        if (pending.deleted) await _guard(table, () => _pushDelete(table, row, pending));
      }
    }
    for (final table in syncedTables) {
      // A step goes after the task it belongs to; otherwise in the order things were done.
      int steps(Item r) => r['parent_task_id'] == null ? 0 : 1;
      final rows = _store.pendingOf(table.name)
        ..sort((a, b) {
          final byParent = steps(a.row) - steps(b.row);
          return byParent != 0 ? byParent : a.pending.stamp - b.pending.stamp;
        });
      for (final (:row, :pending) in rows) {
        if (!pending.deleted) await _guard(table, () => _pushRow(table, row, pending));
      }
    }
  }

  /// One refused row doesn't hold back the rest; it stays on the phone.
  Future<void> _guard(SyncedTable table, Future<void> Function() work) async {
    try {
      await work();
    } on ServerRefused catch (e) {
      if (e.status == 401) rethrow;
      refused[table.name] = e.message;
    }
  }

  Map<String, String> _match(SyncedTable table, Item row) => {
    for (final column in table.key)
      column: 'eq.${column == 'user_id' ? _auth.session!.userId : row[column]}',
  };

  Future<void> _pushDelete(SyncedTable table, Item row, Pending pending) async {
    await _send('DELETE', table.name, query: _match(table, row), prefer: 'return=minimal');
    _store.markSent(table.name, row.id, pending.stamp);
  }

  Future<void> _pushRow(SyncedTable table, Item row, Pending pending) async {
    if (!pending.isNew) {
      await _send(
        'PATCH',
        table.name,
        query: {'id': 'eq.${row.id}'},
        body: {
          for (final c in pending.columns)
            if (!_serverOwned.contains(c) && c != 'id' && c != 'user_id') c: row[c],
        },
        prefer: 'return=minimal',
      );
      _store.markSent(table.name, row.id, pending.stamp);
      return;
    }
    final body = {
      for (final MapEntry(:key, :value) in row.entries)
        if (!_serverOwned.contains(key)) key: value,
      'user_id': _auth.session!.userId,
    };
    // The server keeps the id of a log it already has for that day.
    if (!table.keyedById) body.remove('id');
    final response = await _send(
      'POST',
      table.name,
      query: {'on_conflict': table.key.join(',')},
      body: [body],
      prefer: 'resolution=merge-duplicates,return=representation',
    );
    final saved = (jsonDecode(utf8.decode(response.bodyBytes)) as List).firstOrNull as Item?;
    _store.markSent(table.name, row.id, pending.stamp, saved: saved);
  }

  Future<void> _pull() async {
    Future<void> one(SyncedTable table) async {
      final rows = <Item>[];
      while (true) {
        final response = await _send(
          'GET',
          table.name,
          query: {'select': '*', 'order': 'id', 'limit': '$_page', 'offset': '${rows.length}'},
        );
        final page = (jsonDecode(utf8.decode(response.bodyBytes)) as List).cast<Item>();
        rows.addAll(page);
        if (page.length < _page) break;
      }
      await _store.replaceFromServer(table.name, rows);
    }

    await Future.wait([for (final table in syncedTables) _guard(table, () => one(table))]);
  }

  @override
  void dispose() {
    _soon?.cancel();
    super.dispose();
  }
}
