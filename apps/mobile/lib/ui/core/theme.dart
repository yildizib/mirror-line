import 'package:flutter/material.dart';

/// Shared spacing scale so paddings/gaps stay consistent across screens.
abstract class AppSpacing {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 16;
  static const double lg = 24;
  static const double xl = 32;
}

/// Shared corner-radius scale.
abstract class AppRadius {
  static const double sm = 12;
  static const double md = 16;
  static const double lg = 24;
  static const double pill = 999;
}

const _seedColor = Color(0xFF27765B);

/// Success/warning roles Material's ColorScheme doesn't provide out of the
/// box, kept as a proper ThemeExtension so they stay theme-aware (correct
/// in both light and dark mode) instead of scattered hard-coded
/// Colors.green/orange calls throughout the widget tree.
@immutable
class AppStatusColors extends ThemeExtension<AppStatusColors> {
  final Color success;
  final Color onSuccess;
  final Color successContainer;
  final Color onSuccessContainer;
  final Color warning;
  final Color onWarning;
  final Color warningContainer;
  final Color onWarningContainer;

  const AppStatusColors({
    required this.success,
    required this.onSuccess,
    required this.successContainer,
    required this.onSuccessContainer,
    required this.warning,
    required this.onWarning,
    required this.warningContainer,
    required this.onWarningContainer,
  });

  static const light = AppStatusColors(
    success: Color(0xFF216A45),
    onSuccess: Colors.white,
    successContainer: Color(0xFFE4F4EA),
    onSuccessContainer: Color(0xFF216A45),
    warning: Color(0xFF8A5A12),
    onWarning: Colors.white,
    warningContainer: Color(0xFFFFF1D6),
    onWarningContainer: Color(0xFF8A5A12),
  );

  static const dark = AppStatusColors(
    success: Color(0xFF7BDB7F),
    onSuccess: Color(0xFF0B3B0F),
    successContainer: Color(0xFF1E4A22),
    onSuccessContainer: Color(0xFFC8F5C9),
    warning: Color(0xFFFFB868),
    onWarning: Color(0xFF4A2800),
    warningContainer: Color(0xFF5C3600),
    onWarningContainer: Color(0xFFFFDDB0),
  );

  @override
  AppStatusColors copyWith({
    Color? success,
    Color? onSuccess,
    Color? successContainer,
    Color? onSuccessContainer,
    Color? warning,
    Color? onWarning,
    Color? warningContainer,
    Color? onWarningContainer,
  }) {
    return AppStatusColors(
      success: success ?? this.success,
      onSuccess: onSuccess ?? this.onSuccess,
      successContainer: successContainer ?? this.successContainer,
      onSuccessContainer: onSuccessContainer ?? this.onSuccessContainer,
      warning: warning ?? this.warning,
      onWarning: onWarning ?? this.onWarning,
      warningContainer: warningContainer ?? this.warningContainer,
      onWarningContainer: onWarningContainer ?? this.onWarningContainer,
    );
  }

  @override
  AppStatusColors lerp(ThemeExtension<AppStatusColors>? other, double t) {
    if (other is! AppStatusColors) return this;
    return AppStatusColors(
      success: Color.lerp(success, other.success, t)!,
      onSuccess: Color.lerp(onSuccess, other.onSuccess, t)!,
      successContainer: Color.lerp(
        successContainer,
        other.successContainer,
        t,
      )!,
      onSuccessContainer: Color.lerp(
        onSuccessContainer,
        other.onSuccessContainer,
        t,
      )!,
      warning: Color.lerp(warning, other.warning, t)!,
      onWarning: Color.lerp(onWarning, other.onWarning, t)!,
      warningContainer: Color.lerp(
        warningContainer,
        other.warningContainer,
        t,
      )!,
      onWarningContainer: Color.lerp(
        onWarningContainer,
        other.onWarningContainer,
        t,
      )!,
    );
  }
}

extension AppThemeX on ThemeData {
  AppStatusColors get status =>
      extension<AppStatusColors>() ?? AppStatusColors.light;
}

