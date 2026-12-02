import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:multistore_app/core/network/providers.dart';
import 'package:multistore_app/features/merchant_access/merchant_access.dart';
import 'package:multistore_app/features/merchant_categories/merchant_categories.dart';
import 'package:multistore_app/features/merchant_products/application/product_notifier_base.dart';
import 'package:multistore_app/features/merchant_products/data/merchant_products_api.dart';
import 'package:multistore_app/features/merchant_products/data/merchant_products_repository_impl.dart';
import 'package:multistore_app/features/merchant_products/domain/merchant_product.dart';
import 'package:multistore_app/features/merchant_products/domain/merchant_products_repository.dart';
import 'package:multistore_app/features/merchant_products/domain/product_failure.dart';
import 'package:multistore_app/features/merchant_products/domain/product_input.dart';
import 'package:multistore_app/features/merchant_products/domain/product_patch.dart';

/// Product operations over the SHARED ApiClient and session (IP-7 M3).
final merchantProductsRepositoryProvider = Provider<MerchantProductsRepository>(
  (ref) => MerchantProductsRepositoryImpl(
    MerchantProductsApi(ref.watch(apiClientProvider)),
  ),
);

/// Result of one write. [ok] is true only when the API confirmed success.
class ProductActionResult {
  const ProductActionResult.success([this.product])
    : ok = true,
      failure = null,
      ignored = false,
      unchanged = false,
      validation = const <ProductField, ProductIssue>{};
  const ProductActionResult.failed(ProductFailure this.failure)
    : ok = false,
      product = null,
      ignored = false,
      unchanged = false,
      validation = const <ProductField, ProductIssue>{};

  /// Local validation rejected the input; nothing was sent.
  const ProductActionResult.invalid(this.validation)
    : ok = false,
      failure = null,
      product = null,
      ignored = false,
      unchanged = false;

  /// A duplicate tap while the operation was running: nothing was sent and
  /// nothing is reported.
  const ProductActionResult.ignored()
    : ok = false,
      failure = null,
      product = null,
      ignored = true,
      unchanged = false,
      validation = const <ProductField, ProductIssue>{};

  /// Valid input identical to what is stored: no request was made.
  const ProductActionResult.unchanged()
    : ok = false,
      failure = null,
      product = null,
      ignored = false,
      unchanged = true,
      validation = const <ProductField, ProductIssue>{};

  final bool ok;
  final ProductFailure? failure;
  final MerchantProduct? product;
  final bool ignored;
  final bool unchanged;
  final Map<ProductField, ProductIssue> validation;
}

// ---------------------------------------------------------------- list

enum MerchantProductsStatus { idle, loading, ready, error, accessRevoked }

class MerchantProductsState {
  const MerchantProductsState({
    required this.status,
    this.products = const <MerchantProduct>[],
    this.failure,
  });

  const MerchantProductsState.idle()
    : this(status: MerchantProductsStatus.idle);

  final MerchantProductsStatus status;
  final List<MerchantProduct> products;
  final ProductFailure? failure;
}

/// The products of ONE store (keyed by tenant code). It requests nothing
/// until the shared tenant list confirms the store and is rebuilt (dropping
/// every product in memory) when that confirmation changes or the screen is
/// left, so another store's data is never shown. Search and the status
/// filter are local, over the loaded list (the API has neither).
class MerchantProductsNotifier
    extends ProductNotifierBase<MerchantProductsState> {
  MerchantProductsNotifier(super.tenantCode);

  @override
  MerchantProductsState build() {
    final storeStatus = beginBuild();
    if (revoked) {
      return const MerchantProductsState(
        status: MerchantProductsStatus.accessRevoked,
      );
    }
    if (storeStatus != MerchantStoreStatus.ready) {
      return const MerchantProductsState.idle();
    }
    if (resolving == 0) unawaited(Future<void>.microtask(load));
    return const MerchantProductsState(status: MerchantProductsStatus.loading);
  }

  MerchantProductsRepository get _repo =>
      ref.read(merchantProductsRepositoryProvider);

  Future<void> load() async {
    if (!live) return;
    final mine = ++epoch;
    state = const MerchantProductsState(status: MerchantProductsStatus.loading);
    try {
      final items = await _repo.list(tenantCode);
      if (!live || mine != epoch) return;
      state = MerchantProductsState(
        status: MerchantProductsStatus.ready,
        products: items,
      );
    } catch (e) {
      if (!live || mine != epoch) return;
      final failure = await failureOf(e, itemLevel: false);
      if (!live) return;
      state = failure.kind == ProductFailureKind.accessRevoked
          ? const MerchantProductsState(
              status: MerchantProductsStatus.accessRevoked,
            )
          : MerchantProductsState(
              status: MerchantProductsStatus.error,
              failure: failure,
            );
    }
  }
}

final merchantProductsProvider = NotifierProvider.autoDispose
    .family<MerchantProductsNotifier, MerchantProductsState, String>(
      MerchantProductsNotifier.new,
    );

