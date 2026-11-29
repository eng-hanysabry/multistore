/// Barrel for the merchant access feature (IP-7 M1). Other features — and the
/// merchant shell — reach this feature only through this file (boundary rule).
library;

export 'package:multistore_app/features/merchant_access/application/merchant_providers.dart';
export 'package:multistore_app/features/merchant_access/domain/merchant_access_repository.dart';
export 'package:multistore_app/features/merchant_access/domain/merchant_tenant.dart';
export 'package:multistore_app/features/merchant_access/presentation/merchant_access_views.dart';
export 'package:multistore_app/features/merchant_access/presentation/merchant_error_text.dart';