ThemeData buildMirrorLineTheme(Brightness brightness) {
  final isDark = brightness == Brightness.dark;
  final generatedScheme = ColorScheme.fromSeed(
    seedColor: _seedColor,
    brightness: brightness,
  );
  final colorScheme = isDark
      ? generatedScheme
      : generatedScheme.copyWith(
          primary: const Color(0xFF27765B),
          onPrimary: Colors.white,
          primaryContainer: const Color(0xFFE5F2EC),
          onPrimaryContainer: const Color(0xFF1C2522),
          surface: Colors.white,
          onSurface: const Color(0xFF1C2522),
          onSurfaceVariant: const Color(0xFF56615C),
          outlineVariant: const Color(0xFFE4E9E6),
          error: const Color(0xFFA33A35),
          errorContainer: const Color(0xFFFCE9E7),
          onErrorContainer: const Color(0xFFA33A35),
        );

  // These boundaries must remain visible against both the filled surface and
  // the surrounding scaffold, unlike the decorative outlineVariant color.
  final controlOutline = colorScheme.onSurfaceVariant;
  final focusOutline = colorScheme.primary;
  final buttonFocusSide = WidgetStateProperty.resolveWith<BorderSide?>((
    states,
  ) {
    if (states.contains(WidgetState.disabled)) return null;
    if (states.contains(WidgetState.focused)) {
      return BorderSide(color: colorScheme.onSurface, width: 2);
    }
    return null;
  });

  return ThemeData(
    useMaterial3: true,
    fontFamily: 'Geist',
    textTheme: const TextTheme(
      bodyMedium: TextStyle(fontSize: 15, height: 1.47),
      bodySmall: TextStyle(fontSize: 14, height: 1.43),
      labelSmall: TextStyle(fontSize: 14),
      labelMedium: TextStyle(fontSize: 14),
      labelLarge: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
    ),
    brightness: brightness,
    colorScheme: colorScheme,
    scaffoldBackgroundColor: isDark
        ? const Color(0xFF17201D)
        : const Color(0xFFF8FAF9),
    extensions: [isDark ? AppStatusColors.dark : AppStatusColors.light],
    appBarTheme: AppBarTheme(
      backgroundColor: colorScheme.surface,
      foregroundColor: colorScheme.onSurface,
      elevation: 0,
      scrolledUnderElevation: 2,
      centerTitle: false,
      titleTextStyle: TextStyle(
        fontSize: 20,
        fontWeight: FontWeight.w700,
        color: colorScheme.onSurface,
        letterSpacing: -0.2,
      ),
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      color: colorScheme.surfaceContainerHigh,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: colorScheme.surfaceContainer,
      elevation: 0,
      height: 68,
      indicatorColor: colorScheme.primaryContainer,
      labelTextStyle: WidgetStateProperty.resolveWith((states) {
        final selected = states.contains(WidgetState.selected);
        return TextStyle(
          fontSize: 14,
          fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          color: selected
              ? colorScheme.onSurface
              : colorScheme.onSurfaceVariant,
        );
      }),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.sm),
        ),
        minimumSize: const Size.fromHeight(52),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        textStyle: const TextStyle(fontWeight: FontWeight.w600),
      ).copyWith(side: buttonFocusSide),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style:
          OutlinedButton.styleFrom(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadius.sm),
            ),
            minimumSize: const Size.fromHeight(52),
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
            textStyle: const TextStyle(fontWeight: FontWeight.w600),
          ).copyWith(
            side: WidgetStateProperty.resolveWith<BorderSide?>((states) {
              if (states.contains(WidgetState.disabled)) return null;
              if (states.contains(WidgetState.focused)) {
                return BorderSide(color: colorScheme.onSurface, width: 2);
              }
              return BorderSide(color: controlOutline);
            }),
          ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.sm),
        ),
        textStyle: const TextStyle(fontWeight: FontWeight.w600),
      ).copyWith(side: buttonFocusSide),
    ),
    listTileTheme: ListTileThemeData(
      iconColor: colorScheme.onSurfaceVariant,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.sm),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: colorScheme.surface,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadius.sm),
        borderSide: BorderSide(color: controlOutline),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadius.sm),
        borderSide: BorderSide(color: controlOutline),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadius.sm),
        borderSide: BorderSide(color: focusOutline, width: 2),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: colorScheme.surfaceContainerHigh,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.lg),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.sm),
      ),
    ),
    dividerTheme: DividerThemeData(
      color: colorScheme.outlineVariant.withValues(alpha: 0.5),
    ),
  );
}
