import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:multistore_app/core/error/app_error.dart';
import 'package:multistore_app/core/network/providers.dart';
import 'package:multistore_app/features/merchant_access/merchant_access.dart';
import 'package:multistore_app/features/merchant_categories/data/merchant_categories_api.dart';
import 'package:multistore_app/features/merchant_categories/data/merchant_categories_repository_impl.dart';
import 'package:multistore_app/features/merchant_categories/domain/category_failure.dart';
import 'package:multistore_app/features/merchant_categories/domain/idempotency_key.dart';
import 'package:multistore_app/features/merchant_categories/domain/merchant_categories_repository.dart';
import 'package:multistore_app/features/merchant_categories/domain/merchant_category.dart';

/// Category operations over the SHARED ApiClient and session (IP-7 M2).
final merchantCategoriesRepositoryProvider =
    Provider<MerchantCategoriesRepository>(
      (ref) => MerchantCategoriesRepositoryImpl(
        MerchantCategoriesApi(ref.watch(apiClientProvider)),
      ),
    );

enum MerchantCategoriesStatus {
  /// The store is not confirmed yet (list loading, restoring, denied): no
  /// category request has been made.
  idle,

  /// Loading the list.
  loading,

  /// [MerchantCategoriesState.categories] is the backend's answer.
  ready,

  /// The list request failed; [MerchantCategoriesState.failure] says why.
  error,

  /// Access to the store was lost. No category data is kept.
  accessRevoked,
}

class MerchantCategoriesState {
  const MerchantCategoriesState({
    required this.status,
    this.categories = const <MerchantCategory>[],
    this.failure,
    this.busyIds = const <String>{},
    this.creating = false,
    this.stale = false,
  });

  const MerchantCategoriesState.idle()
    : this(status: MerchantCategoriesStatus.idle);

  final MerchantCategoriesStatus status;
  final List<MerchantCategory> categories;
  final CategoryFailure? failure;

  /// Category ids with a write in flight (their buttons are disabled).
  final Set<String> busyIds;

  /// A create request is in flight.
  final bool creating;

  /// A write succeeded but the follow-up reload failed: the list shown may be
  /// out of date and the screen says so.
  final bool stale;

  List<MerchantCategory> get published =>
      categories.where((c) => c.isPublished).toList(growable: false);
  List<MerchantCategory> get drafts =>
      categories.where((c) => c.isDraft).toList(growable: false);

  MerchantCategoriesState copyWith({
    MerchantCategoriesStatus? status,
    List<MerchantCategory>? categories,
    CategoryFailure? failure,
    bool clearFailure = false,
    Set<String>? busyIds,
    bool? creating,
    bool? stale,
  }) => MerchantCategoriesState(
    status: status ?? this.status,
    categories: categories ?? this.categories,
    failure: clearFailure ? null : (failure ?? this.failure),
    busyIds: busyIds ?? this.busyIds,
    creating: creating ?? this.creating,
    stale: stale ?? this.stale,
  );
}

/// Result of one write. [ok] is true only when the API confirmed success.
class CategoryActionResult {
  const CategoryActionResult.success([this.category])
    : ok = true,
      failure = null,
      ignored = false;
  const CategoryActionResult.failed(CategoryFailure this.failure)
    : ok = false,
      category = null,
      ignored = false;

  /// A duplicate tap while the same operation was already running: nothing
  /// was sent and nothing is reported.
  const CategoryActionResult.ignored()
    : ok = false,
      failure = null,
      category = null,
      ignored = true;

  final bool ok;
  final CategoryFailure? failure;
  final MerchantCategory? category;
  final bool ignored;
}

/// Owns the categories of ONE store (keyed by tenant code from the route).
/// It requests nothing until the shared tenant list confirms the store, and
/// it is rebuilt (dropping every category in memory) whenever that
/// confirmation changes, so another store's or a revoked store's data is
/// never shown.
class MerchantCategoriesNotifier extends Notifier<MerchantCategoriesState> {
  MerchantCategoriesNotifier(this.tenantCode);

  final String tenantCode;

  bool _disposed = false;
  int _epoch = 0;
  final Map<String, String> _keys = <String, String>{};
  bool _createRunning = false;

  /// Set once access to this store is confirmed lost. It survives the rebuild
  /// the tenant-list reload causes, so a store the backend refuses is never
  /// reloaded in a loop; leaving the screen disposes the notifier.
  bool _revoked = false;

