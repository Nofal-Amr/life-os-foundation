// Pictures of the screens, to look at: SHOTS=/some/folder flutter test tool/pictures_test.dart
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lifeos/main.dart';
import 'package:material_ui/material_ui.dart';

import '../test/every_screen.dart';
import '../test/helpers.dart';

void main() {
  final folder = Platform.environment['SHOTS'];
  for (final (language, theme) in [('ar', 'light'), ('en', 'dark')]) {
    for (final MapEntry(key: name, value: build) in everyScreen.entries) {
      testWidgets('$name $language $theme', skip: folder == null, (tester) async {
        final key = GlobalKey();
        await tester.runAsync(loadFonts);
        usePhone(tester);
        final app = (await tester.runAsync(() => demoApp(language: language, theme: theme)))!;
        await tester.pumpWidget(RepaintBoundary(key: key, child: LifeOs(app: app, home: build(app))));
        await tester.pumpAndSettle();
        await tester.runAsync(() async {
          final image = await (key.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage(pixelRatio: 1.4);
          final png = await image.toByteData(format: ui.ImageByteFormat.png);
          await File('$folder/${name.replaceAll(' ', '_')}-$language-$theme.png').writeAsBytes(png!.buffer.asUint8List());
        });
        await tester.pumpWidget(const SizedBox());
      });
    }
  }
}
