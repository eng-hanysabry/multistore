/// Backend limits (CreateProductDto / UpdateProductDto).
const int productNameMaxLength = 200;
const int productDescriptionMaxLength = 5000;

/// The column is numeric(14,3): at most 11 integer digits and 3 decimals.
const int priceMaxIntegerDigits = 11;
const int priceMaxDecimals = 3;

enum ProductField { name, description, category, price, currency }

enum ProductIssue {
  nameEmpty,
  nameTooLong,
  descriptionTooLong,
  categoryInvalid,
  priceInvalid,
  priceNegative,
  priceTooManyDecimals,
  priceTooLarge,
  priceNeedsCurrency,
  currencyNeedsPrice,
  currencyInvalid,

  /// Edit only: the field had a value and the user emptied it. Clearing a
  /// field is not offered in M3 (see the PATCH note in the M3 report).
  cannotClear,
}

/// A non-negative decimal kept as TEXT (never a double) with at most
/// [priceMaxDecimals] fractional digits. [text] is normalized ASCII.
class PriceAmount {
  const PriceAmount._(this.text, this.thousandths);

  final String text;

  /// Exact value in thousandths, for numeric equality without doubles.
  final BigInt thousandths;

  /// The JSON number sent to the backend (its DTO wants a Number). Whole
  /// amounts are ints; fractional amounts are parsed once from the exact
  /// text. With at most 14 significant digits the shortest double text
  /// round-trips to the same digits, so nothing is rounded.
  num get jsonNumber =>
      text.contains('.') ? double.parse(text) : int.parse(text);

  @override
  bool operator ==(Object other) =>
      other is PriceAmount && other.thousandths == thousandths;

  @override
  int get hashCode => thousandths.hashCode;

  @override
  String toString() => 'PriceAmount($text)';
}

class PriceParse {
  const PriceParse.ok(PriceAmount this.amount) : issue = null;
  const PriceParse.bad(ProductIssue this.issue) : amount = null;

  final PriceAmount? amount;
  final ProductIssue? issue;
}

String _asciiDigits(String raw) {
  final b = StringBuffer();
  for (final unit in raw.runes) {
    if (unit >= 0x0660 && unit <= 0x0669) {
      b.writeCharCode(0x30 + unit - 0x0660); // Arabic-Indic
    } else if (unit >= 0x06F0 && unit <= 0x06F9) {
      b.writeCharCode(0x30 + unit - 0x06F0); // Persian
    } else if (unit == 0x066B) {
      b.write('.'); // Arabic decimal separator
    } else {
      b.writeCharCode(unit);
    }
  }
  return b.toString();
}

final RegExp _decimal = RegExp(r'^(-?)(\d+)(?:\.(\d+))?$');

/// Parses user (or backend) decimal text. Never rounds: more than three
/// decimals is rejected, a negative value is rejected, anything that is not
/// plain digits with an optional single dot is invalid.
PriceParse parsePriceAmount(String raw) {
  final m = _decimal.firstMatch(_asciiDigits(raw.trim()));
  if (m == null) return const PriceParse.bad(ProductIssue.priceInvalid);
  final negative = m.group(1)!.isNotEmpty;
  final whole = m.group(2)!;
  final frac = m.group(3) ?? '';
  if (negative) return const PriceParse.bad(ProductIssue.priceNegative);
  if (frac.length > priceMaxDecimals) {
    return const PriceParse.bad(ProductIssue.priceTooManyDecimals);
  }
  final wholeTrim = whole.replaceFirst(RegExp(r'^0+(?=\d)'), '');
  if (wholeTrim.length > priceMaxIntegerDigits) {
    return const PriceParse.bad(ProductIssue.priceTooLarge);
  }
  final text = frac.isEmpty ? wholeTrim : '$wholeTrim.$frac';
  final thousandths = BigInt.parse('$wholeTrim${frac.padRight(3, '0')}');
  return PriceParse.ok(PriceAmount._(text, thousandths));
}

/// ISO-4217 shape only: three uppercase ASCII letters, exactly what the
/// backend checks. There is no currency table in the project, so membership
/// in the ISO-4217 registry is NOT validated.
final RegExp _currencyShape = RegExp(r'^[A-Z]{3}$');
bool isCurrencyShape(String code) => _currencyShape.hasMatch(code);

final RegExp _uuid = RegExp(
  r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
);
bool isUuid(String value) => _uuid.hasMatch(value);

/// Raw values as typed in the form (shared by Create and Edit).
class ProductFormInput {
  const ProductFormInput({
    this.name = '',
    this.description = '',
    this.categoryId,
    this.price = '',
    this.currency = '',
  });

  final String name;
  final String description;
  final String? categoryId;
  final String price;
  final String currency;
}

/// A validated, normalized product: ready to turn into a request body.
class ProductDraft {
  const ProductDraft({
    required this.name,
    this.description,
    this.categoryId,
    this.price,
    this.currency,
  });

  final String name;
  final String? description;
  final String? categoryId;
  final PriceAmount? price;
  final String? currency;

  /// POST body: only filled optional fields; the price pair travels together.
  Map<String, Object?> toCreateJson() => {
    'name': name,
    if (description != null) 'description': description,
    if (categoryId != null) 'categoryId': categoryId,
    if (price != null) 'priceAmount': price!.jsonNumber,
    if (currency != null) 'priceCurrency': currency,
  };
}

class ProductValidation {
  const ProductValidation(this.issues, this.draft);

  final Map<ProductField, ProductIssue> issues;
  final ProductDraft? draft;

  bool get ok => issues.isEmpty && draft != null;
}

/// ONE rule set for Create and Edit (spec 5.3): name 1..200 (trimmed),
/// description 0..5000, optional UUID category, and the price pair
/// both-or-neither with the amount checked before the pair rule.
ProductValidation validateProductInput(ProductFormInput input) {
  final issues = <ProductField, ProductIssue>{};
  final name = input.name.trim();
  if (name.isEmpty) {
    issues[ProductField.name] = ProductIssue.nameEmpty;
  } else if (name.length > productNameMaxLength) {
    issues[ProductField.name] = ProductIssue.nameTooLong;
  }
  final descRaw = input.description.trim();
  if (descRaw.length > productDescriptionMaxLength) {
    issues[ProductField.description] = ProductIssue.descriptionTooLong;
  }
  final category = input.categoryId;
  if (category != null && !isUuid(category)) {
    issues[ProductField.category] = ProductIssue.categoryInvalid;
  }

  final priceRaw = input.price.trim();
  final currency = input.currency.trim().toUpperCase();
  PriceAmount? amount;
  if (priceRaw.isNotEmpty) {
    final parsed = parsePriceAmount(priceRaw);
    if (parsed.issue != null) {
      issues[ProductField.price] = parsed.issue!;
    } else {
      amount = parsed.amount;
    }
  }
  if (currency.isNotEmpty && !isCurrencyShape(currency)) {
    issues[ProductField.currency] = ProductIssue.currencyInvalid;
  }
  if (priceRaw.isNotEmpty &&
      currency.isEmpty &&
      !issues.containsKey(ProductField.price)) {
    issues[ProductField.currency] = ProductIssue.priceNeedsCurrency;
  }
  if (priceRaw.isEmpty && currency.isNotEmpty) {
    issues[ProductField.price] = ProductIssue.currencyNeedsPrice;
  }

  if (issues.isNotEmpty) return ProductValidation(issues, null);
  return ProductValidation(
    const {},
    ProductDraft(
      name: name,
      description: descRaw.isEmpty ? null : descRaw,
      categoryId: category,
      price: amount,
      currency: amount == null ? null : currency,
    ),
  );
}
