/// TND (Tunisian Dinar) currency formatting utilities.
/// TND uses 3 decimal places (milliemes): 1 DT = 1000 millimes
/// Locale: ar-TN (Arabic-Tunisia) or fr-TN
library;

import 'package:intl/intl.dart';

class TndCurrency {
  TndCurrency._();

  static const String code   = 'TND';
  static const String symbol = 'DT';
  static const int    decimals = 3;

  /// Format a double as TND currency string.
  /// Example: 12.500 → "12.500 DT"
  static String format(double amount) {
    final formatter = NumberFormat('#,##0.000', 'fr-TN');
    return '${formatter.format(amount)} $symbol';
  }

  /// Format without symbol (for inputs).
  static String formatRaw(double amount) {
    final formatter = NumberFormat('#,##0.000', 'fr-TN');
    return formatter.format(amount);
  }

  /// Parse a TND string to double.
  static double? parse(String value) {
    final cleaned = value.replaceAll(' ', '').replaceAll(symbol, '').replaceAll(',', '');
    return double.tryParse(cleaned);
  }

  /// Convert milliemes (int) to dinars (double).
  static double fromMilliemes(int milliemes) => milliemes / 1000.0;

  /// Convert dinars (double) to milliemes for integer storage.
  static int toMilliemes(double dinars) => (dinars * 1000).round();
}
