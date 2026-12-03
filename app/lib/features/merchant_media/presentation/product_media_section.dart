import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:multistore_app/features/merchant_media/application/merchant_media_providers.dart';
import 'package:multistore_app/features/merchant_media/domain/merchant_media.dart';
import 'package:multistore_app/features/merchant_media/presentation/media_texts.dart';
import 'package:multistore_app/l10n/generated/app_localizations.dart';

/// The image section of the product details screen (IP-7 M4): pick, preview,
/// upload, replace and delete. The backend is the authority: a write is
/// announced only after its own 2xx answer, a refused file or a failed write
/// shows its own reason, and a recoverable failure keeps the selected image.
///
/// [editable] is true for a DRAFT product only (the backend refuses media
/// changes on a PUBLISHED one with 409 and the answer is handled either way).
/// [locked] disables the actions while another product write is running.
/// [onChanged] runs after a confirmed write; [onProductStale] when the answer
/// says the product on screen is out of date (published meanwhile, gone).
class ProductMediaSection extends ConsumerWidget {
  const ProductMediaSection({
    super.key,
    required this.tenantCode,
    required this.productId,
    required this.editable,
    this.locked = false,
    this.onChanged,
    this.onProductStale,
  });

  final String tenantCode;
  final String productId;
  final bool editable;
  final bool locked;
  final VoidCallback? onChanged;
  final VoidCallback? onProductStale;

  MediaRef get _key => MediaRef(tenantCode, productId);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(merchantMediaProvider(_key));
    final theme = Theme.of(context);
    final children = <Widget>[
      Text(
        l10n.merchantMediaTitle,
        key: const Key('mediaTitle'),
        style: theme.textTheme.titleMedium,
      ),
      const SizedBox(height: 8),
    ];
    switch (state.status) {
      case MerchantMediaStatus.idle ||
          MerchantMediaStatus.loading ||
          MerchantMediaStatus.accessRevoked:
        children.add(
          Text(l10n.merchantMediaLoading, key: const Key('mediaLoading')),
        );
      case MerchantMediaStatus.error:
        children
          ..add(
            Text(
              mediaFailureText(l10n, state.failure!),
              key: const Key('mediaListError'),
            ),
          )
          ..add(
            TextButton(
              key: const Key('mediaListRetry'),
              onPressed: ref.read(merchantMediaProvider(_key).notifier).load,
              child: Text(l10n.retry),
            ),
          );
      case MerchantMediaStatus.ready:
        children.addAll(_ready(context, ref, l10n, state));
    }
    return Column(
      key: const Key('mediaSection'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: children,
    );
  }