  @override
  MerchantCategoriesState build() {
    _disposed = false;
    _epoch++;
    ref.onDispose(() {
      _disposed = true;
      _epoch++;
    });
    final storeStatus = ref.watch(
      merchantStoreProvider(tenantCode).select((s) => s.status),
    );
    if (_revoked) {
      return const MerchantCategoriesState(
        status: MerchantCategoriesStatus.accessRevoked,
      );
    }
    if (storeStatus != MerchantStoreStatus.ready) {
      return const MerchantCategoriesState.idle();
    }
    unawaited(Future<void>.microtask(load));
    return const MerchantCategoriesState(
      status: MerchantCategoriesStatus.loading,
    );
  }

  MerchantCategoriesRepository get _repo =>
      ref.read(merchantCategoriesRepositoryProvider);

  bool get _live => !_disposed;

  /// First load, retry and manual refresh. Shows loading, never old rows as
  /// if they were new.
  Future<void> load() async {
    if (!_live) return;
    final epoch = ++_epoch;
    state = const MerchantCategoriesState(
      status: MerchantCategoriesStatus.loading,
    );
    try {
      final items = await _repo.list(tenantCode);
      if (!_live || epoch != _epoch) return;
      state = MerchantCategoriesState(
        status: MerchantCategoriesStatus.ready,
        categories: items,
      );
    } catch (e) {
      if (!_live || epoch != _epoch) return;
      final failure = await _failureOf(e, itemLevel: false);
      if (!_live) return;
      state = failure.kind == CategoryFailureKind.accessRevoked
          ? const MerchantCategoriesState(
              status: MerchantCategoriesStatus.accessRevoked,
            )
          : MerchantCategoriesState(
              status: MerchantCategoriesStatus.error,
              failure: failure,
            );
    }
  }

  /// Turns a thrown error into a [CategoryFailure]. Every tenant-bound
  /// failure goes through the shared [handleTenantRequestFailure]; it does
  /// not navigate, so a confirmed loss is returned as accessRevoked and the
  /// screen performs the navigation.
  ///
  /// After a 403/404 the helper reloads the tenant list; what that reload
  /// answered decides the outcome:
  /// - a direct 403, or a reload that itself answered 403/404: access lost;
  /// - a loaded list that does not contain the store: access lost;
  /// - a loaded list that contains the store: a 404 on ONE category is a
  ///   missing category, any other tenant-level failure is an access loss;
  /// - a reload that did not answer (network, timeout, 5xx, still loading):
  ///   nothing is known about the store, so it is NOT treated as a loss and
  ///   the failure of the reload is returned, retryable. An empty list from
  ///   a failed reload is never read as "store absent".
  Future<CategoryFailure> _failureOf(
    Object error, {
    required bool itemLevel,
  }) async {
    final appError = error is AppError ? error : const UnexpectedError();
    if (await handleTenantRequestFailure(ref, appError)) {
      final tenants = ref.read(merchantTenantsProvider);
      final direct403 = appError is ApiError && appError.status == 403;
      if (direct403 || tenants.accessRevoked) return _confirmRevoked();
      switch (tenants.status) {
        case MerchantTenantsStatus.ready:
          final isNotFound = appError is ApiError && appError.status == 404;
          final stillListed = tenants.tenantFor(tenantCode) != null;
          if (!(itemLevel && isNotFound && stillListed)) {
            return _confirmRevoked();
          }
        case MerchantTenantsStatus.error:
          final reloadError = tenants.error;
          return reloadError == null
              ? const CategoryFailure(CategoryFailureKind.unexpected)
              : categoryFailureFrom(reloadError);
        case MerchantTenantsStatus.loading || MerchantTenantsStatus.denied:
          return const CategoryFailure(CategoryFailureKind.unexpected);
      }
    }
    return categoryFailureFrom(appError);
  }

  CategoryFailure _confirmRevoked() {
    _revoked = true;
    return const CategoryFailure(CategoryFailureKind.accessRevoked);
  }

  void _markRevoked() {
    _revoked = true;
    if (!_live) return;
    _epoch++;
    state = const MerchantCategoriesState(
      status: MerchantCategoriesStatus.accessRevoked,
    );
  }

  void _setBusy(String id, {required bool busy}) {
    if (!_live) return;
    final next = {...state.busyIds};
    busy ? next.add(id) : next.remove(id);
    state = state.copyWith(busyIds: next);
  }

  /// One key per user intent: reused while the outcome is unknown or the
  /// request was rate limited, dropped after any definitive answer.
  String _keyFor(String intent) => _keys.putIfAbsent(intent, newIdempotencyKey);

  void _settleKey(String intent, CategoryFailure? failure) {
    if (failure == null || failure.definitive) _keys.remove(intent);
  }

