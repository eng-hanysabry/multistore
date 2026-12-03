import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:multistore_app/core/error/app_error.dart';
import 'package:multistore_app/core/network/providers.dart';
import 'package:multistore_app/features/merchant_access/merchant_access.dart';
import 'package:multistore_app/features/merchant_categories/merchant_categories.dart'
    show newIdempotencyKey;
import 'package:multistore_app/features/merchant_media/application/lost_pick_recovery.dart';
import 'package:multistore_app/features/merchant_media/application/image_source_provider.dart';
import 'package:multistore_app/features/merchant_media/data/merchant_media_api.dart';
import 'package:multistore_app/features/merchant_media/data/merchant_media_repository_impl.dart';
import 'package:multistore_app/features/merchant_media/domain/image_validation.dart';
import 'package:multistore_app/features/merchant_media/domain/media_failure.dart';
import 'package:multistore_app/features/merchant_media/domain/merchant_media.dart';
import 'package:multistore_app/features/merchant_media/domain/merchant_media_repository.dart';
import 'package:multistore_app/features/merchant_media/domain/operation_cancel.dart';
import 'package:multistore_app/features/merchant_media/domain/pending_image.dart';
import 'package:multistore_app/features/merchant_media/domain/pick_context.dart';
import 'package:multistore_app/features/merchant_media/domain/product_image_source.dart';

/// Image operations over the SHARED ApiClient and session (IP-7 M4): no
/// second HTTP client and no separate token store.
final merchantMediaRepositoryProvider = Provider<MerchantMediaRepository>(
  (ref) => MerchantMediaRepositoryImpl(
    MerchantMediaApi(ref.watch(apiClientProvider)),
  ),
);

/// Identifies the images of one product of one store: the provider key.
class MediaRef {
  const MediaRef(this.tenantCode, this.productId);

  final String tenantCode;
  final String productId;

  @override
  bool operator ==(Object other) =>
      other is MediaRef &&
      other.tenantCode == tenantCode &&
      other.productId == productId;

  @override
  int get hashCode => Object.hash(tenantCode, productId);
}

enum MerchantMediaStatus { idle, loading, ready, error, accessRevoked }

enum MediaOperation { upload, replace, delete }

/// Result of one user action. [ok] is true only when the API confirmed it.
class MediaActionResult {
  const MediaActionResult.success([this.media])
    : ok = true,
      failure = null,
      issue = null,
      ignored = false,
      pickerUnavailable = false;
  const MediaActionResult.failed(MediaFailure this.failure)
    : ok = false,
      media = null,
      issue = null,
      ignored = false,
      pickerUnavailable = false;

  /// The file was refused locally; nothing was sent.
  const MediaActionResult.invalid(ImageIssue this.issue)
    : ok = false,
      media = null,
      failure = null,
      ignored = false,
      pickerUnavailable = false;

  /// A duplicate tap, a busy screen or a cancelled picker: nothing is
  /// reported.
  const MediaActionResult.ignored()
    : ok = false,
      media = null,
      failure = null,
      issue = null,
      ignored = true,
      pickerUnavailable = false;

  const MediaActionResult.pickerUnavailable()
    : ok = false,
      media = null,
      failure = null,
      issue = null,
      ignored = false,
      pickerUnavailable = true;

  final bool ok;
  final MerchantMedia? media;
  final MediaFailure? failure;
  final ImageIssue? issue;
  final bool ignored;
  final bool pickerUnavailable;
}

const Object _keep = Object();

class MerchantMediaState {
  const MerchantMediaState({
    required this.status,
    this.items = const <MerchantMedia>[],
    this.failure,
    this.operation,
    this.operationMediaId,
    this.progress,
    this.pending,
    this.actionFailure,
    this.images = const <String, Uint8List>{},
    this.imageFailed = const <String>{},
  });

  const MerchantMediaState.idle() : this(status: MerchantMediaStatus.idle);

  final MerchantMediaStatus status;
  final List<MerchantMedia> items;

  /// Why the list could not be loaded.
  final MediaFailure? failure;

  /// The write in flight, if any, and the image it concerns (null for a new
  /// upload). [progress] is 0..1 while bytes are being sent.
  final MediaOperation? operation;
  final String? operationMediaId;
  final double? progress;

  /// The selected, validated, not yet uploaded image. It stays after a
  /// recoverable failure.
  final PendingImage? pending;

