import 'package:app_links/app_links.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';

import 'core/app_model.dart';
import 'core/session.dart';
import 'core/store.dart';
import 'core/strings.dart';
import 'core/sync.dart';
import 'ui/screens/sign_in.dart';
import 'ui/shell.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting();
  final prefs = await SharedPreferences.getInstance();
  final store = await Store.open(databaseFactory, p.join(await getDatabasesPath(), 'lifeos.db'));
  final auth = Auth();
  await auth.load();
  final app = AppModel(store: store, auth: auth, sync: Sync(store, auth), prefs: prefs);
  await app.reminders.start();
  // The browser hands a finished sign-in back through this app's own link.
  AppLinks().uriLinkStream.listen(auth.finishBrowserSignIn);
  runApp(LifeOs(app: app));
  app.resumed();
}

class LifeOs extends StatelessWidget {
  const LifeOs({super.key, required this.app, this.home});
  final AppModel app;
  final Widget? home;

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider.value(
    value: app,
    child: Consumer<AppModel>(
      builder: (context, app, _) => MaterialApp(
        title: 'Life OS',
        debugShowCheckedModeBanner: false,
        theme: lifeTheme(Brightness.light, arabic: arabic),
        darkTheme: lifeTheme(Brightness.dark, arabic: arabic),
        themeMode: switch (app.themeChoice) {
          'light' => ThemeMode.light,
          'dark' => ThemeMode.dark,
          _ => ThemeMode.system,
        },
        locale: Locale(arabic ? 'ar' : 'en'),
        supportedLocales: const [Locale('en'), Locale('ar')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: home ?? (app.auth.signedIn ? const Shell() : const SignInScreen()),
      ),
    ),
  );
}