// -------------------------------------------------------------- create

enum ProductCreateStatus { idle, ready, accessRevoked }

class ProductCreateState {
  const ProductCreateState({required this.status, this.creating = false});

  final ProductCreateStatus status;
  final bool creating;
}

/// Create product. One Idempotency-Key per create intent (the validated
/// payload): a retry of the same unresolved payload reuses it, a changed
/// payload is a new intent with a new key.
class MerchantProductCreateNotifier
    extends ProductNotifierBase<ProductCreateState> {
  MerchantProductCreateNotifier(super.tenantCode);

  bool _running = false;

  @override
  ProductCreateState build() {
    final storeStatus = beginBuild();
    if (revoked) {
      return const ProductCreateState(
        status: ProductCreateStatus.accessRevoked,
      );
    }
    return ProductCreateState(
      status: storeStatus == MerchantStoreStatus.ready
          ? ProductCreateStatus.ready
          : ProductCreateStatus.idle,
    );
  }

  Future<ProductActionResult> create(ProductFormInput input) async {
    if (state.status != ProductCreateStatus.ready || _running) {
      return const ProductActionResult.ignored();
    }
    final validation = validateProductInput(input);
    if (!validation.ok) return ProductActionResult.invalid(validation.issues);
    final draft = validation.draft!;
    _running = true;
    state = const ProductCreateState(
      status: ProductCreateStatus.ready,
      creating: true,
    );
    final intent = 'create:${jsonEncode(draft.toCreateJson())}';
    final mine = epoch;
    try {
      final created = await ref
          .read(merchantProductsRepositoryProvider)
          .create(
            tenantCode,
            draft,
            idempotencyKey: keyFor(intent, newIdempotencyKey),
          );
      settleKey(intent, null);
      _running = false;
      if (live && mine == epoch) {
        state = const ProductCreateState(status: ProductCreateStatus.ready);
      }
      return ProductActionResult.success(created);
    } catch (e) {
      // A 404 on create is the chosen category missing (the tenant itself is
      // confirmed by the shared helper), so it is item level.
      final failure = await failureOf(e, itemLevel: true);
      settleKey(intent, failure);
      _running = false;
      if (live) {
        state = failure.kind == ProductFailureKind.accessRevoked
            ? const ProductCreateState(
                status: ProductCreateStatus.accessRevoked,
              )
            : const ProductCreateState(status: ProductCreateStatus.ready);
      }
      return ProductActionResult.failed(failure);
    }
  }
}

final merchantProductCreateProvider = NotifierProvider.autoDispose
    .family<MerchantProductCreateNotifier, ProductCreateState, String>(
      MerchantProductCreateNotifier.new,
    );

// -------------------------------------------------------------- detail

/// Identifies one product of one store: the detail provider key.
class ProductRef {
  const ProductRef(this.tenantCode, this.productId);

  final String tenantCode;
  final String productId;

  @override
  bool operator ==(Object other) =>
      other is ProductRef &&
      other.tenantCode == tenantCode &&
      other.productId == productId;

  @override
  int get hashCode => Object.hash(tenantCode, productId);
}

enum ProductDetailStatus { idle, loading, ready, error, deleted, accessRevoked }

class ProductDetailState {
  const ProductDetailState({
    required this.status,
    this.product,
    this.failure,
    this.busy = false,
  });

  const ProductDetailState.idle() : this(status: ProductDetailStatus.idle);

  final ProductDetailStatus status;
  final MerchantProduct? product;
  final ProductFailure? failure;

  /// A write (edit, delete, publish, unpublish) is in flight.
  final bool busy;

  ProductDetailState copyWith({MerchantProduct? product, bool? busy}) =>
      ProductDetailState(
        status: status,
        product: product ?? this.product,
        failure: failure,
        busy: busy ?? this.busy,
      );
}

/// One product of one store. The status shown always comes from a backend
/// response (GET or the write's own answer): nothing is changed
/// optimistically and the client never forces a lifecycle transition.
class MerchantProductNotifier extends ProductNotifierBase<ProductDetailState> {
  MerchantProductNotifier(ProductRef ref)
    : productId = ref.productId,
      super(ref.tenantCode);

  final String productId;

  /// A settled "this product does not exist" answer. It survives the rebuild
  /// the tenant-list reload causes, so the screen shows Not Found instead of
  /// reloading in a loop; an explicit retry ([load]) clears it.
  ProductFailure? _settledMissing;

  @override
  ProductDetailState build() {
    final storeStatus = beginBuild();
    if (revoked) {
      return const ProductDetailState(
        status: ProductDetailStatus.accessRevoked,
      );
    }
    if (storeStatus != MerchantStoreStatus.ready) {
      return const ProductDetailState.idle();
    }
    final missing = _settledMissing;
    if (missing != null) {
      return ProductDetailState(
        status: ProductDetailStatus.error,
        failure: missing,
      );
    }
    if (resolving == 0) unawaited(Future<void>.microtask(load));
    return const ProductDetailState(status: ProductDetailStatus.loading);
  }

