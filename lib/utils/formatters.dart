import 'package:intl/intl.dart';

import '../config/agency_config.dart';

/// Shared, pre-allocated currency and date formatters.
/// Avoids recreating `NumberFormat` / `DateFormat` instances inside `build()`.
class AppFormatters {
  AppFormatters._();

  static String _cachedLocale = 'en_IN';
  static NumberFormat _cachedCurrency = NumberFormat.decimalPattern('en_IN');

  static NumberFormat get inrCurrency {
    if (_cachedLocale != AgencyConfig.currencyLocale) {
      _cachedLocale = AgencyConfig.currencyLocale;
      _cachedCurrency = NumberFormat.decimalPattern(_cachedLocale);
    }
    return _cachedCurrency;
  }

  static final DateFormat shortDate = DateFormat('dd MMM');
  static final DateFormat mediumDate = DateFormat('dd MMM yyyy');
  static final DateFormat fullDate = DateFormat('dd MMMM yyyy');
  static final DateFormat dateTime = DateFormat('dd MMM yyyy, hh:mm a');
  static final DateFormat monthOnly = DateFormat('MMM');

  /// Formats an amount using configured currency grouping and symbol (e.g. `₹1,25,000`).
  static String inr(num amount) =>
      '${AgencyConfig.currencySymbol}${inrCurrency.format(amount)}';

  /// Formats an amount using ASCII-safe PDF currency prefix (e.g. `Rs. 1,25,000`).
  static String pdfCurrency(num amount) =>
      '${AgencyConfig.pdfCurrencyPrefix}${inrCurrency.format(amount)}';

  /// Returns a safe uppercase first character, or `'?'` if [text] is blank.
  static String initial(String text) {
    final trimmed = text.trim();
    return trimmed.isEmpty ? '?' : trimmed[0].toUpperCase();
  }

  /// Returns up to 2 uppercase word initials, or `'?'` if [text] is blank.
  static String initials(String text) {
    final words = text
        .trim()
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .take(2)
        .map((w) => w[0].toUpperCase())
        .join();
    return words.isEmpty ? '?' : words;
  }
}
