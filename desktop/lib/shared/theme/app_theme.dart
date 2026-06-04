/// Inventroy Design System — Dark Theme
/// Colors: Deep navy background + indigo accent + emerald success
library;

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class AppTheme {
  AppTheme._();

  // ── Palette ───────────────────────────────────────────────────────
  static const Color background   = Color(0xFF0F172A);  // slate-900
  static const Color surface      = Color(0xFF1E293B);  // slate-800
  static const Color surfaceAlt   = Color(0xFF334155);  // slate-700
  static const Color border       = Color(0xFF475569);  // slate-600

  static const Color primary      = Color(0xFF6366F1);  // indigo-500
  static const Color primaryDark  = Color(0xFF4F46E5);  // indigo-600
  static const Color primaryLight = Color(0xFFA5B4FC);  // indigo-300

  static const Color success      = Color(0xFF10B981);  // emerald-500
  static const Color warning      = Color(0xFFF59E0B);  // amber-500
  static const Color error        = Color(0xFFEF4444);  // red-500
  static const Color info         = Color(0xFF3B82F6);  // blue-500

  static const Color textPrimary   = Color(0xFFF8FAFC);  // slate-50
  static const Color textSecondary = Color(0xFF94A3B8);  // slate-400
  static const Color textDisabled  = Color(0xFF475569);  // slate-600

  // ── Theme ─────────────────────────────────────────────────────────
  static ThemeData get dark => ThemeData(
    useMaterial3:    true,
    brightness:      Brightness.dark,
    colorScheme:     _colorScheme,
    textTheme:       _textTheme,
    appBarTheme:     _appBarTheme,
    cardTheme:       _cardTheme,
    inputDecorationTheme: _inputTheme,
    elevatedButtonTheme:  _elevatedButtonTheme,
    outlinedButtonTheme:  _outlinedButtonTheme,
    chipTheme:       _chipTheme,
    dividerTheme:    DividerThemeData(color: border, thickness: 1),
    scaffoldBackgroundColor: background,
    dialogTheme:     DialogThemeData(backgroundColor: surface, surfaceTintColor: Colors.transparent),
    snackBarTheme:   SnackBarThemeData(backgroundColor: surfaceAlt, contentTextStyle: TextStyle(color: textPrimary)),
  );

  static const ColorScheme _colorScheme = ColorScheme(
    brightness:       Brightness.dark,
    primary:          primary,
    onPrimary:        Color(0xFFFFFFFF),
    primaryContainer: primaryDark,
    onPrimaryContainer: primaryLight,
    secondary:        success,
    onSecondary:      Color(0xFFFFFFFF),
    secondaryContainer: Color(0xFF065F46),
    onSecondaryContainer: Color(0xFF6EE7B7),
    surface:          surface,
    onSurface:        textPrimary,
    surfaceContainerHighest: surfaceAlt,
    onSurfaceVariant: textSecondary,
    error:            error,
    onError:          Color(0xFFFFFFFF),
    outline:          border,
    outlineVariant:   surfaceAlt,
    shadow:           Color(0xFF000000),
    scrim:            Color(0xFF000000),
    inverseSurface:   Color(0xFFF1F5F9),
    onInverseSurface: Color(0xFF0F172A),
    inversePrimary:   primaryDark,
  );

  static TextTheme get _textTheme {
    final base = GoogleFonts.interTextTheme();
    return base.copyWith(
      displayLarge:  base.displayLarge?.copyWith(color: textPrimary,   fontWeight: FontWeight.w700),
      displayMedium: base.displayMedium?.copyWith(color: textPrimary,   fontWeight: FontWeight.w700),
      headlineLarge: base.headlineLarge?.copyWith(color: textPrimary,   fontWeight: FontWeight.w700),
      headlineMedium:base.headlineMedium?.copyWith(color: textPrimary,  fontWeight: FontWeight.w600),
      headlineSmall: base.headlineSmall?.copyWith(color: textPrimary,   fontWeight: FontWeight.w600),
      titleLarge:    base.titleLarge?.copyWith(color: textPrimary,      fontWeight: FontWeight.w600),
      titleMedium:   base.titleMedium?.copyWith(color: textPrimary,     fontWeight: FontWeight.w500),
      titleSmall:    base.titleSmall?.copyWith(color: textSecondary,    fontWeight: FontWeight.w500),
      bodyLarge:     base.bodyLarge?.copyWith(color: textPrimary),
      bodyMedium:    base.bodyMedium?.copyWith(color: textSecondary),
      bodySmall:     base.bodySmall?.copyWith(color: textSecondary),
      labelLarge:    base.labelLarge?.copyWith(color: textPrimary,      fontWeight: FontWeight.w600),
      labelMedium:   base.labelMedium?.copyWith(color: textSecondary),
    );
  }

  static const AppBarTheme _appBarTheme = AppBarTheme(
    backgroundColor: surface,
    foregroundColor: textPrimary,
    elevation: 0,
    centerTitle: false,
    surfaceTintColor: Colors.transparent,
  );

  static CardThemeData get _cardTheme => CardThemeData(
    color:        surface,
    elevation:    0,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(12),
      side: const BorderSide(color: border, width: 1),
    ),
    margin: EdgeInsets.zero,
  );

  static InputDecorationTheme get _inputTheme => InputDecorationTheme(
    filled:            true,
    fillColor:         surfaceAlt,
    border:            OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: border)),
    enabledBorder:     OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: border)),
    focusedBorder:     OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: primary, width: 2)),
    errorBorder:       OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: error)),
    contentPadding:    const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    labelStyle:        const TextStyle(color: textSecondary),
    hintStyle:         const TextStyle(color: textDisabled),
    prefixIconColor:   textSecondary,
    suffixIconColor:   textSecondary,
  );

  static ElevatedButtonThemeData get _elevatedButtonTheme => ElevatedButtonThemeData(
    style: ElevatedButton.styleFrom(
      backgroundColor:  primary,
      foregroundColor:  Colors.white,
      elevation:        0,
      padding:          const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
      shape:            RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      textStyle:        const TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
    ),
  );

  static OutlinedButtonThemeData get _outlinedButtonTheme => OutlinedButtonThemeData(
    style: OutlinedButton.styleFrom(
      foregroundColor: primary,
      side:            const BorderSide(color: primary),
      padding:         const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
      shape:           RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      textStyle:       const TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
    ),
  );

  static ChipThemeData get _chipTheme => ChipThemeData(
    backgroundColor:  surfaceAlt,
    labelStyle:       const TextStyle(color: textPrimary, fontSize: 12),
    side:             const BorderSide(color: border),
    padding:          const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
    shape:            RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
  );

  // ── Status colors ─────────────────────────────────────────────────
  static Color statusColor(String status) {
    switch (status.toLowerCase()) {
      case 'completed': return success;
      case 'pending':   return warning;
      case 'voided':    return error;
      case 'in':        return success;
      case 'out':       return error;
      case 'adjust':    return info;
      default:          return textSecondary;
    }
  }
}