  /// Why the last write failed (shown with a retry); cleared by the next one.
  final MediaFailure? actionFailure;

  /// Thumbnail bytes by media id, fetched through the tenant-scoped API path.
  final Map<String, Uint8List> images;
  final Set<String> imageFailed;

  bool get busy => operation != null;

  MerchantMediaState copyWith({
    MerchantMediaStatus? status,
    List<MerchantMedia>? items,
    Object? failure = _keep,
    Object? operation = _keep,
    Object? operationMediaId = _keep,
    Object? progress = _keep,
    Object? pending = _keep,
    Object? actionFailure = _keep,
    Map<String, Uint8List>? images,
    Set<String>? imageFailed,
  }) => MerchantMediaState(
    status: status ?? this.status,
    items: items ?? this.items,
    failure: identical(failure, _keep)
        ? this.failure
        : failure as MediaFailure?,
    operation: identical(operation, _keep)
        ? this.operation
        : operation as MediaOperation?,
    operationMediaId: identical(operationMediaId, _keep)
        ? this.operationMediaId
        : operationMediaId as String?,
    progress: identical(progress, _keep) ? this.progress : progress as double?,
    pending: identical(pending, _keep)
        ? this.pending
        : pending as PendingImage?,
    actionFailure: identical(actionFailure, _keep)
        ? this.actionFailure
        : actionFailure as MediaFailure?,
    images: images ?? this.images,
    imageFailed: imageFailed ?? this.imageFailed,
  );
}

/// The images of ONE product of ONE store. Like the product notifiers it asks
/// nothing until the shared tenant list confirms the store, and it is rebuilt
/// (dropping every image and every selected file in memory) when that
/// confirmation changes or the screen is left, so another store's media is
/// never shown. The backend is the authority: the list always comes from a
/// GET, a write is shown as done only after its own 2xx answer, and nothing is
/// changed optimistically.
class MerchantMediaNotifier extends Notifier<MerchantMediaState> {
  MerchantMediaNotifier(MediaRef key)
    : tenantCode = key.tenantCode,
      productId = key.productId;

  final String tenantCode;
  final String productId;

  bool _disposed = false;

  /// Bumped on build and dispose: a write that finishes after that is stale.
  int _epoch = 0;

  /// Bumped by every list load: only the newest answer is used.
  int _loadGen = 0;
  int _selection = 0;
  final Map<String, String> _keys = <String, String>{};
  OperationCancel? _cancel;

  /// Set once access to this store is confirmed lost. It survives the rebuild
  /// the tenant-list reload causes, so a refused store is never reloaded in a
  /// loop.
  bool _revoked = false;

  /// Set once the list answered 404 for this product with the store still
  /// listed. The tenant-list reload that confirmed it rebuilds this notifier;
  /// without this flag the rebuild would reload, fail and reload again.
  /// An explicit retry (`load`) clears it.
  bool _missing = false;

  /// Failures being classified right now (see the M3 F-1 rule): a rebuild
  /// during that time must not start another load.
  int _resolving = 0;

  bool get _live => !_disposed;

  MerchantMediaRepository get _repo =>
      ref.read(merchantMediaRepositoryProvider);

  @override
  MerchantMediaState build() {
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
    // A recovered image arrives after startup recovery finished; take it over
    // as soon as this product is loaded and confirmed.
    ref.listen(lostPickRecoveryProvider, (_, _) => _adoptRecovered());
    if (_revoked) {
      return const MerchantMediaState(
        status: MerchantMediaStatus.accessRevoked,
      );
    }
    if (storeStatus != MerchantStoreStatus.ready) {
      return const MerchantMediaState.idle();
    }
    if (_missing) {
      return const MerchantMediaState(
        status: MerchantMediaStatus.error,
        failure: MediaFailure(MediaFailureKind.notFound),
      );
    }
    if (_resolving == 0) {
      unawaited(Future<void>.microtask(() => load(auto: true)));
    }
    return const MerchantMediaState(status: MerchantMediaStatus.loading);
  }

  // ------------------------------------------------------------ failures

  Future<MediaFailure> _failureOf(
    Object error, {
    required bool itemLevel,
    bool cancelled = false,
  }) async {
    if (cancelled) return const MediaFailure(MediaFailureKind.cancelled);
    _resolving++;
    try {
      return await _classify(error, itemLevel: itemLevel);
    } finally {
      _resolving--;
    }
  }

