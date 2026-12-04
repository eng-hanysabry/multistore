import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:multistore_app/core/error/app_error.dart';
import 'package:multistore_app/core/network/providers.dart';
import 'package:multistore_app/core/branding/branding_revision.dart';
import 'package:multistore_app/features/merchant_access/merchant_access.dart';
import 'package:multistore_app/features/merchant_contact/data/merchant_contact_api.dart';
import 'package:multistore_app/features/merchant_contact/data/merchant_contact_repository_impl.dart';
import 'package:multistore_app/features/merchant_contact/domain/contact_failure.dart';
import 'package:multistore_app/features/merchant_contact/domain/merchant_contact.dart';
import 'package:multistore_app/features/merchant_contact/domain/merchant_contact_repository.dart';

/// Contact operations over the SHARED ApiClient and session (IP-7 M6): no
/// second HTTP client and no separate token store.
final merchantContactRepositoryProvider = Provider<MerchantContactRepository>(
  (ref) => MerchantContactRepositoryImpl(
    MerchantContactApi(ref.watch(apiClientProvider)),
  ),
);

enum MerchantContactStatus { idle, loading, ready, error, accessRevoked }

const Object _keep = Object();

class MerchantContactState {
  const MerchantContactState({
    required this.status,
    this.contact,
    this.failure,
    this.saving = false,
    this.saveFailure,
  });

  const MerchantContactState.idle() : this(status: MerchantContactStatus.idle);

  final MerchantContactStatus status;

  /// The record the backend confirmed. Null while loading, and also when the
  /// store has no contact yet ([status] is ready then).
  final MerchantContact? contact;

  /// Why the load failed.
  final ContactFailure? failure;

  final bool saving;

  /// Why the last save failed; cleared by the next save.
  final ContactFailure? saveFailure;

  MerchantContactState copyWith({
    MerchantContactStatus? status,
    Object? contact = _keep,
    Object? failure = _keep,
    bool? saving,
    Object? saveFailure = _keep,
  }) => MerchantContactState(
    status: status ?? this.status,
    contact: identical(contact, _keep)
        ? this.contact
        : contact as MerchantContact?,
    failure: identical(failure, _keep)
        ? this.failure
        : failure as ContactFailure?,
    saving: saving ?? this.saving,
    saveFailure: identical(saveFailure, _keep)
        ? this.saveFailure
        : saveFailure as ContactFailure?,
  );
}

/// Result of one save. [ok] is true only when the API confirmed it.
class ContactSaveResult {
  const ContactSaveResult.success(MerchantContact this.contact)
    : ok = true,
      failure = null,
      ignored = false;
  const ContactSaveResult.failed(ContactFailure this.failure)
    : ok = false,
      contact = null,
      ignored = false;

  /// A duplicate tap, a busy or not-ready screen, or invalid values (nothing
  /// was sent).
  const ContactSaveResult.ignored()
    : ok = false,
      contact = null,
      failure = null,
      ignored = true;

  final bool ok;
  final MerchantContact? contact;
  final ContactFailure? failure;
  final bool ignored;
}

/// The contact of ONE store. Like the other Merchant notifiers it asks
/// nothing until the shared tenant list confirms the store, and it is rebuilt
/// (dropping what it holds) when that confirmation changes or the screen is
/// left, so another store's contact is never shown. The backend is the
/// authority: the record always comes from a GET, a save is shown as done
/// only after its own 2xx answer, and nothing is changed optimistically.
class MerchantContactNotifier extends Notifier<MerchantContactState> {
  MerchantContactNotifier(this.tenantCode);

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

  MerchantContactRepository get _repo =>
      ref.read(merchantContactRepositoryProvider);

