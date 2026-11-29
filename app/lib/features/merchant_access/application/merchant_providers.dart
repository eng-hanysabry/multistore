import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:multistore_app/core/error/app_error.dart';
import 'package:multistore_app/core/network/providers.dart';
import 'package:multistore_app/features/merchant_access/data/merchant_access_repository_impl.dart';
import 'package:multistore_app/features/merchant_access/data/merchant_tenants_api.dart';
import 'package:multistore_app/features/merchant_access/domain/merchant_access_repository.dart';
import 'package:multistore_app/features/merchant_access/domain/merchant_tenant.dart';

/// Merchant access over the SHARED ApiClient and session (IP-7 M1). No second
/// Dio, interceptor, refresh coordinator or token store exists for Merchant
/// code; the boundary checker enforces that.
final merchantAccessRepositoryProvider = Provider<MerchantAccessRepository>(
  (ref) => MerchantAccessRepositoryImpl(
    MerchantTenantsApi(ref.watch(apiClientProvider)),
  ),
);

/// Where the tenant list stands for the current session.
enum MerchantTenantsStatus {
  /// A request is in flight (first load, retry or reload after a switch).
  loading,

  /// The backend answered; [MerchantTenantsState.tenants] is authoritative,
  /// including an empty list.
  ready,

  /// The last request failed; [MerchantTenantsState.error] says how.
  error,

  /// The session is not a Merchant session: no Merchant request is made.
  denied,
}

/// Tenant list state for one session. Never persisted and rebuilt from
/// scratch when the session changes, so a previous account's stores cannot
/// leak into another session.
class MerchantTenantsState {
  const MerchantTenantsState({
    required this.status,
    this.tenants = const <MerchantTenant>[],
    this.error,
    this.accessRevoked = false,
  });

  const MerchantTenantsState.loading()
    : this(status: MerchantTenantsStatus.loading);

  const MerchantTenantsState.denied()
    : this(status: MerchantTenantsStatus.denied);

  final MerchantTenantsStatus status;

  /// The stores the backend listed. Empty unless [status] is ready.
  final List<MerchantTenant> tenants;

  final AppError? error;

  /// True when the failure that produced [error] was an access loss (403/404):
  /// the store the user came from is no longer theirs, so the shell must not
  /// show it and the user returns to store selection.
  final bool accessRevoked;

  bool get isReady => status == MerchantTenantsStatus.ready;

  /// The listed tenant with [tenantCode], or null when the backend did not
  /// list it. A route parameter alone never grants access (IP-7 M1 §8).
  MerchantTenant? tenantFor(String tenantCode) {
    for (final tenant in tenants) {
      if (tenant.tenantCode == tenantCode) return tenant;
    }
    return null;
  }
}

/// Owns the tenant list. It watches the session: a non-Merchant session makes
/// no request at all, and every session change drops the cached stores.
class MerchantTenantsNotifier extends Notifier<MerchantTenantsState> {
  bool _disposed = false;
  int _epoch = 0;

  @override
  MerchantTenantsState build() {
    // A rebuild (session change) is not a disposal: reset the flag and bump
    // the epoch so in-flight work from the previous build goes stale.
    _disposed = false;
    _epoch++;
    ref.onDispose(() {
      _disposed = true;
      _epoch++;
    });
    final session = ref.watch(sessionControllerProvider);
    if (!session.isMerchant) {
      // Guests, Customers and a still-restoring session never call the
      // Merchant API (IP-7 M1 §7: Customer gets Access Denied, no request).
      return const MerchantTenantsState.denied();
    }
    unawaited(Future<void>.microtask(refresh));
    return const MerchantTenantsState.loading();
  }

  /// First load, retry, and reload after a switch or an access loss.
  Future<void> refresh() async {
    if (_disposed) return;
    if (!ref.read(sessionControllerProvider).isMerchant) {
      state = const MerchantTenantsState.denied();
      return;
    }
    final epoch = ++_epoch;
    state = const MerchantTenantsState.loading();
    try {
      final tenants = await ref
          .read(merchantAccessRepositoryProvider)
          .listTenants();
      if (_disposed || epoch != _epoch) return; // stale answer
      state = MerchantTenantsState(
        status: MerchantTenantsStatus.ready,
        tenants: tenants,
      );
    } catch (e) {
      if (_disposed || epoch != _epoch) return;
      final error = e is AppError ? e : const UnexpectedError();
      state = MerchantTenantsState(
        status: MerchantTenantsStatus.error,
        error: error,
        accessRevoked: isTenantAccessLoss(error),
      );
    }
  }
}

final merchantTenantsProvider =
    NotifierProvider<MerchantTenantsNotifier, MerchantTenantsState>(
      MerchantTenantsNotifier.new,
    );

/// True when [error] means the caller lost access to a tenant (403/404) rather
/// than a transient failure. 401 is NOT an access loss: it goes through the
/// existing single-flight refresh and logout path.
bool isTenantAccessLoss(AppError error) =>
    error is ApiError && (error.status == 403 || error.status == 404);

/// MANDATORY for every tenant-bound Merchant request in M2–M7 (IP-7 M1
/// decision 2). Classifies [error]; on an access loss it drops the tenant
/// state and reloads the store list so no unauthorized store data survives in
/// memory, and the caller returns the user to store selection. Returns true
/// when the failure was handled as an access loss.
///
/// M2–M7 must call this instead of re-implementing membership-loss handling
/// inside each feature.
Future<bool> handleTenantRequestFailure(Ref ref, AppError error) async {
  if (!isTenantAccessLoss(error)) return false;
  await ref.read(merchantTenantsProvider.notifier).refresh();
  return true;
}

/// Where one store stands for the current session.
enum MerchantStoreStatus {
  /// The tenant list is still loading: show a loading state, never the
  /// previous store's data.
  loading,

  /// The store is listed by the backend and may be shown.
  ready,

  /// The backend did not list this store: generic "not available", never the
  /// store's name or any hint that it exists.
  notFound,

  /// Not a Merchant session.
  denied,

  /// The list request failed.
  error,
}

class MerchantStoreState {
  const MerchantStoreState({required this.status, this.tenant, this.error});

  final MerchantStoreStatus status;

  /// The listed store, only when [status] is ready.
  final MerchantTenant? tenant;

  final AppError? error;
}

/// Tenant-keyed store resolution (IP-7 M1 §8). Auto-dispose and in-memory
/// only: switching stores disposes the previous store's state, and a reload
/// shows loading instead of the old store.
final merchantStoreProvider = Provider.autoDispose
    .family<MerchantStoreState, String>((ref, tenantCode) {
      final tenants = ref.watch(merchantTenantsProvider);
      switch (tenants.status) {
        case MerchantTenantsStatus.denied:
          return const MerchantStoreState(status: MerchantStoreStatus.denied);
        case MerchantTenantsStatus.loading:
          return const MerchantStoreState(status: MerchantStoreStatus.loading);
        case MerchantTenantsStatus.error:
          return MerchantStoreState(
            status: MerchantStoreStatus.error,
            error: tenants.error,
          );
        case MerchantTenantsStatus.ready:
          final tenant = tenants.tenantFor(tenantCode);
          return tenant == null
              ? const MerchantStoreState(status: MerchantStoreStatus.notFound)
              : MerchantStoreState(
                  status: MerchantStoreStatus.ready,
                  tenant: tenant,
                );
      }
    });
