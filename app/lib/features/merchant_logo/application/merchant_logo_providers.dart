import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:multistore_app/core/branding/branding_revision.dart';
import 'package:multistore_app/core/error/app_error.dart';
import 'package:multistore_app/core/network/providers.dart';
import 'package:multistore_app/features/merchant_access/merchant_access.dart';
import 'package:multistore_app/features/merchant_branding/merchant_branding.dart';
import 'package:multistore_app/features/merchant_categories/merchant_categories.dart'
    show newIdempotencyKey;
import 'package:multistore_app/features/merchant_logo/data/merchant_logo_api.dart';
import 'package:multistore_app/features/merchant_logo/data/merchant_logo_repository_impl.dart';
import 'package:multistore_app/features/merchant_logo/domain/merchant_logo_repository.dart';
import 'package:multistore_app/features/merchant_media/merchant_media.dart';

/// Logo operations over the SHARED ApiClient and session (IP-7 M7): no
/// second HTTP client and no separate token store.
final merchantLogoRepositoryProvider = Provider<MerchantLogoRepository>(
  (ref) =>
      MerchantLogoRepositoryImpl(MerchantLogoApi(ref.watch(apiClientProvider))),
);

enum MerchantLogoStatus { idle, loading, ready, accessRevoked }

enum LogoOperation { upload, remove }

const Object _keep = Object();

class MerchantLogoState {
  const MerchantLogoState({
    required this.status,
    this.logoId,
    this.logoBytes,
    this.logoFailed = false,
    this.pending,
    this.operation,
    this.progress,
    this.actionFailure,
  });

  const MerchantLogoState.idle() : this(status: MerchantLogoStatus.idle);

  final MerchantLogoStatus status;

  /// The media id of the confirmed current logo; null when the store has
  /// none. Source of truth: the merchant branding record (`logoMediaId`),
  /// and the upload's own 201 answer right after a confirmed upload.
  final String? logoId;

  /// The display-rendition bytes of the current logo; null while fetching
  /// or after a failed fetch (then [logoFailed] is true).
  final Uint8List? logoBytes;
  final bool logoFailed;

  /// The selected, validated, not yet uploaded image (M4 [PendingImage]).
  /// It stays after a recoverable failure so the user does not pick again.
  final PendingImage? pending;

  /// The write in flight, if any. [progress] is 0..1 while bytes are sent.
  final LogoOperation? operation;
  final double? progress;

  /// Why the last write failed (shown with a retry); cleared by the next one.
  final MediaFailure? actionFailure;

  bool get busy => operation != null;

  MerchantLogoState copyWith({
    MerchantLogoStatus? status,
    Object? logoId = _keep,
    Object? logoBytes = _keep,
    bool? logoFailed,
    Object? pending = _keep,
    Object? operation = _keep,
    Object? progress = _keep,
    Object? actionFailure = _keep,
  }) => MerchantLogoState(
    status: status ?? this.status,
    logoId: identical(logoId, _keep) ? this.logoId : logoId as String?,
    logoBytes: identical(logoBytes, _keep)
        ? this.logoBytes
        : logoBytes as Uint8List?,
    logoFailed: logoFailed ?? this.logoFailed,
    pending: identical(pending, _keep)
        ? this.pending
        : pending as PendingImage?,
    operation: identical(operation, _keep)
        ? this.operation
        : operation as LogoOperation?,
    progress: identical(progress, _keep) ? this.progress : progress as double?,
    actionFailure: identical(actionFailure, _keep)
        ? this.actionFailure
        : actionFailure as MediaFailure?,
  );
}

