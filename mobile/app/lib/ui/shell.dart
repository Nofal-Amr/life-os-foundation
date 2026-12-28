import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../core/app_model.dart';
import '../core/strings.dart';
import 'capture_sheet.dart';
import 'screens/calendar.dart';
import 'screens/more.dart';
import 'screens/tasks.dart';
import 'screens/today.dart';
import 'theme.dart';
import 'widgets.dart';

/// The four places, with the way to add something always under the thumb:
/// tap to say it, hold to type it.
class Shell extends StatefulWidget {
  const Shell({super.key, this.tab = 0});
  final int tab;

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> with WidgetsBindingObserver {
  late int _tab = widget.tab;
  Timer? _minute;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // The sun, "in 20 min" and the hour line move with the clock.
    _minute = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _minute?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) context.read<AppModel>().resumed();
  }

  void _add({required bool listen}) {
    HapticFeedback.mediumImpact();
    openSheet<void>(context, CaptureSheet(listen: listen));
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: _tab == 0,
    onPopInvokedWithResult: (popped, _) {
      if (!popped) setState(() => _tab = 0);
    },
    child: Scaffold(
      body: IndexedStack(
        index: _tab,
        // New widgets each minute, so what shows the time is drawn again.
        // ignore: prefer_const_constructors
        children: [TodayScreen(), const TasksScreen(), CalendarScreen(), const MoreScreen()],
      ),
      bottomNavigationBar: _Bar(
        tab: _tab,
        onTab: (i) {
          HapticFeedback.selectionClick();
          setState(() => _tab = i);
        },
        onSpeak: () => _add(listen: true),
        onType: () => _add(listen: false),
      ),
    ),
  );
}

/// Two places, the microphone, two places. It sits in the bar, so it never
/// covers what's on the page.
class _Bar extends StatelessWidget {
  const _Bar({required this.tab, required this.onTab, required this.onSpeak, required this.onType});
  final int tab;
  final ValueChanged<int> onTab;
  final VoidCallback onSpeak, onType;

  @override
  Widget build(BuildContext context) {
    Widget item(int i, IconData icon, IconData selected, String label) {
      final on = i == tab;
      final color = on ? context.scheme.primary : context.life.muted;
      return Expanded(
        child: Semantics(
          button: true,
          selected: on,
          label: label,
          excludeSemantics: true,
          child: InkResponse(
            onTap: () => onTab(i),
            radius: 44,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(on ? selected : icon, color: color),
                const SizedBox(height: 2),
                Text(
                  label,
                  maxLines: 1,
                  // The bar can't grow, so its labels stop growing first.
                  textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.2),
                  style: context.type.labelSmall!.copyWith(color: color),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Material(
      color: context.scheme.surfaceContainerLowest,
      shape: Border(top: BorderSide(color: context.life.line)),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 76,
          child: Row(
            children: [
              item(0, Icons.wb_twilight_rounded, Icons.wb_twilight_rounded, t('Today', 'النهارده')),
              item(
                1,
                Icons.check_circle_outline_rounded,
                Icons.check_circle_rounded,
                t('Tasks', 'المهام'),
              ),
              Semantics(
                button: true,
                label: t('Add by speaking. Hold to type.', 'ضيف بالكلام. دوس مطوّل عشان تكتب.'),
                onTap: onSpeak,
                onLongPress: onType,
                excludeSemantics: true,
                child: Material(
                  color: context.scheme.primary,
                  shape: const CircleBorder(),
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: onSpeak,
                    onLongPress: onType,
                    child: SizedBox.square(
                      dimension: 60,
                      child: Icon(Icons.mic_rounded, size: 28, color: context.scheme.onPrimary),
                    ),
                  ),
                ),
              ),
              item(
                2,
                Icons.calendar_today_outlined,
                Icons.calendar_today_rounded,
                t('Calendar', 'الكالندر'),
              ),
              item(3, Icons.menu_rounded, Icons.menu_rounded, t('More', 'المزيد')),
            ],
          ),
        ),
      ),
    );
  }
}
