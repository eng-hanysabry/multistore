import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:multistore_app/core/error/app_error.dart';
import 'package:multistore_app/core/network/providers.dart';
import 'package:multistore_app/core/branding/branding_revision.dart';
import 'package:multistore_app/features/merchant_access/merchant_access.dart';
import 'package:multistore_app/features/merchant_branding/data/merchant_branding_api.dart';
import 'package:multistore_app/features/merchant_branding/data/merchant_branding_repository_impl.dart';
import 'package:multistore_app/features/merchant_branding/domain/branding_failure.dart';
import 'package:multistore_app/features/merchant_branding/domain/merchant_branding.dart';
import 'package:multistore_app/features/merchant_branding/domain/merchant_branding_repository.dart';

/// Branding operations over the SHARED ApiClient and session (IP-7 M5): no
/// second HTTP client and no separate token store.
final merchantBrandingRepositoryProvider = Provider<MerchantBrandingRepository>(
  (ref) => MerchantBrandingRepositoryImpl(
    MerchantBrandingApi(ref.watch(apiClientProvider)),
  ),
);

enum MerchantBrandingStatus { idle, loading, ready, error, accessRevoked }

const Object _keep = Object();

class MerchantBrandingState {
  const MerchantBrandingState({
    required this.status,
    this.branding,
    this.failure,
    this.saving = false,
    this.saveFailure,
  });

  const MerchantBrandingState.idle()
    : this(status: MerchantBrandingStatus.idle);

  final MerchantBrandingStatus status;

  /// The record the backend confirmed. Null while loading, and also when the
  /// store has no branding yet ([status] is ready then).
  final MerchantBranding? branding;

  /// Why the load failed.
  final BrandingFailure? failure;

  final bool saving;

  /// Why the last save failed; cleared by the next save.
  final BrandingFailure? saveFailure;

  MerchantBrandingState copyWith({
    MerchantBrandingStatus? status,
    Object? branding = _keep,
    Object? failure = _keep,
    bool? saving,
    Object? saveFailure = _keep,
  }) => MerchantBrandingState(
    status: status ?? this.status,
    branding: identical(branding, _keep)
        ? this.branding
        : branding as MerchantBranding?,
    failure: identical(failure, _keep)
        ? this.failure
        : failure as BrandingFailure?,
    saving: saving ?? this.saving,
    saveFailure: identical(saveFailure, _keep)
        ? this.saveFailure
        : saveFailure as BrandingFailure?,
  );
}

/// Result of one save. [ok] is true only when the API confirmed it.
class BrandingSaveResult {
  const BrandingSaveResult.success(MerchantBranding this.branding)
    : ok = true,
      failure = null,
      ignored = false;
  const BrandingSaveResult.failed(BrandingFailure this.failure)
    : ok = false,
      branding = null,
      ignored = false;

  /// A duplicate tap, a busy or not-ready screen, or invalid values (nothing
  /// was sent).
  const BrandingSaveResult.ignored()
    : ok = false,
      branding = null,
      failure = null,
      ignored = true;

  final bool ok;
  final MerchantBranding? branding;
  final BrandingFailure? failure;
  final bool ignored;
}

/// The branding of ONE store. Like the other Merchant notifiers it asks
/// nothing until the shared tenant list confirms the store, and it is rebuilt
/// (dropping what it holds) when that confirmation changes or the screen is
/// left, so another store's branding is never shown. The backend is the
/// authority: the record always comes from a GET, a save is shown as done
/// only after its own 2xx answer, and nothing is changed optimistically.
class MerchantBrandingNotifier extends Notifier<MerchantBrandingState> {
  MerchantBrandingNotifier(this.tenantCode);

  final String tenantCode;

  bool _disposed = false;

  /// Bumped on build and dispose: a save that finishes after that is stale.
  int _epoch = 0;

  /// Bumped by every load: only the newest answer is used.
  int _loadGen = 0;

  /// Survives the rebuild the tenant-list reload causes (see media notifier).
  bool _revoked = false;

  /// Failures being classified right now (the M2 F-1 rule).
  int _resolving = 0;

  bool get _live => !_disposed;

  MerchantBrandingRepository get _repo =>
      ref.read(merchantBrandingRepositoryProvider);

