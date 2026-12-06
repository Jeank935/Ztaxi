import 'package:flutter/material.dart';

/// Ztaxi colours: a night palette that continues the dark map, with taxi
/// yellow kept for the main action of each screen.
abstract final class ZColors {
  /// Background of the map style, also behind it while it loads.
  static const map = Color(0xff1f252c);

  /// Screens and the sheet under the map.
  static const night = Color(0xff11161b);

  /// Cards on a sheet.
  static const raised = Color(0xff1a2128);

  /// Text fields.
  static const field = Color(0xff161c22);

  /// Borders and dividers.
  static const line = Color(0xff2a333d);

  static const ink = Color(0xfff2f4f3);
  static const muted = Color(0xff9aa6b2);

  /// The main action, and taxis.
  static const taxi = Color(0xffffc72c);
  static const onTaxi = Color(0xff14110a);

  /// Pickup, connected, done.
  static const go = Color(0xff34c77b);

  static const destination = Color(0xffff8a5b);
  static const danger = Color(0xffff7a6e);

  /// Controls floating over the map.
  static const glass = Color(0xf011161b);
}

const _disabledFill = Color(0xff262d35);
const _disabledText = Color(0xff7d8792);
const _hint = Color(0xff7f8b97);

ThemeData buildZtaxiTheme() {
  const scheme = ColorScheme(
    brightness: Brightness.dark,
    primary: ZColors.taxi,
    onPrimary: ZColors.onTaxi,
    primaryContainer: Color(0xff3a3014),
    onPrimaryContainer: Color(0xffffe08a),
    secondary: ZColors.go,
    onSecondary: Color(0xff04210f),
    secondaryContainer: Color(0xff15372a),
    onSecondaryContainer: Color(0xffa8f0c8),
    tertiary: ZColors.destination,
    onTertiary: Color(0xff2a0e03),
    error: ZColors.danger,
    onError: Color(0xff2b0703),
    errorContainer: Color(0xff4a1c18),
    onErrorContainer: Color(0xffffd9d4),
    surface: ZColors.night,
    onSurface: ZColors.ink,
    onSurfaceVariant: ZColors.muted,
    surfaceContainerLowest: Color(0xff0c1014),
    surfaceContainerLow: ZColors.field,
    surfaceContainer: ZColors.raised,
    surfaceContainerHigh: Color(0xff212932),
    surfaceContainerHighest: Color(0xff28313b),
    outline: Color(0xff4a5664),
    outlineVariant: ZColors.line,
    inverseSurface: ZColors.ink,
    onInverseSurface: ZColors.night,
    inversePrimary: Color(0xff7a5d00),
    shadow: Colors.black,
    scrim: Colors.black,
  );
  final base = ThemeData(useMaterial3: true, colorScheme: scheme);
  final text = base.textTheme.apply(
    bodyColor: ZColors.ink,
    displayColor: ZColors.ink,
  );
  final rounded = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(18),
  );
  OutlineInputBorder border(Color color, [double width = 1]) =>
      OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: color, width: width),
      );
  return base.copyWith(
    scaffoldBackgroundColor: ZColors.night,
    textTheme: text.copyWith(
      headlineMedium: text.headlineMedium?.copyWith(
        fontWeight: FontWeight.w900,
        letterSpacing: -0.6,
      ),
      headlineSmall: text.headlineSmall?.copyWith(
        fontWeight: FontWeight.w900,
        letterSpacing: -0.5,
      ),
      titleLarge: text.titleLarge?.copyWith(fontWeight: FontWeight.w800),
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: ZColors.night,
      foregroundColor: ZColors.ink,
      elevation: 0,
      scrolledUnderElevation: 0,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: ZColors.taxi,
        foregroundColor: ZColors.onTaxi,
        disabledBackgroundColor: _disabledFill,
        disabledForegroundColor: _disabledText,
        minimumSize: const Size(48, 56),
        textStyle: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
        shape: rounded,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: ZColors.ink,
        disabledForegroundColor: _disabledText,
        minimumSize: const Size(48, 52),
        side: const BorderSide(color: ZColors.line, width: 1.5),
        textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        shape: rounded,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: ZColors.taxi,
        disabledForegroundColor: _disabledText,
        minimumSize: const Size(48, 48),
        textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
        shape: rounded,
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: ZColors.field,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      border: border(ZColors.line),
      enabledBorder: border(ZColors.line),
      focusedBorder: border(ZColors.taxi, 1.6),
      errorBorder: border(ZColors.danger),
      focusedErrorBorder: border(ZColors.danger, 1.6),
      labelStyle: const TextStyle(color: ZColors.muted),
      floatingLabelStyle: const TextStyle(color: ZColors.taxi),
      hintStyle: const TextStyle(color: _hint),
      helperStyle: const TextStyle(color: ZColors.muted),
      counterStyle: const TextStyle(color: ZColors.muted),
      errorStyle: const TextStyle(color: ZColors.danger),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: const Color(0xff28313b),
      contentTextStyle: const TextStyle(color: ZColors.ink, fontSize: 15),
      actionTextColor: ZColors.taxi,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: ZColors.raised,
      textStyle: const TextStyle(color: ZColors.ink, fontSize: 15),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: ZColors.line),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: ZColors.raised,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: ZColors.night,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
    ),
    dividerTheme: const DividerThemeData(color: ZColors.line, thickness: 1),
    progressIndicatorTheme: const ProgressIndicatorThemeData(
      color: ZColors.taxi,
      linearTrackColor: ZColors.line,
    ),
    listTileTheme: const ListTileThemeData(iconColor: ZColors.muted),
  );
}