  @override
  MerchantContactState build() {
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
      return const MerchantContactState(
        status: MerchantContactStatus.accessRevoked,
      );
    }
    if (storeStatus != MerchantStoreStatus.ready) {
      return const MerchantContactState.idle();
    }
    if (_resolving == 0) {
      unawaited(Future<void>.microtask(() => load(auto: true)));
    }
    return const MerchantContactState(status: MerchantContactStatus.loading);
  }

  // ------------------------------------------------------------ failures

  Future<ContactFailure> _failureOf(Object error) async {
    _resolving++;
    try {
      return await _classify(error);
    } finally {
      _resolving--;
    }
  }

  /// Every tenant-bound failure goes through the shared
  /// [handleTenantRequestFailure]. Contact is one record of the tenant, so
  /// a 404 here is never "one item missing": any tenant-level failure is an
  /// access loss, and a tenant-list reload that did not answer is NOT a loss.
  Future<ContactFailure> _classify(Object error) async {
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
              ? const ContactFailure(ContactFailureKind.unexpected)
              : contactFailureFrom(reloadError);
        case MerchantTenantsStatus.loading || MerchantTenantsStatus.denied:
          return const ContactFailure(ContactFailureKind.unexpected);
      }
    }
    return contactFailureFrom(appError);
  }

  ContactFailure _confirmRevoked() {
    _revoked = true;
    return const ContactFailure(ContactFailureKind.accessRevoked);
  }

  void _setRevoked() {
    if (!_live) return;
    _epoch++;
    _loadGen++;
    state = const MerchantContactState(
      status: MerchantContactStatus.accessRevoked,
    );
  }

  // ---------------------------------------------------------------- load

  /// Loads the record (first load or user retry). The confirmed record stays
  /// visible while a reload runs.
  Future<void> load({bool auto = false}) async {
    if (!_live) return;
    final mine = ++_loadGen;
    if (state.status != MerchantContactStatus.ready) {
      state = state.copyWith(
        status: MerchantContactStatus.loading,
        failure: null,
      );
    }
    try {
      final contact = await _repo.get(tenantCode);
      if (!_live || mine != _loadGen) return;
      state = state.copyWith(
        status: MerchantContactStatus.ready,
        contact: contact,
        failure: null,
      );
    } catch (e) {
      if (!_live || mine != _loadGen) return;
      final failure = await _failureOf(e);
      if (!_live || mine != _loadGen) return;
      if (failure.kind == ContactFailureKind.accessRevoked) {
        _setRevoked();
        return;
      }
      if (state.status == MerchantContactStatus.ready) {
        // A reload failed: keep what is shown.
        return;
      }
      state = state.copyWith(
        status: MerchantContactStatus.error,
        failure: failure,
      );
    }
  }

  // ---------------------------------------------------------------- save

  /// Sends the FULL final state (PATCH replaces the whole object). Channels
  /// the user keeps are sent (edited or not); cleared channels are omitted,
  /// never null or empty. Invalid values and a second tap while one save runs
  /// are ignored (nothing is sent). The shown record changes only after the
  /// backend's own 2xx answer; a failure keeps it, and the caller keeps what
  /// the user typed.
  Future<ContactSaveResult> save(MerchantContact finalState) async {
    if (!_live || state.status != MerchantContactStatus.ready || state.saving) {
      return const ContactSaveResult.ignored();
    }
    if (!isContactValid(finalState)) return const ContactSaveResult.ignored();
    final epoch = _epoch;
    state = state.copyWith(saving: true, saveFailure: null);
    try {
      final saved = await _repo.replace(tenantCode, finalState);
      if (!_live || epoch != _epoch) {
        return const ContactSaveResult.failed(
          ContactFailure(ContactFailureKind.cancelled),
        );
      }
      state = state.copyWith(
        status: MerchantContactStatus.ready,
        contact: saved,
        saving: false,
        saveFailure: null,
      );
      // The public store view must show the saved values: refetch its profile
      // for THIS store only (the M5 per-store revision, no second cache).
      ref.read(brandingRevisionProvider(tenantCode).notifier).bump();
      return ContactSaveResult.success(saved);
    } catch (e) {
      if (!_live || epoch != _epoch) {
        return const ContactSaveResult.failed(
          ContactFailure(ContactFailureKind.cancelled),
        );
      }
      final failure = await _failureOf(e);
      if (failure.kind == ContactFailureKind.accessRevoked) {
        _setRevoked();
        return ContactSaveResult.failed(failure);
      }
      if (!_live) {
        return const ContactSaveResult.failed(
          ContactFailure(ContactFailureKind.cancelled),
        );
      }
      if (state.status == MerchantContactStatus.ready) {
        state = state.copyWith(saving: false, saveFailure: failure);
      }
      return ContactSaveResult.failed(failure);
    }
  }
}

final merchantContactProvider =
    NotifierProvider.family<
      MerchantContactNotifier,
      MerchantContactState,
      String
    >(MerchantContactNotifier.new);
