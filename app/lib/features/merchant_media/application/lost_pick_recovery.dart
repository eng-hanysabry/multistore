import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:multistore_app/core/network/providers.dart';
import 'package:multistore_app/features/auth/auth.dart';
import 'package:multistore_app/features/merchant_access/merchant_access.dart';
import 'package:multistore_app/features/merchant_media/application/image_source_provider.dart';
import 'package:multistore_app/features/merchant_media/domain/image_validation.dart';
import 'package:multistore_app/features/merchant_media/domain/pick_context.dart';
import 'package:multistore_app/features/merchant_media/domain/product_image_source.dart';

/// The key of the one pick-context record.
const pickContextKey = 'multistore.media.pickContext.v1';

/// Clock for expiry. Tests override it.
final Provider<DateTime Function()> mediaClockProvider =
    Provider<DateTime Function()>((ref) => DateTime.now);

/// An image recovered after Android restarted the app while the gallery was
/// open. It lives in memory only and is tied to ONE store, product and
/// (optionally) image to replace. It is only ever shown as the pending image
/// of that product once the store is confirmed; it is never uploaded by
/// itself.
class RecoveredPick {
  const RecoveredPick({required this.context, required this.bytes});

  final PickContext context;
  final Uint8List bytes;

  bool matches(String tenantCode, String productId) =>
      context.tenantCode == tenantCode && context.productId == productId;
}

/// Why a lost pick could not be used. Shown once, in plain words.
enum LostPickProblem {
  /// The file was too large, not a supported image, or unreadable.
  unusableFile,

  /// The record that says where the pick belongs was missing or expired.
  noContext,

  /// The store or the image to replace is gone, or the session ended.
  contextInvalid,
}

class LostPickState {
  const LostPickState({this.pick, this.problem, this.noticePending = false});

  final RecoveredPick? pick;
  final LostPickProblem? problem;

  /// True until the shell has told the user about [pick] or [problem].
  final bool noticePending;

  static const none = LostPickState();
}

/// Startup recovery of a gallery pick lost to an Android activity restart
/// (image_picker README: the original Future never completes in the new
/// process; `retrieveLostData` returns the file once).
///
/// The context of every Android pick is saved BEFORE the gallery opens
/// ([remember]) and removed when the pick answers ([forget]). If the process
/// died in between, the record is still there on the next start.
class LostPickRecovery extends Notifier<LostPickState> {
  bool _started = false;

  @override
  LostPickState build() {
    // The session is the owner of the pick: a sign-out drops it.
    ref.listen(sessionControllerProvider, (_, next) => _enforceSession(next));
    // The store must still be listed for this user.
    ref.listen(merchantTenantsProvider, (_, next) {
      final pick = state.pick;
      if (pick == null || !next.isReady) return;
      if (next.tenantFor(pick.context.tenantCode) == null) {
        state = const LostPickState(
          problem: LostPickProblem.contextInvalid,
          noticePending: true,
        );
      }
    });
    return LostPickState.none;
  }

  /// Runs once per process, on Android only. Never throws and never blocks
  /// startup: every failure ends as "nothing recovered".
  Future<void> recoverOnce() async {
    if (_started) return;
    _started = true;
    await _recover();
    // The session may have settled while the plugin and storage were read:
    // check the state as it is NOW, not only on later changes.
    _enforceSession(ref.read(sessionControllerProvider));
  }

  /// Only a Merchant session may hold a recovered pick (or its notice). While
  /// startup restoration is still running the pick is kept, because the
  /// result may be a Merchant; the final Guest or Customer state drops it.
  void _enforceSession(SessionState session) {
    if (session.status == SessionStatus.restoring) return;
    if (session.isMerchant) return;
    if (state.pick != null || state.problem != null || state.noticePending) {
      state = LostPickState.none;
    }
  }

  Future<void> _recover() async {
    final source = ref.read(productImageSourceProvider);
    if (!source.supportsLostDataRecovery) return;
    final storage = ref.read(recordStorageProvider);
    PickContext? context;
    try {
      context = PickContext.decode(await storage.read(pickContextKey));
    } catch (_) {
      context = null;
    }
    PickOutcome outcome;
    try {
      outcome = await source.recoverLostPick();
    } catch (_) {
      outcome = const PickOutcome.unavailable();
    }
    // One time: whatever happened, the record is spent.
    try {
      await storage.delete(pickContextKey);
    } catch (_) {}
    switch (outcome.status) {
      case PickStatus.cancelled:
        return; // nothing was lost
      case PickStatus.tooLarge:
      case PickStatus.unavailable:
        state = const LostPickState(
          problem: LostPickProblem.unusableFile,
          noticePending: true,
        );
      case PickStatus.picked:
        final bytes = outcome.bytes!;
        if (validateImage(bytes.length, bytes) != null) {
          state = const LostPickState(
            problem: LostPickProblem.unusableFile,
            noticePending: true,
          );
          return;
        }
        final now = ref.read(mediaClockProvider)();
        if (context == null || context.isExpired(now)) {
          state = const LostPickState(
            problem: LostPickProblem.noContext,
            noticePending: true,
          );
          return;
        }
        state = LostPickState(
          pick: RecoveredPick(context: context, bytes: bytes),
          noticePending: true,
        );
    }
  }

  /// Saves where a pick is going, before the gallery opens (Android only).
  Future<void> remember(PickContext context) async {
    if (!ref.read(productImageSourceProvider).supportsLostDataRecovery) {
      return;
    }
    try {
      await ref
          .read(recordStorageProvider)
          .write(pickContextKey, context.encode());
    } catch (_) {}
  }

  /// The pick answered normally: nothing to recover.
  Future<void> forget() async {
    if (!ref.read(productImageSourceProvider).supportsLostDataRecovery) {
      return;
    }
    try {
      await ref.read(recordStorageProvider).delete(pickContextKey);
    } catch (_) {}
  }

  /// The product took the image over (or refused it): stop holding it.
  void consume({LostPickProblem? problem}) {
    state = problem == null
        ? LostPickState.none
        : LostPickState(problem: problem, noticePending: true);
  }

  void noticeShown() {
    if (!state.noticePending) return;
    state = LostPickState(pick: state.pick, problem: state.problem);
  }

  void discard() => state = LostPickState.none;
}

final lostPickRecoveryProvider =
    NotifierProvider<LostPickRecovery, LostPickState>(LostPickRecovery.new);