  /// Reloads the list after a successful write. A failed reload keeps the
  /// rows but flags them stale.
  Future<void> _reloadAfterWrite() async {
    if (!_live) return;
    final epoch = _epoch;
    try {
      final items = await _repo.list(tenantCode);
      if (!_live || epoch != _epoch) return;
      state = state.copyWith(categories: items, stale: false);
    } catch (e) {
      if (!_live || epoch != _epoch) return;
      final failure = await _failureOf(e, itemLevel: false);
      if (failure.kind == CategoryFailureKind.accessRevoked) {
        _markRevoked();
      } else if (_live) {
        state = state.copyWith(stale: true);
      }
    }
  }

  void _applyRecord(MerchantCategory record) {
    final list = [...state.categories];
    final index = list.indexWhere((c) => c.id == record.id);
    if (index == -1) {
      list.add(record);
    } else {
      list[index] = record;
    }
    state = state.copyWith(categories: list);
  }

  bool get _canWrite => state.status == MerchantCategoriesStatus.ready;

  Future<CategoryActionResult> create(String rawName) async {
    if (!_canWrite || _createRunning) {
      return const CategoryActionResult.ignored();
    }
    final name = rawName.trim();
    if (validateCategoryName(name) != null) {
      return const CategoryActionResult.failed(
        CategoryFailure(CategoryFailureKind.validation),
      );
    }
    _createRunning = true;
    state = state.copyWith(creating: true);
    final intent = 'create:$name';
    final epoch = _epoch;
    try {
      final created = await _repo.create(
        tenantCode,
        name,
        idempotencyKey: _keyFor(intent),
      );
      _settleKey(intent, null);
      if (_live && epoch == _epoch) _applyRecord(created);
      _createRunning = false;
      if (_live) state = state.copyWith(creating: false);
      await _reloadAfterWrite();
      return CategoryActionResult.success(created);
    } catch (e) {
      final failure = await _failureOf(e, itemLevel: false);
      _settleKey(intent, failure);
      _createRunning = false;
      return _finishFailure(failure, creating: true);
    }
  }

  CategoryActionResult _finishFailure(
    CategoryFailure failure, {
    String? id,
    bool creating = false,
  }) {
    if (failure.kind == CategoryFailureKind.accessRevoked) {
      _markRevoked();
      return CategoryActionResult.failed(failure);
    }
    if (_live) {
      final next = {...state.busyIds};
      if (id != null) next.remove(id);
      state = state.copyWith(
        busyIds: next,
        creating: creating ? false : state.creating,
      );
      if (failure.needsReload) unawaited(_reloadAfterWrite());
    }
    return CategoryActionResult.failed(failure);
  }

  Future<CategoryActionResult> _itemWrite(
    String id,
    Future<MerchantCategory?> Function() call, {
    String? intent,
  }) async {
    if (!_canWrite || state.busyIds.contains(id)) {
      return const CategoryActionResult.ignored();
    }
    _setBusy(id, busy: true);
    final epoch = _epoch;
    try {
      final record = await call();
      if (intent != null) _settleKey(intent, null);
      if (_live && epoch == _epoch) {
        if (record != null) {
          _applyRecord(record);
        } else {
          state = state.copyWith(
            categories: state.categories
                .where((c) => c.id != id)
                .toList(growable: false),
          );
        }
      }
      _setBusy(id, busy: false);
      await _reloadAfterWrite();
      return CategoryActionResult.success(record);
    } catch (e) {
      final failure = await _failureOf(e, itemLevel: true);
      if (intent != null) _settleKey(intent, failure);
      return _finishFailure(failure, id: id);
    }
  }

  Future<CategoryActionResult> rename(String id, String rawName) {
    final name = rawName.trim();
    if (validateCategoryName(name) != null) {
      return Future.value(
        const CategoryActionResult.failed(
          CategoryFailure(CategoryFailureKind.validation),
        ),
      );
    }
    return _itemWrite(id, () => _repo.rename(tenantCode, id, name));
  }

  Future<CategoryActionResult> publish(String id) {
    final intent = 'publish:$id';
    return _itemWrite(
      id,
      () => _repo.publish(tenantCode, id, idempotencyKey: _keyFor(intent)),
      intent: intent,
    );
  }

  Future<CategoryActionResult> unpublish(String id) =>
      _itemWrite(id, () => _repo.unpublish(tenantCode, id));

  Future<CategoryActionResult> delete(String id) => _itemWrite(id, () async {
    await _repo.delete(tenantCode, id);
    return null;
  });
}

final merchantCategoriesProvider = NotifierProvider.autoDispose
    .family<MerchantCategoriesNotifier, MerchantCategoriesState, String>(
      MerchantCategoriesNotifier.new,
    );