/// The store logo of ONE store (IP-7 M7). Same guards as the M4/M5/M6
/// notifiers: it asks nothing until the shared tenant list confirms the
/// store, it is rebuilt (dropping the bytes and the selected file in memory)
/// when that confirmation changes or the screen is left, and a write that
/// finishes after a rebuild or dispose applies nothing (epoch guard), so
/// another store's logo or a stale result is never shown.
///
/// The backend is the authority: whether a logo exists comes from the
/// merchant branding record (`logoMediaId`), the bytes always come from a
/// GET, and a write is shown as done only after its own 2xx answer. Upload
/// and attach are ONE backend call (the backend replaces any previous logo
/// in the same transaction), so there is no separate finalize step and no
/// success is announced before the 201. After a confirmed write the branding
/// record is reloaded and the M5 per-store revision is bumped, so the public
/// store view refetches THAT store only; no second cache is created.
///
/// Both writes are cancelled at the transport when this provider is rebuilt
/// or disposed. Cancellation does not prove the server did not apply the
/// write, so the outcome is treated as unknown: no success is reported, the
/// idempotency key is kept, and a write whose answer arrives after the
/// provider went stale applies nothing and reports cancelled instead of
/// success (M7 R-04).
class MerchantLogoNotifier extends Notifier<MerchantLogoState> {
  MerchantLogoNotifier(this.tenantCode);

  final String tenantCode;

  bool _disposed = false;

  /// Bumped on build and dispose: a write or fetch that finishes after that
  /// is stale.
  int _epoch = 0;

  /// Bumped by every bytes load: only the newest answer is used.
  int _loadGen = 0;
  int _selection = 0;
  final Map<String, String> _keys = <String, String>{};
  OperationCancel? _cancel;

  /// Set once access to this store is confirmed lost (the M4/M5 rule).
  bool _revoked = false;

  /// Failures being classified right now (the M3 F-1 rule): a rebuild during
  /// that time must not start another load.
  int _resolving = 0;

  /// The logo id whose bytes were fetched (or whose fetch failed), the bytes
  /// and the failure flag. Kept in fields (never read back from `state`) so
  /// [build] never touches an uninitialized state.
  String? _appliedLogoId;
  Uint8List? _appliedBytes;
  bool _appliedFailed = false;

  bool get _live => !_disposed;

  MerchantLogoRepository get _repo => ref.read(merchantLogoRepositoryProvider);

  @override
  MerchantLogoState build() {
    _disposed = false;
    _epoch++;
    ref.onDispose(() {
      _disposed = true;
      _epoch++;
      _cancel?.cancel();
    });
    final storeStatus = ref.watch(
      merchantStoreProvider(tenantCode).select((s) => s.status),
    );
    // Whether a logo exists is read from the branding record. Branding
    // saves do not rebuild this notifier (name and colors are not selected);
    // only a logoMediaId change (a confirmed logo write) does.
    final branding = ref.watch(
      merchantBrandingProvider(tenantCode)
          .select((s) => (s.status, s.branding?.logoMediaId)),
    );
    if (_revoked) {
      return const MerchantLogoState(status: MerchantLogoStatus.accessRevoked);
    }
    if (storeStatus != MerchantStoreStatus.ready ||
        branding.$1 != MerchantBrandingStatus.ready) {
      return const MerchantLogoState.idle();
    }
    final logoId = branding.$2;
    if (logoId == null) {
      // No logo: ready for a pick.
      _appliedLogoId = null;
      _appliedBytes = null;
      _appliedFailed = false;
      return const MerchantLogoState(status: MerchantLogoStatus.ready);
    }
    if (_appliedLogoId == logoId && (_appliedBytes != null || _appliedFailed)) {
      // Same logo already shown (or its fetch already failed): keep it.
      return MerchantLogoState(
        status: MerchantLogoStatus.ready,
        logoId: logoId,
        logoBytes: _appliedBytes,
        logoFailed: _appliedFailed,
      );
    }
    if (_resolving == 0) {
      unawaited(Future<void>.microtask(() => _loadBytes(logoId)));
    }
    return MerchantLogoState(
      status: MerchantLogoStatus.loading,
      logoId: logoId,
    );
  }

  // ------------------------------------------------------------ failures