  MerchantProductsRepository get _repo =>
      ref.read(merchantProductsRepositoryProvider);

  Future<void> load() async {
    if (!live) return;
    final mine = ++epoch;
    _settledMissing = null;
    state = const ProductDetailState(status: ProductDetailStatus.loading);
    try {
      final product = await _repo.get(tenantCode, productId);
      if (!live || mine != epoch) return;
      state = ProductDetailState(
        status: ProductDetailStatus.ready,
        product: product,
      );
    } catch (e) {
      if (!live || mine != epoch) return;
      final failure = await failureOf(e, itemLevel: true);
      if (!live) return;
      if (failure.kind == ProductFailureKind.notFound) {
        _settledMissing = failure;
      }
      state = failure.kind == ProductFailureKind.accessRevoked
          ? const ProductDetailState(status: ProductDetailStatus.accessRevoked)
          : ProductDetailState(
              status: ProductDetailStatus.error,
              failure: failure,
            );
    }
  }

  /// Re-reads the product WITHOUT leaving the ready state, so the screen (and
  /// the image section's selected file) is not torn down. Used after an image
  /// change or a 409 from the media endpoints. Only a confirmed access loss or
  /// a missing product changes the screen; a failed refresh keeps what is shown.
  Future<void> refreshQuietly() async {
    if (!live || state.status != ProductDetailStatus.ready) return;
    final mine = epoch;
    try {
      final product = await _repo.get(tenantCode, productId);
      if (!live || mine != epoch || state.status != ProductDetailStatus.ready) {
        return;
      }
      state = ProductDetailState(
        status: ProductDetailStatus.ready,
        product: product,
        busy: state.busy,
      );
    } catch (e) {
      if (!live || mine != epoch) return;
      final failure = await failureOf(e, itemLevel: true);
      if (!live) return;
      if (failure.kind == ProductFailureKind.accessRevoked) {
        epoch++;
        state = const ProductDetailState(
          status: ProductDetailStatus.accessRevoked,
        );
      } else if (failure.kind == ProductFailureKind.notFound) {
        _settledMissing = failure;
        state = ProductDetailState(
          status: ProductDetailStatus.error,
          failure: failure,
        );
      }
    }
  }

  bool get _canWrite =>
      state.status == ProductDetailStatus.ready &&
      state.product != null &&
      !state.busy;

  /// Runs one write. [call] returns the new record, or null for delete.
  Future<ProductActionResult> _write(
    Future<MerchantProduct?> Function() call, {
    String? intent,
  }) async {
    if (!_canWrite) return const ProductActionResult.ignored();
    state = state.copyWith(busy: true);
    final mine = epoch;
    try {
      final record = await call();
      if (intent != null) settleKey(intent, null);
      if (live && mine == epoch) {
        state = record == null
            ? const ProductDetailState(status: ProductDetailStatus.deleted)
            : ProductDetailState(
                status: ProductDetailStatus.ready,
                product: record,
              );
      }
      return ProductActionResult.success(record);
    } catch (e) {
      final failure = await failureOf(e, itemLevel: true);
      if (intent != null) settleKey(intent, failure);
      if (failure.kind == ProductFailureKind.accessRevoked) {
        if (live) {
          epoch++;
          state = const ProductDetailState(
            status: ProductDetailStatus.accessRevoked,
          );
        }
        return ProductActionResult.failed(failure);
      }
      if (live) {
        state = state.copyWith(busy: false);
        if (failure.needsReload) unawaited(load());
      }
      return ProductActionResult.failed(failure);
    }
  }

  /// Edit (DRAFT only). Validates with the shared rules, sends CHANGED
  /// fields only and never null. Nothing changed: no request.
  Future<ProductActionResult> update(ProductFormInput input) async {
    final current = state.product;
    if (!_canWrite || current == null) {
      return const ProductActionResult.ignored();
    }
    final plan = planProductPatch(current, input);
    if (!plan.ok) return ProductActionResult.invalid(plan.issues);
    if (!plan.hasChanges) return const ProductActionResult.unchanged();
    return _write(() => _repo.update(tenantCode, productId, plan.body));
  }

  Future<ProductActionResult> publish() {
    final intent = 'publish:$productId';
    return _write(
      () => _repo.publish(
        tenantCode,
        productId,
        idempotencyKey: keyFor(intent, newIdempotencyKey),
      ),
      intent: intent,
    );
  }

  Future<ProductActionResult> unpublish() =>
      _write(() => _repo.unpublish(tenantCode, productId));

  Future<ProductActionResult> delete() => _write(() async {
    await _repo.delete(tenantCode, productId);
    return null;
  });
}

final merchantProductProvider = NotifierProvider.autoDispose
    .family<MerchantProductNotifier, ProductDetailState, ProductRef>(
      MerchantProductNotifier.new,
    );
