import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// The website's own colours (src/styles.css): a crisp blue by day, cyan on
/// near-black by night. Colour marks what something belongs to, never whether
/// it's good or bad.
class LifeColors extends ThemeExtension<LifeColors> {
  const LifeColors({required this.entity, required this.muted, required this.line, required this.sky});

  final Map<String, Color> entity;

  /// Second-line text.
  final Color muted;
  final Color line;

  /// The colours of the sky behind Today, from night to night.
  final List<Color> sky;

  @override
  LifeColors copyWith() => this;

  @override
  LifeColors lerp(LifeColors? other, double t) => t < 0.5 || other == null ? this : other;
}

const _light = LifeColors(
  entity: {
    'blue': Color(0xFF1F78C8), 'teal': Color(0xFF13827D), 'green': Color(0xFF2E8A4E),
    'amber': Color(0xFF9A6B14), 'coral': Color(0xFFB9532F), 'rose': Color(0xFFC24A63),
    'violet': Color(0xFF7A55C8), 'slate': Color(0xFF66748A), //
  },
  muted: Color(0xFF5A6880),
  line: Color(0xFFE3E7EE),
  sky: [
    Color(0xFF1B2747), Color(0xFF3C5A8C), Color(0xFF2E86C4), Color(0xFF1F7FBE),
    Color(0xFF3A6FA8), Color(0xFF7A4F7E), Color(0xFF1B2747), //
  ],
);

const _dark = LifeColors(
  entity: {
    'blue': Color(0xFF6AB0F5), 'teal': Color(0xFF4FC9C2), 'green': Color(0xFF6CC98C),
    'amber': Color(0xFFE8B860), 'coral': Color(0xFFF09070), 'rose': Color(0xFFF07A93),
    'violet': Color(0xFFB39AF5), 'slate': Color(0xFF9AA6B8), //
  },
  muted: Color(0xFF9CA8BA),
  line: Color(0xFF262B35),
  sky: [
    Color(0xFF11182B), Color(0xFF263B5E), Color(0xFF1B5577), Color(0xFF175270),
    Color(0xFF254A70), Color(0xFF54385C), Color(0xFF11182B), //
  ],
);

extension LifeThemeContext on BuildContext {
  LifeColors get life => Theme.of(this).extension<LifeColors>()!;
  ColorScheme get scheme => Theme.of(this).colorScheme;
  TextTheme get type => Theme.of(this).textTheme;

  /// A project, habit or category colour. The website also stores "chart-1"…"chart-5".
  Color entity(String? name) => switch (name) {
    'chart-1' => life.entity['blue']!,
    'chart-2' => life.entity['teal']!,
    'chart-3' => life.entity['violet']!,
    'chart-4' => life.entity['amber']!,
    'chart-5' => life.entity['rose']!,
    _ => life.entity[name] ?? life.entity['slate']!,
  };
}