  Future<MediaFailure> _failureOf(
    Object error, {
    bool cancelled = false,
  }) async {
    if (cancelled) return const MediaFailure(MediaFailureKind.cancelled);
    _resolving++;
    try {
      return await _classify(error);
    } finally {
      _resolving--;
    }
  }

  /// Same decision table as the M4 notifier (the M2 F-1 rule): every
  /// tenant-bound failure goes through the shared [handleTenantRequestFailure];
  /// a 404 with the store still listed is a missing logo, any other
  /// tenant-level failure is an access loss, and a reload that did not answer
  /// is NOT a loss.
  Future<MediaFailure> _classify(Object error) async {
    final appError = error is AppError ? error : const UnexpectedError();
    if (await handleTenantRequestFailure(ref, appError)) {
      final tenants = ref.read(merchantTenantsProvider);
      final direct403 = appError is ApiError && appError.status == 403;
      if (direct403 || tenants.accessRevoked) return _confirmRevoked();
      switch (tenants.status) {
        case MerchantTenantsStatus.ready:
          final isNotFound = appError is ApiError && appError.status == 404;
          final stillListed = tenants.tenantFor(tenantCode) != null;
          if (!(isNotFound && stillListed)) {
            return _confirmRevoked();
          }
        case MerchantTenantsStatus.error:
          final reloadError = tenants.error;
          return reloadError == null
              ? const MediaFailure(MediaFailureKind.unexpected)
              : mediaFailureFrom(reloadError);
        case MerchantTenantsStatus.loading || MerchantTenantsStatus.denied:
          return const MediaFailure(MediaFailureKind.unexpected);
      }
    }
    return mediaFailureFrom(appError);
  }

  MediaFailure _confirmRevoked() {
    _revoked = true;
    return const MediaFailure(MediaFailureKind.accessRevoked);
  }

  void _setRevoked() {
    if (!_live) return;
    _epoch++;
    _loadGen++;
    state = const MerchantLogoState(status: MerchantLogoStatus.accessRevoked);
  }

  // ------------------------------------------------------------ logo bytes

  /// Fetches the current logo bytes (first load or user retry after a failed
  /// fetch). Only the newest load applies.
  Future<void> _loadBytes(String logoId) async {
    if (!_live) return;
    final mine = ++_loadGen;
    try {
      final bytes = await _repo.logoBytes(tenantCode);
      if (!_live || mine != _loadGen) return;
      _appliedLogoId = logoId;
      _appliedBytes = bytes;
      _appliedFailed = false;
      state = MerchantLogoState(
        status: MerchantLogoStatus.ready,
        logoId: logoId,
        logoBytes: bytes,
        pending: state.pending,
        operation: state.operation,
        progress: state.progress,
        actionFailure: state.actionFailure,
      );
    } catch (e) {
      if (!_live || mine != _loadGen) return;
      final failure = await _failureOf(e);
      if (!_live || mine != _loadGen) return;
      if (failure.kind == MediaFailureKind.accessRevoked) {
        _setRevoked();
        return;
      }
      _appliedLogoId = logoId;
      _appliedBytes = null;
      _appliedFailed = true;
      state = MerchantLogoState(
        status: MerchantLogoStatus.ready,
        logoId: logoId,
        logoFailed: true,
        pending: state.pending,
        operation: state.operation,
        progress: state.progress,
        actionFailure: state.actionFailure,
      );
    }
  }

  /// Retries the logo bytes after a failed fetch.
  Future<void> retryBytes() async {
    if (!_live || state.status != MerchantLogoStatus.ready) return;
    final logoId = state.logoId;
    if (logoId == null || !state.logoFailed) return;
    state = state.copyWith(
      status: MerchantLogoStatus.loading,
      logoFailed: false,
    );
    await _loadBytes(logoId);
  }

  // ----------------------------------------------------------- selection