  /// Same decision table as the product notifiers (the M2 F-1 rule): every
  /// tenant-bound failure goes through the shared [handleTenantRequestFailure];
  /// a 404 on ONE product/image with the store still listed is Not Found, any
  /// other tenant-level failure is an access loss, and a reload that did not
  /// answer is NOT a loss.
  Future<MediaFailure> _classify(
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
    state = const MerchantMediaState(status: MerchantMediaStatus.accessRevoked);
  }

  // ---------------------------------------------------------------- list

  /// Loads the list (user retry or refresh). The previous items stay visible
  /// while a reload runs after a write; the first load shows loading.
  Future<void> load({bool auto = false}) async {
    if (!_live) return;
    if (auto && _missing) return;
    _missing = false;
    final mine = ++_loadGen;
    if (state.status != MerchantMediaStatus.ready) {
      state = state.copyWith(
        status: MerchantMediaStatus.loading,
        failure: null,
      );
    }
    try {
      final items = await _repo.list(tenantCode, productId);
      if (!_live || mine != _loadGen) return;
      _applyList(items);
    } catch (e) {
      if (!_live || mine != _loadGen) return;
      final failure = await _failureOf(e, itemLevel: true);
      if (!_live || mine != _loadGen) return;
      if (failure.kind == MediaFailureKind.accessRevoked) {
        _setRevoked();
        return;
      }
      if (state.status == MerchantMediaStatus.ready &&
          failure.kind != MediaFailureKind.notFound) {
        // A background reload after a write failed: keep what is shown.
        return;
      }
      _missing = failure.kind == MediaFailureKind.notFound;
      state = state.copyWith(
        status: MerchantMediaStatus.error,
        failure: failure,
      );
    }
  }

  void _applyList(List<MerchantMedia> items) {
    final ids = items.map((m) => m.id).toSet();
    final images = <String, Uint8List>{
      for (final e in state.images.entries)
        if (ids.contains(e.key)) e.key: e.value,
    };
    var pending = state.pending;
    if (pending != null &&
        pending.isReplace &&
        !ids.contains(pending.replaceMediaId)) {
      // The image this file was meant to replace is gone.
      pending = null;
    }
    state = state.copyWith(
      status: MerchantMediaStatus.ready,
      items: items,
      failure: null,
      images: images,
      imageFailed: <String>{},
      pending: pending,
    );
    unawaited(_loadThumbnails());
    _adoptRecovered();
  }

  /// Takes over the image recovered after an Android restart, but only for
  /// THIS store and product, only while the store is confirmed (this notifier
  /// is ready), only if it is not expired and, for a replace, only if the image
  /// to replace still exists. It becomes the pending image: the user still
  /// presses Upload.
  void _adoptRecovered() {
    if (!_live ||
        state.status != MerchantMediaStatus.ready ||
        state.busy ||
        state.pending != null) {
      return;
    }
    final recovery = ref.read(lostPickRecoveryProvider.notifier);
    final pick = ref.read(lostPickRecoveryProvider).pick;
    if (pick == null || !pick.matches(tenantCode, productId)) return;
    final replaceId = pick.context.replaceMediaId;
    if (replaceId != null && !state.items.any((m) => m.id == replaceId)) {
      recovery.consume(problem: LostPickProblem.contextInvalid);
      return;
    }
    if (pick.context.isExpired(ref.read(mediaClockProvider)())) {
      recovery.consume(problem: LostPickProblem.noContext);
      return;
    }
    if (validateImage(pick.bytes.length, pick.bytes) != null) {
      recovery.consume(problem: LostPickProblem.unusableFile);
      return;
    }
    state = state.copyWith(
      pending: PendingImage(
        id: ++_selection,
        bytes: pick.bytes,
        kind: sniffImageKind(pick.bytes)!,
        replaceMediaId: replaceId,
      ),
      actionFailure: null,
    );
    recovery.consume();
  }

  Future<void> _loadThumbnails() async {
    final epoch = _epoch;
    for (final item in List<MerchantMedia>.of(state.items)) {
      if (!_live || epoch != _epoch) return;
      if (state.images.containsKey(item.id)) continue;
      await _loadThumbnail(item.id, epoch);
    }
  }

