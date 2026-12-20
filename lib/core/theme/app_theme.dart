import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// 4-point grid spacing tokens used consistently across margins, paddings, and gutters.
class AppSpace {
  AppSpace._();

  static const double xxs = 4;
  static const double xs = 8;
  static const double sm = 12;
  static const double md = 16;
  static const double lg = 20;
  static const double xl = 24;
  static const double xxl = 32;
}

/// Nested corner radii calibrated for clean modern hierarchy.
/// Inputs 12px, cards 16px, dialogs/sheets 20–24px, buttons/chips/tags pill (999px).
class AppRadius {
  AppRadius._();

  static const double xs = 8;
  static const double sm = 12;
  static const double md = 16;
  static const double lg = 20;
  static const double xl = 24;
  static const double pill = 999;
}

/// Clean minimalist Light UI palette inspired by calm organic wellness UIs:
/// Pure white cards, whisper-gray canvas, fresh leaf-green & soft lavender accents,
/// obsidian ink CTAs, and fully rounded pill controls.
class AppTheme {
  AppTheme._();

  static const Color canvas = Color(0xFFFAFBF9);
  static const Color surface = Color(0xFFFFFFFF);
  static const Color surfaceMuted = Color(0xFFF3F4F1);
  static const Color border = Color(0xFFE8EAE5);
  static const Color borderStrong = Color(0xFFD1D5CE);

  // Obsidian ink as primary CTA/active ink for crisp contrast on airy light UI
  static const Color primary = Color(0xFF18181B);
  static const Color primaryDark = Color(0xFF09090B);
  static const Color primarySoft = Color(0xFFF3F4F1);

  // Fresh leaf/olive green signature accent (gauges, active bars, positive metrics)
  static const Color lime = Color(0xFF72A81A);
  static const Color limeSoft = Color(0xFFEBF4D3);

  // Soft pastel lavender secondary accent
  static const Color indigo = Color(0xFF6E4FD6);
  static const Color indigoSoft = Color(0xFFF1ECFB);

  static const Color emerald = Color(0xFF6BA216);
  static const Color emeraldSoft = Color(0xFFEBF4D3);

  static const Color textPrimary = Color(0xFF18181B);
  static const Color textSecondary = Color(0xFF52525B);
  static const Color textMuted = Color(0xFF71717A);
  static const Color danger = Color(0xFFDC2626);
  static const Color dangerSoft = Color(0xFFFEE2E2);
  static const Color warning = Color(0xFFD97706);
  static const Color warningSoft = Color(0xFFFEF3C7);

  static const List<BoxShadow> cardShadow = [
    BoxShadow(
      color: Color(0x0618181B),
      blurRadius: 14,
      offset: Offset(0, 4),
    ),
  ];

  static const List<BoxShadow> heroShadow = [
    BoxShadow(
      color: Color(0x1418181B),
      blurRadius: 16,
      offset: Offset(0, 6),
    ),
  ];