  /// Opens the gallery. A picked file is validated (size, then the format
  /// sniffed from its bytes) before it can become [MerchantLogoState.pending];
  /// nothing is uploaded until [submit]. Picking needs an existing branding
  /// record (the backend answers BRANDING_REQUIRED otherwise).
  Future<MediaActionResult> pick() async {
    if (state.status != MerchantLogoStatus.ready || state.busy) {
      return const MediaActionResult.ignored();
    }
    if (ref.read(merchantBrandingProvider(tenantCode)).branding == null) {
      return const MediaActionResult.ignored();
    }
    final outcome = await ref
        .read(productImageSourceProvider)
        .pickFromGallery();
    if (!_live) return const MediaActionResult.ignored();
    switch (outcome.status) {
      case PickStatus.cancelled:
        return const MediaActionResult.ignored();
      case PickStatus.tooLarge:
        return const MediaActionResult.invalid(ImageIssue.tooLarge);
      case PickStatus.unavailable:
        return const MediaActionResult.pickerUnavailable();
      case PickStatus.picked:
        return select(outcome.bytes!);
    }
  }

  /// Validates [bytes] and keeps them as the pending image.
  MediaActionResult select(Uint8List bytes) {
    if (state.status != MerchantLogoStatus.ready || state.busy) {
      return const MediaActionResult.ignored();
    }
    final issue = validateImage(bytes.length, bytes);
    if (issue != null) return MediaActionResult.invalid(issue);
    state = state.copyWith(
      pending: PendingImage(
        id: ++_selection,
        bytes: bytes,
        kind: sniffImageKind(bytes)!,
      ),
      actionFailure: null,
    );
    return const MediaActionResult.success();
  }

  void discardPending() {
    if (!_live || state.busy) return;
    state = state.copyWith(pending: null, actionFailure: null);
  }

  /// Cancels the write in flight (upload or remove). The outcome is then
  /// unknown, so the selected image and the current logo are kept and the
  /// user retries with the same idempotency key or reloads.
  void cancelOperation() => _cancel?.cancel();

  // -------------------------------------------------------------- writes

  void _progress(int sent, int total, int mine) {
    if (!_live || mine != _epoch || total <= 0) return;
    state = state.copyWith(progress: (sent / total).clamp(0.0, 1.0));
  }

  /// Reloads the branding record (the has-logo source of truth) and bumps the
  /// M5 per-store revision so the public store view refetches THIS store.
  /// Called only after the backend confirmed a logo write.
  void _afterConfirmedWrite() {
    unawaited(ref.read(merchantBrandingProvider(tenantCode).notifier).load());
    ref.read(brandingRevisionProvider(tenantCode).notifier).bump();
  }

  /// Uploads the pending image as the store logo (replacing any current one;
  /// the backend does that in the same call). One Idempotency-Key per
  /// selection: reused while the outcome is unknown or the request was rate
  /// limited, dropped after any definitive answer.
  Future<MediaActionResult> submit() async {
    final pending = state.pending;
    if (state.status != MerchantLogoStatus.ready ||
        state.busy ||
        pending == null) {
      return const MediaActionResult.ignored();
    }
    final cancel = OperationCancel();
    _cancel = cancel;
    state = state.copyWith(
      operation: LogoOperation.upload,
      progress: 0.0,
      actionFailure: null,
    );
    final mine = _epoch;
    final intent = 'logo-upload:${pending.id}';
    try {
      final logo = await _repo.upload(
        tenantCode,
        bytes: pending.bytes,
        kind: pending.kind,
        idempotencyKey: _keys.putIfAbsent(intent, newIdempotencyKey),
        onProgress: (s, t) => _progress(s, t, mine),
        cancel: cancel,
      );
      _keys.remove(intent);
      _cancel = null;
      if (_live && mine == _epoch) {
        // Confirmed: the 201 names the new current logo. It is shown from
        // its own GET (never the picked bytes), then the branding record and
        // the public store view are refreshed.
        _appliedLogoId = logo.id;
        _appliedBytes = null;
        _appliedFailed = false;
        state = state.copyWith(
          logoId: logo.id,
          logoBytes: null,
          logoFailed: false,
          operation: null,
          progress: null,
          pending: null,
        );
        unawaited(_loadBytes(logo.id));
        _afterConfirmedWrite();
        return const MediaActionResult.success();
      }
      // The 201 arrived after a rebuild or dispose made this write stale:
      // the server may have the logo, but it is not THIS provider's
      // success. Apply nothing and report the stale completion as
      // cancelled, so no success snackbar and no state or revision change
      // comes from an operation that no longer belongs here.
      return const MediaActionResult.failed(
        MediaFailure(MediaFailureKind.cancelled),
      );
    } catch (e) {
      return _writeFailed(
        e,
        intent: intent,
        mine: mine,
        cancelled: cancel.isCancelled,
      );
    }
  }

