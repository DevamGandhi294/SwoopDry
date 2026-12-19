import 'package:material_ui/material_ui.dart';

import 'colors.dart';

/// Same palette and font as the Android app, sized for a desktop panel
/// (buttons are not full width, tighter inputs).
ThemeData buildAdminTheme() {
  const radius = 12.0;
  final base = ThemeData(
    useMaterial3: true,
    fontFamily: 'Manrope',
    colorScheme: ColorScheme.fromSeed(
      seedColor: SdColors.teal,
      primary: SdColors.teal,
      secondary: SdColors.aqua,
      surface: Colors.white,
    ),
    scaffoldBackgroundColor: SdColors.bg,
  );

  OutlineInputBorder border(Color c, [double w = 1]) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(radius),
        borderSide: BorderSide(color: c, width: w),
      );

  const btnText = TextStyle(fontFamily: 'Manrope', fontSize: 14, fontWeight: FontWeight.w700);
  final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(radius));

  return base.copyWith(
    textTheme: base.textTheme.apply(bodyColor: SdColors.text, displayColor: SdColors.night),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      hintStyle: const TextStyle(color: SdColors.faint),
      labelStyle: const TextStyle(color: SdColors.muted),
      border: border(SdColors.border),
      enabledBorder: border(SdColors.border),
      focusedBorder: border(SdColors.teal, 1.5),
      errorBorder: border(SdColors.danger),
      focusedErrorBorder: border(SdColors.danger, 1.5),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: SdColors.teal,
        foregroundColor: Colors.white,
        disabledBackgroundColor: SdColors.teal.withValues(alpha: 0.35),
        disabledForegroundColor: Colors.white,
        minimumSize: const Size(0, 44),
        padding: const EdgeInsets.symmetric(horizontal: 18),
        textStyle: btnText,
        shape: shape,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: SdColors.teal,
        minimumSize: const Size(0, 44),
        padding: const EdgeInsets.symmetric(horizontal: 16),
        side: const BorderSide(color: SdColors.border, width: 1.2),
        textStyle: btnText,
        shape: shape,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(foregroundColor: SdColors.teal, textStyle: btnText),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.all(Colors.white),
      trackColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? SdColors.teal : SdColors.border,
      ),
      trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
    ),
    dividerTheme: const DividerThemeData(color: SdColors.border, space: 1),
    snackBarTheme: const SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: SdColors.night,
      width: 420,
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
    ),
  );
}
