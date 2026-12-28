import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:lifeos/core/app_model.dart';
import 'package:lifeos/core/row.dart';
import 'package:lifeos/logic/tasks.dart';
import 'package:lifeos/main.dart';
import 'package:lifeos/ui/shell.dart';
import 'package:material_ui/material_ui.dart';

import 'every_screen.dart';
import 'helpers.dart';

Future<AppModel> open(
  WidgetTester tester,
  Widget Function(AppModel) home, {
  String language = 'en',
  double textScale = 1,
  double width = 393,
}) async {
  await tester.runAsync(loadFonts);
  usePhone(tester, textScale: textScale, width: width);
  final app = (await tester.runAsync(() => demoApp(language: language)))!;
  await tester.pumpWidget(LifeOs(app: app, home: home(app)));
  await tester.pumpAndSettle();
  return app;
}

/// Lets what was saved finish, and the timers behind messages run out.
Future<void> close(WidgetTester tester, AppModel app) async {
  var written = false;
  unawaited(app.store.flushed().then((_) => written = true));
  // The database answers in real time, the screen in test time: take turns.
  for (var i = 0; i < 400 && !written; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 2)));
    await tester.pump();
  }
  expect(written, isTrue);
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 10));
}

void main() {
  // Text running out of its box, or any error while building, fails these.
  for (final MapEntry(key: name, value: build) in everyScreen.entries) {
    testWidgets('$name fits a phone in Arabic', (tester) async {
      final app = await open(tester, build, language: 'ar');
      await close(tester, app);
    });
    testWidgets('$name fits a narrow phone with large text', (tester) async {
      final app = await open(tester, build, textScale: 1.6, width: 340);
      await close(tester, app);
    });
  }

  testWidgets('typing a line adds everything in it, and undo takes it all back', (tester) async {
    final app = await open(tester, (_) => const Shell());
    final tasks = app.store.all('tasks').length, spent = app.store.all('transactions').length;
    await tester.longPress(find.byIcon(Icons.mic_rounded));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'أذاكر بعد العصر، 120 غدا');
    await tester.pumpAndSettle();
    expect(find.textContaining('20 min after Asr'), findsOneWidget);
    await tester.tap(find.text('Add 2'));
    await tester.pumpAndSettle();

    expect(app.store.all('tasks'), hasLength(tasks + 1));
    expect(app.store.all('transactions'), hasLength(spent + 1));
    final added = app.store.all('tasks').singleWhere((r) => r['title'] == 'أذاكر');
    expect((added.day('due_date'), added.clock('due_time')), ('2026-12-28', '15:05'));

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(app.store.all('tasks'), hasLength(tasks));
    expect(app.store.all('transactions'), hasLength(spent));
    await close(tester, app);
  });

  testWidgets('finishing the next action from Today can be undone', (tester) async {
    final app = await open(tester, (_) => const Shell());
    int done() => app.store.all('tasks').where((r) => !isOpen(r)).length;
    final before = done();
    await tester.tap(find.text('Done').first);
    await tester.pumpAndSettle();
    expect(done(), before + 1);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(done(), before);
    await close(tester, app);
  });

  testWidgets('the bar at the bottom goes everywhere', (tester) async {
    final app = await open(tester, (_) => const Shell());
    for (final (tab, shows) in [('Tasks', 'Projects'), ('Calendar', 'December 2026'), ('More', 'Money')]) {
      await tester.tap(find.text(tab).last);
      await tester.pumpAndSettle();
      expect(find.text(shows), findsWidgets, reason: tab);
    }
    await tester.tap(find.text('Money'));
    await tester.pumpAndSettle();
    expect(find.text('Accounts'), findsOneWidget);
    await close(tester, app);
  });
}