  Future<void> _loadThumbnail(String mediaId, int epoch) async {
    try {
      final bytes = await _repo.thumbnail(tenantCode, productId, mediaId);
      if (!_live || epoch != _epoch) return;
      if (!state.items.any((m) => m.id == mediaId)) return;
      state = state.copyWith(
        images: {...state.images, mediaId: bytes},
        imageFailed: {...state.imageFailed}..remove(mediaId),
      );
    } catch (e) {
      if (!_live || epoch != _epoch) return;
      final failure = await _failureOf(e, itemLevel: true);
      if (!_live || epoch != _epoch) return;
      if (failure.kind == MediaFailureKind.accessRevoked) {
        _setRevoked();
        return;
      }
      state = state.copyWith(imageFailed: {...state.imageFailed, mediaId});
    }
  }

  /// Retries the thumbnail of one image after a failed fetch.
  Future<void> retryImage(String mediaId) async {
    if (!_live || state.status != MerchantMediaStatus.ready) return;
    state = state.copyWith(
      imageFailed: {...state.imageFailed}..remove(mediaId),
    );
    await _loadThumbnail(mediaId, _epoch);
  }

  // ----------------------------------------------------------- selection

  /// Opens the gallery. A picked file is validated (size, then the format
  /// sniffed from its bytes) before it can become [MerchantMediaState.pending];
  /// nothing is uploaded until [submit].
  Future<MediaActionResult> pick({String? replaceMediaId}) async {
    if (state.status != MerchantMediaStatus.ready || state.busy) {
      return const MediaActionResult.ignored();
    }
    final recovery = ref.read(lostPickRecoveryProvider.notifier);
    // Android may kill the app while the gallery is open: keep the context
    // (not the file) so a restart can still place the image.
    await recovery.remember(
      PickContext(
        tenantCode: tenantCode,
        productId: productId,
        replaceMediaId: replaceMediaId,
        startedAt: ref.read(mediaClockProvider)(),
      ),
    );
    final outcome = await ref
        .read(productImageSourceProvider)
        .pickFromGallery();
    await recovery.forget();
    if (!_live) return const MediaActionResult.ignored();
    switch (outcome.status) {
      case PickStatus.cancelled:
        return const MediaActionResult.ignored();
      case PickStatus.tooLarge:
        return const MediaActionResult.invalid(ImageIssue.tooLarge);
      case PickStatus.unavailable:
        return const MediaActionResult.pickerUnavailable();
      case PickStatus.picked:
        return select(outcome.bytes!, replaceMediaId: replaceMediaId);
    }
  }

  /// Validates [bytes] and keeps them as the pending image.
  MediaActionResult select(Uint8List bytes, {String? replaceMediaId}) {
    if (state.status != MerchantMediaStatus.ready || state.busy) {
      return const MediaActionResult.ignored();
    }
    final issue = validateImage(bytes.length, bytes);
    if (issue != null) return MediaActionResult.invalid(issue);
    if (replaceMediaId != null &&
        !state.items.any((m) => m.id == replaceMediaId)) {
      return const MediaActionResult.ignored();
    }
    state = state.copyWith(
      pending: PendingImage(
        id: ++_selection,
        bytes: bytes,
        kind: sniffImageKind(bytes)!,
        replaceMediaId: replaceMediaId,
      ),
      actionFailure: null,
    );
    return const MediaActionResult.success();
  }

  void discardPending() {
    if (!_live || state.busy) return;
    state = state.copyWith(pending: null, actionFailure: null);
  }

  /// Cancels the upload in flight. The outcome is then unknown, so the list is
  /// reloaded from the backend and the selected image is kept.
  void cancelOperation() => _cancel?.cancel();

  // -------------------------------------------------------------- writes

  void _progress(int sent, int total, int mine) {
    if (!_live || mine != _epoch || total <= 0) return;
    state = state.copyWith(progress: (sent / total).clamp(0.0, 1.0));
  }