  static BoxDecoration cardDecoration({
    Color color = surface,
    Color borderColor = border,
    double radius = AppRadius.lg,
    bool elevated = true,
  }) {
    return BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(color: borderColor, width: 1),
      boxShadow: elevated ? cardShadow : null,
    );
  }

  static const Duration fastDuration = Duration(milliseconds: 140);
  static const Duration midDuration = Duration(milliseconds: 200);
  static const Curve easeCurve = Cubic(0.22, 1.0, 0.36, 1.0);

  /// Helper style for numeric scores, ranks, PINs, and counts using tabular figures.
  static TextStyle tabular(TextStyle? base) {
    return (base ?? const TextStyle()).copyWith(
      fontFeatures: const [FontFeature.tabularFigures()],
    );
  }

  static ThemeData light() {
    final baseScheme = ColorScheme.fromSeed(
      seedColor: lime,
      brightness: Brightness.light,
      surface: surface,
      primary: primary,
      secondary: lime,
      error: danger,
    ).copyWith(
      surface: surface,
      surfaceContainerLowest: surface,
      surfaceContainerLow: const Color(0xFFFCFCFA),
      surfaceContainer: surfaceMuted,
      surfaceContainerHigh: const Color(0xFFECEEE9),
      surfaceContainerHighest: const Color(0xFFE4E7E0),
      primaryContainer: limeSoft,
      onPrimaryContainer: const Color(0xFF2B4109),
      secondaryContainer: limeSoft,
      onSecondaryContainer: const Color(0xFF2B4109),
      errorContainer: dangerSoft,
      onErrorContainer: const Color(0xFF991B1B),
      tertiaryContainer: warningSoft,
      onTertiaryContainer: const Color(0xFF92400E),
      outline: borderStrong,
      outlineVariant: border,
      onSurface: textPrimary,
      onSurfaceVariant: textSecondary,
    );

    const pillShape = StadiumBorder();
    const buttonPadding = EdgeInsets.symmetric(
      horizontal: 18,
      vertical: 12,
    );

    return ThemeData(
      useMaterial3: true,
      fontFamily: 'ValanceSans',
      colorScheme: baseScheme,
      scaffoldBackgroundColor: canvas,
      splashFactory: InkRipple.splashFactory,
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: FadeForwardsPageTransitionsBuilder(),
          TargetPlatform.iOS: FadeForwardsPageTransitionsBuilder(),
          TargetPlatform.macOS: FadeForwardsPageTransitionsBuilder(),
          TargetPlatform.windows: FadeForwardsPageTransitionsBuilder(),
          TargetPlatform.linux: FadeForwardsPageTransitionsBuilder(),
        },
      ),
      actionIconTheme: ActionIconThemeData(
        backButtonIconBuilder: (context) {
          final isLightOnDark = IconTheme.of(context).color == Colors.white;
          if (isLightOnDark) {
            return Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.12),
                shape: BoxShape.circle,
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.22),
                ),
              ),
              child: const Icon(
                LucideIcons.chevronLeft,
                size: 19,
                color: Colors.white,
              ),
            );
          }
          return Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: surface,
              shape: BoxShape.circle,
              border: Border.all(color: border),
            ),
            child: const Icon(
              LucideIcons.chevronLeft,
              size: 19,
              color: textPrimary,
            ),
          );
        },
      ),
      iconTheme: const IconThemeData(
        size: 18,
        color: textSecondary,
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          shape: const CircleBorder(),
        ),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: canvas,
        foregroundColor: textPrimary,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleSpacing: AppSpace.md,
        titleTextStyle: TextStyle(
          fontFamily: 'ValanceSans',
          fontSize: 20,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.4,
          color: textPrimary,
        ),
        iconTheme: IconThemeData(
          size: 20,
          color: textPrimary,
        ),
      ),
      cardTheme: CardThemeData(
        color: surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.lg),
          side: const BorderSide(color: border, width: 1),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        elevation: 6,
        shadowColor: const Color(0x1418181B),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.xl),
          side: const BorderSide(color: border, width: 1),
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        elevation: 8,
        shadowColor: Color(0x1418181B),
        showDragHandle: true,
        dragHandleColor: borderStrong,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(AppRadius.xl),
          ),
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: surface,
        surfaceTintColor: Colors.transparent,
        elevation: 6,
        shadowColor: const Color(0x1418181B),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          side: const BorderSide(color: border, width: 1),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: textPrimary,
        elevation: 2,
        contentTextStyle: const TextStyle(
          fontFamily: 'ValanceSans',
          color: Colors.white,
          fontSize: 13.5,
          fontWeight: FontWeight.w500,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
        ),
      ),
      dividerTheme: const DividerThemeData(
        color: border,
        thickness: 1,
        space: 1,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surface,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 13,
        ),
        hintStyle: const TextStyle(
          color: textMuted,
          fontSize: 14,
          fontWeight: FontWeight.w400,
        ),
        labelStyle: const TextStyle(
          color: textSecondary,
          fontSize: 13.5,
          fontWeight: FontWeight.w500,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          borderSide: const BorderSide(color: border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          borderSide: const BorderSide(color: border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          borderSide: const BorderSide(color: lime, width: 1.6),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          borderSide: const BorderSide(color: danger),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          borderSide: const BorderSide(color: danger, width: 1.6),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          shape: pillShape,
          padding: buttonPadding,
          minimumSize: const Size(0, 46),
          elevation: 0,
          backgroundColor: primary,
          foregroundColor: Colors.white,
          textStyle: const TextStyle(
            fontFamily: 'ValanceSans',
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          shape: pillShape,
          padding: buttonPadding,
          minimumSize: const Size(0, 46),
          side: const BorderSide(color: border, width: 1),
          foregroundColor: textPrimary,
          backgroundColor: surface,
          textStyle: const TextStyle(
            fontFamily: 'ValanceSans',
            fontSize: 14,
            fontWeight: FontWeight.w500,
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          shape: pillShape,
          padding: const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: 10,
          ),
          foregroundColor: textPrimary,
          textStyle: const TextStyle(
            fontFamily: 'ValanceSans',
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      chipTheme: ChipThemeData(
        shape: pillShape,
        side: const BorderSide(color: border),
        backgroundColor: surface,
        selectedColor: limeSoft,
        checkmarkColor: const Color(0xFF3F6212),
        labelStyle: const TextStyle(
          fontFamily: 'ValanceSans',
          fontSize: 12.5,
          fontWeight: FontWeight.w500,
          color: textPrimary,
        ),
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpace.sm,
          vertical: AppSpace.xxs,
        ),
      ),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        shape: pillShape,
        elevation: 3,
        highlightElevation: 5,
        backgroundColor: primary,
        foregroundColor: Colors.white,
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return Colors.white;
          return textMuted;
        }),
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return lime;
          return surfaceMuted;
        }),
        trackOutlineColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return Colors.transparent;
          return borderStrong;
        }),
      ),
      checkboxTheme: CheckboxThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
        side: const BorderSide(color: borderStrong, width: 1.5),
      ),
      listTileTheme: const ListTileThemeData(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(AppRadius.sm)),
        ),
      ),
      tabBarTheme: const TabBarThemeData(
        labelColor: textPrimary,
        unselectedLabelColor: textMuted,
        indicatorColor: lime,
        dividerColor: border,
        labelStyle: TextStyle(
          fontFamily: 'ValanceSans',
          fontSize: 13.5,
          fontWeight: FontWeight.w600,
        ),
        unselectedLabelStyle: TextStyle(
          fontFamily: 'ValanceSans',
          fontSize: 13.5,
          fontWeight: FontWeight.w500,
        ),
      ),
      textTheme: const TextTheme(
        headlineMedium: TextStyle(
          fontSize: 25,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.6,
          color: textPrimary,
        ),
        headlineSmall: TextStyle(
          fontSize: 20,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.35,
          color: textPrimary,
        ),
        titleLarge: TextStyle(
          fontSize: 17,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.2,
          color: textPrimary,
        ),
        titleMedium: TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w600,
          color: textPrimary,
        ),
        bodyLarge: TextStyle(
          fontSize: 15,
          height: 1.45,
          color: textPrimary,
        ),
        bodyMedium: TextStyle(
          fontSize: 14,
          height: 1.45,
          color: textPrimary,
        ),
        bodySmall: TextStyle(
          fontSize: 12.5,
          height: 1.35,
          color: textSecondary,
        ),
        labelSmall: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w500,
          color: textMuted,
        ),
      ),
    );
  }
}
