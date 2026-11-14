import 'package:flutter/material.dart';

import 'brand_colors.dart';

/// Fonts and text styles for the Aurora design.
class AppText {
  AppText._();

  static const display = 'Sora';
  static const body = 'DMSans';

  /// Headings (Sora).
  static TextStyle heading(double size, {FontWeight weight = FontWeight.w800, Color color = BrandColors.navy}) =>
      TextStyle(
        fontFamily: display,
        fontSize: size,
        fontWeight: weight,
        color: color,
        letterSpacing: -size * 0.025,
        height: 1.15,
      );

  /// Small all-caps label above titles, e.g. "SATURDAY · 7 NOV".
  static TextStyle eyebrow({Color color = BrandColors.textMuted}) => TextStyle(
        fontFamily: body,
        fontSize: 11.5,
        fontWeight: FontWeight.w700,
        letterSpacing: 1.1,
        color: color,
      );

  static TextStyle text(double size, {FontWeight weight = FontWeight.w400, Color color = BrandColors.navy, double? height}) =>
      TextStyle(fontFamily: body, fontSize: size, fontWeight: weight, color: color, height: height);

  static TextStyle muted(double size, {FontWeight weight = FontWeight.w500}) =>
      text(size, weight: weight, color: BrandColors.textMuted);
}

class AppTheme {
  AppTheme._();

  static ThemeData light() {
    final scheme = ColorScheme.fromSeed(
      seedColor: BrandColors.blue,
      primary: BrandColors.blue,
      onPrimary: BrandColors.onAccent,
      surface: BrandColors.surface,
      onSurface: BrandColors.navy,
      error: BrandColors.danger,
    );
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      fontFamily: AppText.body,
      scaffoldBackgroundColor: BrandColors.chatBackground,
      splashFactory: InkSparkle.splashFactory,
      progressIndicatorTheme: const ProgressIndicatorThemeData(color: BrandColors.blue),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: BrandColors.navy,
        contentTextStyle: AppText.text(14, color: BrandColors.onAccent, weight: FontWeight.w500),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? BrandColors.onAccent : BrandColors.hint,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? BrandColors.blue : BrandColors.grey,
        ),
        trackOutlineColor: const WidgetStatePropertyAll(BrandColors.transparent),
      ),
      checkboxTheme: CheckboxThemeData(
        fillColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? BrandColors.blue : BrandColors.surface,
        ),
        checkColor: const WidgetStatePropertyAll(BrandColors.onAccent),
        side: const BorderSide(color: BrandColors.chatInputBorder, width: 1.5),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
      ),
      textSelectionTheme: const TextSelectionThemeData(
        cursorColor: BrandColors.blue,
        selectionColor: BrandColors.blueSoft,
        selectionHandleColor: BrandColors.blue,
      ),
    );
  }
}