  /// Uploads (or replaces with) the pending image. One Idempotency-Key per
  /// selection: reused while the outcome is unknown or the request was rate
  /// limited, dropped after any definitive answer.
  Future<MediaActionResult> submit() async {
    final pending = state.pending;
    if (state.status != MerchantMediaStatus.ready ||
        state.busy ||
        pending == null) {
      return const MediaActionResult.ignored();
    }
    final replace = pending.isReplace;
    final cancel = OperationCancel();
    _cancel = cancel;
    state = state.copyWith(
      operation: replace ? MediaOperation.replace : MediaOperation.upload,
      operationMediaId: pending.replaceMediaId,
      progress: 0.0,
      actionFailure: null,
    );
    final mine = _epoch;
    final intent = 'upload:${pending.id}';
    try {
      final MerchantMedia media;
      if (replace) {
        media = await _repo.replace(
          tenantCode,
          productId,
          pending.replaceMediaId!,
          bytes: pending.bytes,
          kind: pending.kind,
          onProgress: (s, t) => _progress(s, t, mine),
          cancel: cancel,
        );
      } else {
        media = await _repo.upload(
          tenantCode,
          productId,
          bytes: pending.bytes,
          kind: pending.kind,
          idempotencyKey: _keys.putIfAbsent(intent, newIdempotencyKey),
          onProgress: (s, t) => _progress(s, t, mine),
          cancel: cancel,
        );
      }
      _keys.remove(intent);
      _cancel = null;
      if (_live && mine == _epoch) {
        final items = List<MerchantMedia>.of(state.items);
        final at = items.indexWhere((m) => m.id == media.id);
        if (at >= 0) {
          items[at] = media;
        } else {
          items.add(media);
        }
        state = state.copyWith(
          items: items,
          images: {...state.images}..remove(media.id),
          imageFailed: {...state.imageFailed}..remove(media.id),
          operation: null,
          operationMediaId: null,
          progress: null,
          pending: null,
        );
        unawaited(_loadThumbnails());
        unawaited(load());
      }
      return MediaActionResult.success(media);
    } catch (e) {
      return _writeFailed(
        e,
        intent: intent,
        mine: mine,
        cancelled: cancel.isCancelled,
        keepPending: true,
      );
    }
  }

  /// Deletes one image. The list changes only after the API confirmed it.
  Future<MediaActionResult> delete(String mediaId) async {
    if (state.status != MerchantMediaStatus.ready ||
        state.busy ||
        !state.items.any((m) => m.id == mediaId)) {
      return const MediaActionResult.ignored();
    }
    state = state.copyWith(
      operation: MediaOperation.delete,
      operationMediaId: mediaId,
      progress: null,
      actionFailure: null,
    );
    final mine = _epoch;
    final intent = 'delete:$mediaId';
    try {
      await _repo.delete(
        tenantCode,
        productId,
        mediaId,
        idempotencyKey: _keys.putIfAbsent(intent, newIdempotencyKey),
      );
      _keys.remove(intent);
      if (_live && mine == _epoch) {
        state = state.copyWith(
          items: state.items.where((m) => m.id != mediaId).toList(),
          images: {...state.images}..remove(mediaId),
          imageFailed: {...state.imageFailed}..remove(mediaId),
          operation: null,
          operationMediaId: null,
          pending: state.pending?.replaceMediaId == mediaId
              ? null
              : state.pending,
        );
        unawaited(load());
      }
      return const MediaActionResult.success();
    } catch (e) {
      return _writeFailed(
        e,
        intent: intent,
        mine: mine,
        cancelled: false,
        keepPending: true,
      );
    }
  }

  Future<MediaActionResult> _writeFailed(
    Object error, {
    required String intent,
    required int mine,
    required bool cancelled,
    required bool keepPending,
  }) async {
    final failure = await _failureOf(
      error,
      itemLevel: true,
      cancelled: cancelled,
    );
    if (failure.definitive) _keys.remove(intent);
    _cancel = null;
    if (failure.kind == MediaFailureKind.accessRevoked) {
      _setRevoked();
      return MediaActionResult.failed(failure);
    }
    if (_live && mine == _epoch) {
      // A recoverable failure keeps the selected image; a refused file is
      // dropped because sending it again cannot work.
      state = state.copyWith(
        operation: null,
        operationMediaId: null,
        progress: null,
        actionFailure: failure,
        pending: keepPending && !failure.fileRefused ? state.pending : null,
      );
      if (failure.needsReload) unawaited(load());
    }
    return MediaActionResult.failed(failure);
  }
}

final merchantMediaProvider = NotifierProvider.autoDispose
    .family<MerchantMediaNotifier, MerchantMediaState, MediaRef>(
      MerchantMediaNotifier.new,
    );