  /// Removes the current logo (the backend answers 204 also when there is
  /// none; the action only exists while a logo is shown). The current logo
  /// stays on screen until the backend confirms the removal. The request is
  /// cancelled at the transport when this provider is rebuilt or disposed
  /// (same [OperationCancel] wiring as the upload): the outcome is then
  /// UNKNOWN, because the server may have applied the delete, so the
  /// idempotency key is kept and the same key is reused by the retry.
  Future<MediaActionResult> remove() async {
    if (state.status != MerchantLogoStatus.ready ||
        state.busy ||
        state.logoId == null) {
      return const MediaActionResult.ignored();
    }
    final cancel = OperationCancel();
    _cancel = cancel;
    state = state.copyWith(
      operation: LogoOperation.remove,
      actionFailure: null,
    );
    final mine = _epoch;
    final intent = 'logo-remove:${state.logoId}';
    try {
      await _repo.remove(
        tenantCode,
        idempotencyKey: _keys.putIfAbsent(intent, newIdempotencyKey),
        cancel: cancel,
      );
      _keys.remove(intent);
      _cancel = null;
      if (_live && mine == _epoch) {
        _appliedLogoId = null;
        _appliedBytes = null;
        _appliedFailed = false;
        state = state.copyWith(
          logoId: null,
          logoBytes: null,
          logoFailed: false,
          operation: null,
        );
        _afterConfirmedWrite();
        return const MediaActionResult.success();
      }
      // The 204 arrived after a rebuild or dispose made this write stale:
      // the removal may well have happened server-side, but it is not THIS
      // provider's success. Apply nothing and report the stale completion
      // as cancelled, so no success snackbar and no state or revision
      // change comes from an operation that no longer belongs here.
      return const MediaActionResult.failed(
        MediaFailure(MediaFailureKind.cancelled),
      );
    } catch (e) {
      return _writeFailed(
        e,
        intent: intent,
        mine: mine,
        cancelled: cancel.isCancelled,
      );
    }
  }

  Future<MediaActionResult> _writeFailed(
    Object error, {
    required String intent,
    required int mine,
    required bool cancelled,
  }) async {
    final failure = await _failureOf(error, cancelled: cancelled);
    if (failure.definitive) _keys.remove(intent);
    _cancel = null;
    if (failure.kind == MediaFailureKind.accessRevoked) {
      _setRevoked();
      return MediaActionResult.failed(failure);
    }
    if (_live && mine == _epoch) {
      // A recoverable failure keeps the selected image and the CURRENT logo
      // (a failed replace never drops what the store has); a refused file is
      // dropped because sending it again cannot work.
      state = state.copyWith(
        operation: null,
        progress: null,
        actionFailure: failure,
        pending: failure.fileRefused ? null : state.pending,
      );
    }
    return MediaActionResult.failed(failure);
  }
}

final merchantLogoProvider = NotifierProvider.autoDispose
    .family<MerchantLogoNotifier, MerchantLogoState, String>(
      MerchantLogoNotifier.new,
    );
