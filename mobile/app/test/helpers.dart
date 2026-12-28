import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:lifeos/core/app_model.dart';
import 'package:lifeos/core/demo.dart';
import 'package:lifeos/core/session.dart';
import 'package:lifeos/core/store.dart';
import 'package:lifeos/core/strings.dart';
import 'package:lifeos/core/sync.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// The app with its sample data at a fixed moment, a Monday afternoon by default.
Future<AppModel> demoApp({String language = 'ar', String theme = 'light', DateTime? now, bool signedIn = true}) async {
  sqfliteFfiInit();
  await initializeDateFormatting();
  SharedPreferences.setMockInitialValues({'language': language, 'theme': theme});
  final at = now ?? DateTime(2026, 12, 28, 13, 20);
  arabic = language == 'ar';
  final store = await Store.open(databaseFactoryFfiNoIsolate, inMemoryDatabasePath);
  await store.seed(signedIn ? demoData(at) : const {});
  final auth = Auth()..demo = signedIn;
  return AppModel(
    store: store,
    auth: auth,
    sync: Sync(store, auth),
    prefs: await SharedPreferences.getInstance(),
    clock: () => at,
  );
}

/// Real letters in test pictures, instead of boxes.
Future<void> loadFonts() async {
  Future<void> load(String family, List<String> files) async {
    final loader = FontLoader(family);
    for (final f in files) {
      loader.addFont(File(f).readAsBytes().then((b) => ByteData.sublistView(b)));
    }
    await loader.load();
  }

  final root = Platform.environment['FLUTTER_ROOT'];
  await load('Hanken', [for (final w in [400, 500, 600, 700]) 'assets/fonts/HankenGrotesk-$w.ttf']);
  await load('NotoArabic', [for (final w in [400, 500, 600, 700]) 'assets/fonts/NotoSansArabic-$w.ttf']);
  await load('Naskh', ['assets/fonts/NotoNaskhArabic-400.ttf']);
  final icons = File('$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
  if (icons.existsSync()) await load('MaterialIcons', [icons.path]);
}

/// A common phone: 393 × 852 points.
void usePhone(WidgetTester tester, {double textScale = 1, double width = 393}) {
  tester.view
    ..physicalSize = Size(width * 2, 852 * 2)
    ..devicePixelRatio = 2
    ..padding = const FakeViewPadding(top: 80, bottom: 48);
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}
