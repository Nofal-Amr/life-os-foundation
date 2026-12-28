import 'package:lifeos/core/app_model.dart';
import 'package:lifeos/core/row.dart';
import 'package:lifeos/ui/capture_sheet.dart';
import 'package:lifeos/ui/screens/calendar.dart';
import 'package:lifeos/ui/screens/habits.dart';
import 'package:lifeos/ui/screens/money.dart';
import 'package:lifeos/ui/screens/more.dart';
import 'package:lifeos/ui/screens/notes.dart';
import 'package:lifeos/ui/screens/projects.dart';
import 'package:lifeos/ui/screens/reminders.dart';
import 'package:lifeos/ui/screens/review.dart';
import 'package:lifeos/ui/screens/sign_in.dart';
import 'package:lifeos/ui/screens/spirit.dart';
import 'package:lifeos/ui/screens/task_editor.dart';
import 'package:lifeos/ui/shell.dart';
import 'package:lifeos/ui/widgets.dart';
import 'package:material_ui/material_ui.dart';

String _first(AppModel app, String table) => app.store.all(table).first.id;

/// A form the way it's shown in the app: in the sheet, over an empty page.
Widget _sheet(Widget form) => Scaffold(
  body: Builder(
    builder: (context) {
      WidgetsBinding.instance.addPostFrameCallback((_) => openSheet<void>(context, form));
      return const SizedBox();
    },
  ),
);

/// Every page and form, by name.
final everyScreen = <String, Widget Function(AppModel)>{
  'today': (_) => const Shell(),
  'tasks': (_) => const Shell(tab: 1),
  'calendar': (_) => const Shell(tab: 2),
  'more': (_) => const Shell(tab: 3),
  'spirit': (_) => const SpiritScreen(),
  'money': (_) => const MoneyScreen(),
  'notes': (_) => const NotesScreen(),
  'capture': (_) =>
      _sheet(const CaptureSheet(text: 'أذاكر بعد العصر، جيم بكره الساعة 7، 120 غدا، كلم ماما')),
  'habits': (_) => const Scaffold(body: SafeArea(child: HabitsScreen())),
  'project': (app) => ProjectScreen(_first(app, 'projects')),
  'reminders': (_) => const RemindersScreen(),
  'review': (_) => const ReviewScreen(),
  'settings': (_) => const SettingsScreen(),
  'sign in': (_) => const SignInScreen(),
  'azkar': (_) => const AzkarScreen('morning', 'Azkar'),
  'tasbih': (_) => const TasbihScreen(),
  'note': (app) => NoteScreen(id: _first(app, 'notes')),
  'new note': (_) => const NoteScreen(),
  'task form': (app) => _sheet(TaskEditor(_first(app, 'tasks'))),
  'habit form': (_) => _sheet(const HabitForm()),
  'project form': (_) => _sheet(const ProjectForm()),
  'event form': (_) => _sheet(const EventForm()),
  'reminder form': (_) => _sheet(const ReminderForm()),
  'money form': (_) => _sheet(const TransactionForm()),
  'account form': (_) => _sheet(const AccountForm()),
  'payday form': (_) => _sheet(const PaydayForm()),
  'bill form': (_) => _sheet(const BillForm()),
  'prayer form': (_) => _sheet(const PrayerSettingsForm()),
};