  @override
  MerchantBrandingState build() {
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
      return const MerchantBrandingState(
        status: MerchantBrandingStatus.accessRevoked,
      );
    }
    if (storeStatus != MerchantStoreStatus.ready) {
      return const MerchantBrandingState.idle();
    }
    if (_resolving == 0) {
      unawaited(Future<void>.microtask(() => load(auto: true)));
    }
    return const MerchantBrandingState(status: MerchantBrandingStatus.loading);
  }

  // ------------------------------------------------------------ failures

  Future<BrandingFailure> _failureOf(Object error) async {
    _resolving++;
    try {
      return await _classify(error);
    } finally {
      _resolving--;
    }
  }

  /// Every tenant-bound failure goes through the shared
  /// [handleTenantRequestFailure]. Branding is one record of the tenant, so
  /// a 404 here is never "one item missing": any tenant-level failure is an
  /// access loss, and a tenant-list reload that did not answer is NOT a loss.
  Future<BrandingFailure> _classify(Object error) async {
    final appError = error is AppError ? error : const UnexpectedError();
    if (await handleTenantRequestFailure(ref, appError)) {
      final tenants = ref.read(merchantTenantsProvider);
      final direct403 = appError is ApiError && appError.status == 403;
      if (direct403 || tenants.accessRevoked) return _confirmRevoked();
      switch (tenants.status) {
        case MerchantTenantsStatus.ready:
          return _confirmRevoked();
        case MerchantTenantsStatus.error:
          final reloadError = tenants.error;
          return reloadError == null
              ? const BrandingFailure(BrandingFailureKind.unexpected)
              : brandingFailureFrom(reloadError);
        case MerchantTenantsStatus.loading || MerchantTenantsStatus.denied:
          return const BrandingFailure(BrandingFailureKind.unexpected);
      }
    }
    return brandingFailureFrom(appError);
  }

  BrandingFailure _confirmRevoked() {
    _revoked = true;
    return const BrandingFailure(BrandingFailureKind.accessRevoked);
  }

  void _setRevoked() {
    if (!_live) return;
    _epoch++;
    _loadGen++;
    state = const MerchantBrandingState(
      status: MerchantBrandingStatus.accessRevoked,
    );
  }

  // ---------------------------------------------------------------- load

  /// Loads the record (first load or user retry). The confirmed record stays
  /// visible while a reload runs.
  Future<void> load({bool auto = false}) async {
    if (!_live) return;
    final mine = ++_loadGen;
    if (state.status != MerchantBrandingStatus.ready) {
      state = state.copyWith(
        status: MerchantBrandingStatus.loading,
        failure: null,
      );
    }
    try {
      final branding = await _repo.get(tenantCode);
      if (!_live || mine != _loadGen) return;
      state = state.copyWith(
        status: MerchantBrandingStatus.ready,
        branding: branding,
        failure: null,
      );
    } catch (e) {
      if (!_live || mine != _loadGen) return;
      final failure = await _failureOf(e);
      if (!_live || mine != _loadGen) return;
      if (failure.kind == BrandingFailureKind.accessRevoked) {
        _setRevoked();
        return;
      }
      if (state.status == MerchantBrandingStatus.ready) {
        // A reload failed: keep what is shown.
        return;
      }
      state = state.copyWith(
        status: MerchantBrandingStatus.error,
        failure: failure,
      );
    }
  }

  // ---------------------------------------------------------------- save

  /// Sends the whole record. Invalid values and a second tap while one save
  /// runs are ignored (nothing is sent). The shown record changes only after
  /// the backend's own 2xx answer; a failure keeps it, and the caller keeps
  /// what the user typed.
  Future<BrandingSaveResult> save(BrandingInput input) async {
    if (!_live ||
        state.status != MerchantBrandingStatus.ready ||
        state.saving) {
      return const BrandingSaveResult.ignored();
    }
    final secondary = input.secondaryColor ?? '';
    if (validateBrandingName(input.displayName) != null ||
        validatePrimaryColor(input.primaryColor) != null ||
        validateSecondaryColor(secondary) != null) {
      return const BrandingSaveResult.ignored();
    }
    final epoch = _epoch;
    state = state.copyWith(saving: true, saveFailure: null);
    try {
      final saved = await _repo.update(
        tenantCode,
        BrandingInput(
          displayName: input.displayName,
          primaryColor: input.primaryColor,
          secondaryColor: secondary.isEmpty ? null : secondary,
        ),
        logoMediaId: state.branding?.logoMediaId,
      );
      if (!_live || epoch != _epoch) {
        return const BrandingSaveResult.failed(
          BrandingFailure(BrandingFailureKind.cancelled),
        );
      }
      state = state.copyWith(
        status: MerchantBrandingStatus.ready,
        branding: saved,
        saving: false,
        saveFailure: null,
      );
      // The public store view must show the saved values: refetch its profile
      // for THIS store only.
      ref.read(brandingRevisionProvider(tenantCode).notifier).bump();
      return BrandingSaveResult.success(saved);
    } catch (e) {
      if (!_live || epoch != _epoch) {
        return const BrandingSaveResult.failed(
          BrandingFailure(BrandingFailureKind.cancelled),
        );
      }
      // The shared tenant helper may reload the tenant list, which rebuilds
      // this notifier; the classified failure still stands (as in M2/M4).
      final failure = await _failureOf(e);
      if (failure.kind == BrandingFailureKind.accessRevoked) {
        _setRevoked();
        return BrandingSaveResult.failed(failure);
      }
      if (!_live) {
        return const BrandingSaveResult.failed(
          BrandingFailure(BrandingFailureKind.cancelled),
        );
      }
      if (state.status == MerchantBrandingStatus.ready) {
        state = state.copyWith(saving: false, saveFailure: failure);
      }
      return BrandingSaveResult.failed(failure);
    }
  }
}

final merchantBrandingProvider =
    NotifierProvider.family<
      MerchantBrandingNotifier,
      MerchantBrandingState,
      String
    >(MerchantBrandingNotifier.new);
