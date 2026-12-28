import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lifeos/core/row.dart';
import 'package:lifeos/core/session.dart';
import 'package:lifeos/core/store.dart';
import 'package:lifeos/core/sync.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// A small stand-in for the server: tables of rows, matched the way PostgREST does.
class FakeServer {
  final tables = <String, List<Item>>{};
  final log = <String>[];
  bool down = false;
  Set<String> refuse = {};

  late final client = MockClient((request) async {
    if (down) throw http.ClientException('no internet');
    final table = request.url.pathSegments.last;
    final q = request.url.queryParameters;
    log.add('${request.method} $table ${request.body}');
    final rows = tables[table] ??= [];
    bool matches(Item r) => q.entries
        .where((e) => e.value.startsWith('eq.'))
        .every((e) => '${r[e.key]}' == e.value.substring(3));
    switch (request.method) {
      case 'GET':
        return http.Response(jsonEncode(rows), 200, headers: {'content-type': 'application/json; charset=utf-8'});
      case 'DELETE':
        rows.removeWhere(matches);
      case 'PATCH':
        for (final r in rows.where(matches)) {
          r.addAll(jsonDecode(request.body) as Item);
        }
      case 'POST':
        if (refuse.contains(table)) return http.Response('{"message":"no such column"}', 400);
        final body = (jsonDecode(request.body) as List).single as Item;
        final keys = q['on_conflict']!.split(',');
        final found = rows.where((r) => keys.every((k) => r[k] == body[k])).firstOrNull;
        if (found != null) {
          found.addAll(body);
        } else {
          rows.add({'id': 'server-${rows.length}', ...body});
        }
        return http.Response(jsonEncode([found ?? rows.last]), 201, headers: {'content-type': 'application/json; charset=utf-8'});
    }
    return http.Response('', 204);
  });
}

void main() {
  sqfliteFfiInit();
  late Store store;
  late Auth auth;
  late FakeServer server;
  late Sync sync;

  setUp(() async {
    store = await Store.open(databaseFactoryFfi, inMemoryDatabasePath);
    await store.clear();
    server = FakeServer();
    auth = Auth()
      ..session = Session(accessToken: 'a', refreshToken: 'r', expiresAt: 4000000000, userId: 'me');
    sync = Sync(store, auth, client: server.client);
  });

  test('a task made offline is sent once the server answers, exactly once', () async {
    server.down = true;
    final task = store.insert('tasks', {'title': 'كلم ماما', 'status': 'todo'});
    await sync.run();
    expect(sync.offline, isTrue);
    expect(store.pendingCount, 1);

    server.down = false;
    await sync.run();
    await sync.run();
    expect(server.tables['tasks']!.single['title'], 'كلم ماما');
    expect(server.tables['tasks']!.single['id'], task.id);
    expect(store.pendingCount, 0);
  });

  test('only the changed field is sent, so an edit made elsewhere survives', () async {
    server.tables['tasks'] = [{'id': 't', 'title': 'old', 'status': 'todo', 'priority': 'low'}];
    await sync.run();
    store.update('tasks', 't', {'status': 'completed'});
    server.tables['tasks']!.single['title'] = 'renamed on the website';
    await sync.run();
    expect(server.tables['tasks']!.single, containsPair('title', 'renamed on the website'));
    expect(store.find('tasks', 't')!['title'], 'renamed on the website');
    expect(store.find('tasks', 't')!['status'], 'completed');
  });

  test('one habit ticked on both devices on one day stays one row', () async {
    server.tables['habit_logs'] = [{'id': 's', 'habit_id': 'h', 'log_date': '2026-12-28', 'user_id': 'me'}];
    store.insert('habit_logs', {'habit_id': 'h', 'log_date': '2026-12-28'});
    await sync.run();
    expect(server.tables['habit_logs'], hasLength(1));
    expect(store.all('habit_logs').single.id, 's');
  });

  test('unticking before it was ever sent leaves nothing on the server', () async {
    final log = store.insert('habit_logs', {'habit_id': 'h', 'log_date': '2026-12-28'});
    store.delete('habit_logs', log.id);
    await sync.run();
    expect(server.tables['habit_logs'] ?? [], isEmpty);
    expect(store.pendingCount, 0);
  });

  test('undoing a delete brings the row back even after the server lost it', () async {
    server.tables['tasks'] = [{'id': 't', 'title': 'keep me'}];
    await sync.run();
    final before = store.find('tasks', 't')!;
    store.delete('tasks', 't');
    await sync.run();
    expect(server.tables['tasks'], isEmpty);
    store.restore('tasks', before);
    await sync.run();
    expect(server.tables['tasks']!.single['title'], 'keep me');
  });

  test('one refused table is named and the rest still go', () async {
    server.refuse = {'events'};
    store.insert('events', {'title': 'e', 'start_at': 'x'});
    store.insert('notes', {'title': 'n'});
    await sync.run();
    expect(sync.refused.keys, ['events']);
    expect(server.tables['notes'], hasLength(1));
    expect(store.pendingCount, 1);
    expect(store.all('events'), hasLength(1), reason: 'what was typed is never thrown away');
  });

  test('steps go after their task, whatever was edited last', () async {
    final parent = store.insert('tasks', {'title': 'big'});
    store.insert('tasks', {'title': 'step', 'parent_task_id': parent.id});
    store.update('tasks', parent.id, {'title': 'bigger'});
    await sync.run();
    expect(server.tables['tasks']!.map((t) => t['title']), ['bigger', 'step']);
  });

  test('a sign-in link counts only when it carries a real session', () {
    expect(Session.fromCallback(Uri.parse('lifeosnative://auth-callback#nothing')), isNull);
    expect(Session.fromCallback(Uri.parse('https://evil.example/#access_token=a.b.c')), isNull);
    final claims = base64Url.encode(utf8.encode('{"sub":"u","exp":5,"email":"x"}'));
    final ok = Session.fromCallback(
      Uri.parse('lifeosnative://auth-callback#access_token=h.$claims.s&refresh_token=r'),
    );
    expect(ok!.userId, 'u');
  });
}
