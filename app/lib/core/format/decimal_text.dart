/// Exact decimal-text handling for `priceAmount` (M1G). The API sends
/// numeric(14,3) as decimal *text*; it must never cross a binary float.
/// These helpers are pure string/integer manipulation, so no Decimal package
/// is needed and no precision can be lost.
library;

/// A validated non-negative decimal amount kept as text.
class DecimalText {
  const DecimalText._(this.integerPart, this.fractionPart, this.negative);

  final String integerPart;

  /// Up to 3 digits, exactly as sent (numeric(14,3) scale).
  final String fractionPart;
  final bool negative;

  static final _shape = RegExp(r'^(-?)(\d+)(?:\.(\d{1,3}))?$');

  /// Parses API decimal text. Returns null for anything that is not plain
  /// non-exponential decimal text with at most 3 fraction digits.
  static DecimalText? tryParse(String raw) {
    final match = _shape.firstMatch(raw.trim());
    if (match == null) return null;
    final integer = match.group(2)!;
    if (integer.length > 11) return null; // numeric(14,3): 11 integer digits
    return DecimalText._(integer, match.group(3) ?? '', match.group(1) == '-');
  }

  /// Formats with locale separators without touching the value: the integer
  /// part is grouped with [groupSeparator] and the fraction is appended after
  /// [decimalSeparator], digits preserved exactly.
  String format({
    required String groupSeparator,
    required String decimalSeparator,
  }) {
    final grouped = StringBuffer();
    final digits = integerPart;
    for (var i = 0; i < digits.length; i++) {
      final fromEnd = digits.length - i;
      grouped.write(digits[i]);
      if (fromEnd > 1 && fromEnd % 3 == 1) grouped.write(groupSeparator);
    }
    final out = StringBuffer();
    if (negative) out.write('-');
    out.write(grouped);
    if (fractionPart.isNotEmpty) {
      out
        ..write(decimalSeparator)
        ..write(fractionPart);
    }
    return out.toString();
  }
}
