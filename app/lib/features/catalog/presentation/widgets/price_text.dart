import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:multistore_app/core/format/decimal_text.dart';
import 'package:multistore_app/l10n/generated/app_localizations.dart';

/// Exact decimal price display (M1G). The amount stays text end-to-end:
/// grouping and decimal separators come from intl locale symbols, digits are
/// never converted to a float. Currency symbol comes from intl; placement
/// follows the locale (symbol-first for Latin, symbol-after for Arabic).
String formatPrice({
  required String locale,
  required String? amount,
  required String? currency,
  required AppLocalizations l10n,
}) {
  if (amount == null) return l10n.priceUnavailable;
  final parsed = DecimalText.tryParse(amount);
  if (parsed == null) return l10n.priceUnavailable;
  final symbols = NumberFormat.decimalPattern(locale).symbols;
  final formatted = parsed.format(
    groupSeparator: symbols.GROUP_SEP,
    decimalSeparator: symbols.DECIMAL_SEP,
  );
  if (currency == null || currency.isEmpty) return formatted;
  final symbol = NumberFormat.simpleCurrency(
    locale: locale,
    name: currency,
  ).currencySymbol;
  return locale.startsWith('ar') ? '$formatted $symbol' : '$symbol$formatted';
}

class PriceText extends StatelessWidget {
  const PriceText({
    super.key,
    required this.amount,
    required this.currency,
    this.style,
  });

  final String? amount;
  final String? currency;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Text(
      formatPrice(
        locale: l10n.localeName,
        amount: amount,
        currency: currency,
        l10n: l10n,
      ),
      style: style,
    );
  }
}