  List<Widget> _ready(
    BuildContext context,
    WidgetRef ref,
    AppLocalizations l10n,
    MerchantMediaState state,
  ) {
    final notifier = ref.read(merchantMediaProvider(_key).notifier);
    final canAct = editable && !locked && !state.busy;
    final out = <Widget>[];
    if (state.items.isEmpty && state.pending == null) {
      out.add(Text(l10n.merchantMediaEmpty, key: const Key('mediaEmpty')));
    }
    for (final item in state.items) {
      out.add(_tile(context, l10n, state, notifier, item, canAct));
    }
    final pending = state.pending;
    if (pending != null && editable) {
      out.add(
        Card(
          key: const Key('mediaPending'),
          child: Padding(
            padding: const EdgeInsetsDirectional.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  pending.isReplace
                      ? l10n.merchantMediaPendingReplaceTitle
                      : l10n.merchantMediaPendingTitle,
                ),
                const SizedBox(height: 8),
                SizedBox(
                  height: 160,
                  child: Image.memory(
                    pending.bytes,
                    key: const Key('mediaPendingPreview'),
                    fit: BoxFit.contain,
                    errorBuilder: (_, _, _) =>
                        Text(l10n.merchantMediaImageUnavailable),
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: [
                    FilledButton(
                      key: const Key('mediaUpload'),
                      onPressed: !state.busy && !locked
                          ? () => _submit(
                              context,
                              notifier,
                              l10n,
                              pending.isReplace,
                            )
                          : null,
                      child: Text(
                        state.actionFailure != null
                            ? l10n.retry
                            : l10n.merchantMediaUpload,
                      ),
                    ),
                    TextButton(
                      key: const Key('mediaDiscard'),
                      onPressed: !state.busy ? notifier.discardPending : null,
                      child: Text(l10n.merchantMediaDiscard),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
    }
    if (state.busy) {
      final label = switch (state.operation!) {
        MediaOperation.upload => l10n.merchantMediaUploading,
        MediaOperation.replace => l10n.merchantMediaReplacing,
        MediaOperation.delete => l10n.merchantMediaDeleting,
      };
      out
        ..add(Text(label, key: const Key('mediaBusyLabel')))
        ..add(
          LinearProgressIndicator(
            key: const Key('mediaProgress'),
            value: state.operation == MediaOperation.delete
                ? null
                : state.progress,
          ),
        );
      if (state.operation != MediaOperation.delete) {
        out.add(
          TextButton(
            key: const Key('mediaCancel'),
            onPressed: notifier.cancelOperation,
            child: Text(l10n.merchantMediaCancelUpload),
          ),
        );
      }
    }
    final failure = state.actionFailure;
    if (failure != null) {
      out.add(
        Padding(
          padding: const EdgeInsetsDirectional.only(top: 8),
          child: Text(
            mediaFailureText(l10n, failure),
            key: const Key('mediaActionError'),
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        ),
      );
    }
    if (!editable) {
      out.add(
        Text(l10n.merchantMediaReadOnly, key: const Key('mediaReadOnly')),
      );
    } else if (pending == null) {
      out.add(
        Padding(
          padding: const EdgeInsetsDirectional.only(top: 8),
          child: OutlinedButton(
            key: const Key('mediaAdd'),
            onPressed: canAct ? () => _pick(context, notifier, l10n) : null,
            child: Text(l10n.merchantMediaAdd),
          ),
        ),
      );
    }
    return out;
  }

  Widget _tile(
    BuildContext context,
    AppLocalizations l10n,
    MerchantMediaState state,
    MerchantMediaNotifier notifier,
    MerchantMedia item,
    bool canAct,
  ) {
    final bytes = state.images[item.id];
    final failed = state.imageFailed.contains(item.id);
    final Widget image;
    if (bytes != null) {
      image = Image.memory(
        bytes,
        key: Key('mediaImage_${item.id}'),
        width: 88,
        height: 88,
        fit: BoxFit.cover,
        semanticLabel: l10n.merchantMediaImageLabel,
        errorBuilder: (_, _, _) => Icon(
          Icons.broken_image_outlined,
          key: Key('mediaBroken_${item.id}'),
        ),
      );
    } else if (failed) {
      image = IconButton(
        key: Key('mediaImageRetry_${item.id}'),
        tooltip: l10n.merchantMediaImageUnavailable,
        icon: const Icon(Icons.refresh),
        onPressed: () => notifier.retryImage(item.id),
      );
    } else {
      image = const SizedBox(
        width: 88,
        height: 88,
        child: Center(child: Icon(Icons.image_outlined)),
      );
    }
    final working = state.busy && state.operationMediaId == item.id;
    return Card(
      key: Key('mediaItem_${item.id}'),
      child: Padding(
        padding: const EdgeInsetsDirectional.all(8),
        child: Row(
          children: [
            SizedBox(width: 88, height: 88, child: image),
            const SizedBox(width: 12),
            Expanded(
              child: Wrap(
                spacing: 8,
                children: [
                  if (editable)
                    OutlinedButton(
                      key: Key('mediaReplace_${item.id}'),
                      onPressed: canAct
                          ? () => _pick(
                              context,
                              notifier,
                              l10n,
                              replaceMediaId: item.id,
                            )
                          : null,
                      child: Text(l10n.merchantMediaReplace),
                    ),
                  if (editable)
                    TextButton(
                      key: Key('mediaDelete_${item.id}'),
                      onPressed: canAct && !working
                          ? () => _delete(context, notifier, l10n, item)
                          : null,
                      child: Text(l10n.merchantMediaDelete),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _snack(BuildContext context, String text, {Key? key}) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(key: key, content: Text(text)));
  }

  void _report(
    BuildContext context,
    AppLocalizations l10n,
    MediaActionResult result,
    String successText,
  ) {
    if (result.ignored) return;
    if (result.ok) {
      _snack(context, successText, key: const Key('mediaSuccessSnack'));
      onChanged?.call();
      return;
    }
    if (result.issue != null) {
      _snack(
        context,
        mediaIssueText(l10n, result.issue!),
        key: const Key('mediaIssueSnack'),
      );
    } else if (result.pickerUnavailable) {
      _snack(context, l10n.merchantMediaPickerUnavailable);
    } else if (result.failure != null) {
      if (result.failure!.productStale) onProductStale?.call();
    }
  }

  Future<void> _pick(
    BuildContext context,
    MerchantMediaNotifier notifier,
    AppLocalizations l10n, {
    String? replaceMediaId,
  }) async {
    final result = await notifier.pick(replaceMediaId: replaceMediaId);
    if (!context.mounted) return;
    // Selecting only previews; success is reported by the upload itself.
    if (result.ok) return;
    _report(context, l10n, result, '');
  }

  Future<void> _submit(
    BuildContext context,
    MerchantMediaNotifier notifier,
    AppLocalizations l10n,
    bool replacing,
  ) async {
    final result = await notifier.submit();
    if (!context.mounted) return;
    _report(
      context,
      l10n,
      result,
      replacing ? l10n.merchantMediaReplaced : l10n.merchantMediaUploaded,
    );
  }

  Future<void> _delete(
    BuildContext context,
    MerchantMediaNotifier notifier,
    AppLocalizations l10n,
    MerchantMedia item,
  ) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(l10n.merchantMediaDeleteConfirmTitle),
        content: Text(l10n.merchantMediaDeleteConfirmMessage),
        actions: [
          TextButton(
            key: const Key('mediaConfirmCancel'),
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(l10n.merchantProductCancel),
          ),
          FilledButton(
            key: const Key('mediaConfirmDelete'),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(l10n.merchantMediaDelete),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    final result = await notifier.delete(item.id);
    if (!context.mounted) return;
    _report(context, l10n, result, l10n.merchantMediaDeleted);
  }
}
