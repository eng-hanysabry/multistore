/// Barrel for the merchant categories feature (IP-7 M2). Other code reaches
/// this feature only through this file (boundary rule).
library;

export 'package:multistore_app/features/merchant_categories/application/merchant_categories_providers.dart';
export 'package:multistore_app/features/merchant_categories/domain/category_failure.dart';
export 'package:multistore_app/features/merchant_categories/domain/merchant_category.dart';
export 'package:multistore_app/features/merchant_categories/presentation/merchant_categories_screen.dart';
export 'package:multistore_app/features/merchant_categories/domain/idempotency_key.dart';
