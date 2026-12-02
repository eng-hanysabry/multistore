import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:multistore_app/core/error/app_error.dart';
import 'package:multistore_app/features/merchant_access/merchant_access.dart';
import 'package:multistore_app/features/merchant_products/domain/product_failure.dart';

/// Shared rules of every Merchant product notifier (IP-7 M3): the tenant
/// failure policy of M2 (F-1), one idempotency key per user intent, and the
/// epoch guard that drops answers for a store/screen that is gone.
abstract class ProductNotifierBase<S> extends Notifier<S> {
  ProductNotifierBase(this.tenantCode);

  final String tenantCode;

  bool disposed = false;
  int epoch = 0;
  final Map<String, String> _keys = <String, String>{};

  /// Set once access to this store is confirmed lost. It survives the rebuild
  /// the tenant-list reload causes, so a store the backend refuses is never
  /// reloaded in a loop.
  bool revoked = false;

  /// Number of failures being classified right now. Classifying a 403/404
  /// reloads the tenant list, which rebuilds the notifier; while that runs a
  /// rebuild must not start another load (it would hit the same failure and
  /// loop). The failing call sets the final state itself when it finishes.
  int resolving = 0;

  /// Call first in build(): resets the guards and returns whether the shared
  /// tenant list has confirmed this store.
  MerchantStoreStatus beginBuild() {
    disposed = false;
    epoch++;
    ref.onDispose(() {
      disposed = true;
      epoch++;
    });
    return ref.watch(merchantStoreProvider(tenantCode).select((s) => s.status));
  }

  bool get live => !disposed;

  /// One key per user intent: reused while the outcome is unknown or the
  /// request was rate limited, dropped after any definitive answer.
  String keyFor(String intent, String Function() make) =>
      _keys.putIfAbsent(intent, make);

  void settleKey(String intent, ProductFailure? failure) {
    if (failure == null || failure.definitive) _keys.remove(intent);
  }

  /// Turns a thrown error into a [ProductFailure]. Every tenant-bound failure
  /// goes through the shared [handleTenantRequestFailure]; it does not
  /// navigate, so a confirmed loss is returned as accessRevoked and the
  /// screen navigates.
  ///
  /// After a 403/404 the helper reloads the tenant list, and that answer
  /// decides (the M2 F-1 rule):
  /// - a direct 403, or a reload that answered 403/404: access lost;
  /// - a loaded list without the store: access lost;
  /// - a loaded list with the store: a 404 on ONE product is Not Found, any
  ///   other tenant-level failure is an access loss;
  /// - a reload that did not answer (network, timeout, 5xx, still loading):
  ///   NOT a loss; the reload's own failure is returned, retryable.
  Future<ProductFailure> failureOf(
    Object error, {
    required bool itemLevel,
  }) async {
    resolving++;
    try {
      return await _classify(error, itemLevel: itemLevel);
    } finally {
      resolving--;
    }
  }

  Future<ProductFailure> _classify(
    Object error, {
    required bool itemLevel,
  }) async {
    final appError = error is AppError ? error : const UnexpectedError();
    if (await handleTenantRequestFailure(ref, appError)) {
      final tenants = ref.read(merchantTenantsProvider);
      final direct403 = appError is ApiError && appError.status == 403;
      if (direct403 || tenants.accessRevoked) return confirmRevoked();
      switch (tenants.status) {
        case MerchantTenantsStatus.ready:
          final isNotFound = appError is ApiError && appError.status == 404;
          final stillListed = tenants.tenantFor(tenantCode) != null;
          if (!(itemLevel && isNotFound && stillListed)) {
            return confirmRevoked();
          }
        case MerchantTenantsStatus.error:
          final reloadError = tenants.error;
          return reloadError == null
              ? const ProductFailure(ProductFailureKind.unexpected)
              : productFailureFrom(reloadError);
        case MerchantTenantsStatus.loading || MerchantTenantsStatus.denied:
          return const ProductFailure(ProductFailureKind.unexpected);
      }
    }
    return productFailureFrom(appError);
  }

  ProductFailure confirmRevoked() {
    revoked = true;
    return const ProductFailure(ProductFailureKind.accessRevoked);
  }
}
