/// Pure-Dart formatting and parsing utilities for whole-rupiah IDR amounts.
abstract final class CurrencyFormatter {
  static final RegExp _trailingDecimal = RegExp(r'[.,]\d{1,2}$');
  static final RegExp _digitsOnly = RegExp(r'^\d+$');

  /// Formats [amount] as whole Indonesian Rupiah with dot thousand separators.
  static String formatIdr(
    int amount, {
    bool showSign = false,
    bool isNegative = false,
    bool isPositive = false,
  }) {
    final absAmount = amount.abs();
    final grouped = _formatThousands(absAmount);

    if (absAmount == 0) {
      return 'Rp 0';
    }

    final shouldBeNegative = isNegative || amount < 0;
    if (shouldBeNegative) {
      return '-Rp $grouped';
    }

    if (showSign || isPositive) {
      return '+Rp $grouped';
    }

    return 'Rp $grouped';
  }

  /// Formats [amount] into a concise Indonesian label such as `Rp 9,4 jt`.
  static String formatCompactIdr(int amount) {
    final absAmount = amount.abs();
    final prefix = amount < 0 ? '-Rp ' : 'Rp ';

    if (absAmount >= 1000000000) {
      return '$prefix${_formatCompactUnit(absAmount / 1000000000)} M';
    }
    if (absAmount >= 1000000) {
      return '$prefix${_formatCompactUnit(absAmount / 1000000)} jt';
    }
    if (absAmount >= 1000) {
      return '$prefix${_formatCompactUnit(absAmount / 1000)} rb';
    }
    return '$prefix$absAmount';
  }

  /// Parses Indonesian or signed rupiah user/OCR input into a positive integer.
  ///
  /// Returns `null` for empty, invalid, or zero values.
  static int? parseIdrInput(String raw) {
    var cleaned = raw.trim();
    if (cleaned.isEmpty) return null;

    cleaned = cleaned.replaceAll(
      RegExp(r'rp|idr|\s|\+|-', caseSensitive: false),
      '',
    );
    if (cleaned.isEmpty) return null;

    // Strip decimal suffix like `,00` or `.00` (1–2 trailing digits).
    cleaned = cleaned.replaceFirst(_trailingDecimal, '');

    // Remove remaining thousand separators.
    cleaned = cleaned.replaceAll('.', '').replaceAll(',', '');
    if (!_digitsOnly.hasMatch(cleaned)) return null;

    final parsed = int.tryParse(cleaned);
    if (parsed == null || parsed <= 0) return null;
    return parsed;
  }

  static String _formatThousands(int value) {
    final digits = value.toString();
    final buffer = StringBuffer();
    final length = digits.length;

    for (var i = 0; i < length; i++) {
      if (i > 0 && (length - i) % 3 == 0) {
        buffer.write('.');
      }
      buffer.write(digits[i]);
    }
    return buffer.toString();
  }

  static String _formatCompactUnit(double value) {
    final rounded = (value * 10).round() / 10;
    if (rounded == rounded.truncateToDouble()) {
      return rounded.toInt().toString();
    }
    return rounded.toStringAsFixed(1).replaceAll('.', ',');
  }
}