ThemeData lifeTheme(Brightness brightness, {required bool arabic}) {
  final dark = brightness == Brightness.dark;
  final life = dark ? _dark : _light;
  final scheme =
      ColorScheme.fromSeed(
        seedColor: dark ? const Color(0xFF3CC6C4) : const Color(0xFF0284C7),
        brightness: brightness,
      ).copyWith(
        primary: dark ? const Color(0xFF3CC6C4) : const Color(0xFF0273AE),
        onPrimary: dark ? const Color(0xFF0E1014) : Colors.white,
        primaryContainer: dark ? const Color(0xFF173A3D) : const Color(0xFFE0EFF8),
        onPrimaryContainer: dark ? const Color(0xFFBFF0EE) : const Color(0xFF0B4F78),
        secondaryContainer: dark ? const Color(0xFF173A3D) : const Color(0xFFE0EFF8),
        onSecondaryContainer: dark ? const Color(0xFFBFF0EE) : const Color(0xFF0B4F78),
        surface: dark ? const Color(0xFF0E1014) : const Color(0xFFF6F8FB),
        onSurface: dark ? const Color(0xFFF1F4F8) : const Color(0xFF141B2D),
        onSurfaceVariant: life.muted,
        surfaceContainerLowest: dark ? const Color(0xFF14171D) : Colors.white,
        surfaceContainerLow: dark ? const Color(0xFF171A21) : Colors.white,
        surfaceContainer: dark ? const Color(0xFF191C24) : Colors.white,
        surfaceContainerHigh: dark ? const Color(0xFF20242E) : const Color(0xFFEFF2F7),
        surfaceContainerHighest: dark ? const Color(0xFF282D38) : const Color(0xFFE6EAF1),
        outline: dark ? const Color(0xFF4A5261) : const Color(0xFFAAB4C3),
        outlineVariant: life.line,
      );

  final families = arabic ? ('NotoArabic', ['Hanken']) : ('Hanken', ['NotoArabic']);
  TextStyle style(double size, FontWeight weight, {double height = 1.4, Color? color}) => TextStyle(
    fontFamily: families.$1,
    fontFamilyFallback: families.$2,
    fontSize: size,
    fontWeight: weight,
    // Arabic letters need more room above and below, and never letter spacing.
    height: arabic ? height + 0.15 : height,
    letterSpacing: 0,
    color: color ?? scheme.onSurface,
    fontFeatures: const [FontFeature.tabularFigures()],
  );
  final text = TextTheme(
    displaySmall: style(34, FontWeight.w600, height: 1.15),
    headlineMedium: style(26, FontWeight.w600, height: 1.2),
    headlineSmall: style(22, FontWeight.w600, height: 1.25),
    titleLarge: style(19, FontWeight.w600, height: 1.3),
    titleMedium: style(16, FontWeight.w600),
    titleSmall: style(14, FontWeight.w600),
    bodyLarge: style(16, FontWeight.w400),
    bodyMedium: style(15, FontWeight.w400),
    bodySmall: style(13, FontWeight.w400, color: life.muted),
    labelLarge: style(15, FontWeight.w600),
    labelMedium: style(13, FontWeight.w500),
    labelSmall: style(12, FontWeight.w500, color: life.muted),
  );

  final field = OutlineInputBorder(
    borderRadius: BorderRadius.circular(12),
    borderSide: BorderSide(color: life.line),
  );
  return ThemeData(
    colorScheme: scheme,
    textTheme: text,
    fontFamily: families.$1,
    fontFamilyFallback: families.$2,
    scaffoldBackgroundColor: scheme.surface,
    extensions: [life],
    splashFactory: InkSparkle.splashFactory,
    appBarTheme: AppBarTheme(
      backgroundColor: scheme.surface,
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
      titleTextStyle: text.titleLarge,
      systemOverlayStyle: dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: scheme.surfaceContainerLowest,
      surfaceTintColor: Colors.transparent,
      indicatorColor: scheme.primaryContainer,
      height: 68,
      labelTextStyle: WidgetStateProperty.resolveWith(
        (s) => text.labelSmall!.copyWith(
          color: s.contains(WidgetState.selected) ? scheme.primary : life.muted,
        ),
      ),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: scheme.surfaceContainerLowest,
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
    ),
    dividerTheme: DividerThemeData(color: life.line, thickness: 1, space: 1),
    chipTheme: ChipThemeData(
      backgroundColor: scheme.surfaceContainerHigh,
      selectedColor: scheme.primaryContainer,
      side: BorderSide.none,
      labelStyle: text.labelMedium,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      showCheckmark: false,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(64, 50),
        textStyle: text.labelLarge,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(64, 50),
        textStyle: text.labelLarge,
        side: BorderSide(color: scheme.outline),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    ),
    textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(textStyle: text.labelLarge)),
    inputDecorationTheme: InputDecorationThemeData(
      filled: true,
      fillColor: scheme.surfaceContainerHigh,
      hintStyle: text.bodyLarge!.copyWith(color: life.muted),
      border: field.copyWith(borderSide: BorderSide.none),
      enabledBorder: field.copyWith(borderSide: BorderSide.none),
      focusedBorder: field.copyWith(borderSide: BorderSide(color: scheme.primary, width: 2)),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      contentTextStyle: text.bodyMedium!.copyWith(color: scheme.onInverseSurface),
    ),
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {TargetPlatform.android: PredictiveBackPageTransitionsBuilder()},
    ),
  );
}
