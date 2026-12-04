import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:multistore_app/features/merchant_branding/merchant_branding.dart';
import 'package:multistore_app/features/merchant_logo/application/merchant_logo_providers.dart';
import 'package:multistore_app/features/merchant_media/merchant_media.dart';
import 'package:multistore_app/l10n/generated/app_localizations.dart';

/// The store logo section of the Branding screen (IP-7 M7): current logo,
/// pick, preview, upload (which replaces), remove, retry. The backend is the
/// authority: a write is announced only after its own 2xx answer, a refused
/// file or a failed write shows its own reason, a recoverable failure keeps
/// the selected image, and a failed replace keeps the current logo.
///
/// Upload needs an existing branding record (the backend answers
/// BRANDING_REQUIRED otherwise); with no record the section asks the
/// merchant to save the branding first.
class MerchantLogoSection extends ConsumerWidget {
  const MerchantLogoSection({super.key, required this.tenantCode});

  final String tenantCode;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(merchantLogoProvider(tenantCode));
    final hasRecord =
        ref.watch(merchantBrandingProvider(tenantCode)).branding != null;
    final theme = Theme.of(context);
    final children = <Widget>[
      Text(
        l10n.merchantLogoTitle,
        key: const Key('logoTitle'),
        style: theme.textTheme.titleMedium,
      ),
      const SizedBox(height: 8),
    ];
    switch (state.status) {
      case MerchantLogoStatus.idle || MerchantLogoStatus.accessRevoked:
        children.add(const SizedBox.shrink(key: Key('logoIdle')));
      case MerchantLogoStatus.loading:
        children.add(
          Text(l10n.merchantMediaLoading, key: const Key('logoLoading')),
        );
      case MerchantLogoStatus.ready:
        children.addAll(_ready(context, ref, l10n, state, hasRecord));
    }
    return Column(
      key: const Key('logoSection'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: children,
    );
  }

  List<Widget> _ready(
    BuildContext context,
    WidgetRef ref,
    AppLocalizations l10n,
    MerchantLogoState state,
    bool hasRecord,
  ) {
    final notifier = ref.read(merchantLogoProvider(tenantCode).notifier);
    final canAct = hasRecord && !state.busy;
    final out = <Widget>[];
    if (!hasRecord) {
      out.add(
        Text(
          l10n.merchantLogoNeedsBranding,
          key: const Key('logoNeedsBranding'),
        ),
      );
      return out;
    }
    // The current logo (persistent slot: a removal leaves the empty state
    // with its own pick affordance, UI-006).
    if (state.logoId != null) {
      out.add(_currentLogo(context, l10n, state, notifier, canAct));
    } else if (state.pending == null) {
      out.add(Text(l10n.merchantLogoEmpty, key: const Key('logoEmpty')));
    }
    final pending = state.pending;
    if (pending != null) {
      out.add(
        Card(
          key: const Key('logoPending'),
          child: Padding(
            padding: const EdgeInsetsDirectional.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  state.logoId == null
                      ? l10n.merchantLogoPendingTitle
                      : l10n.merchantLogoPendingReplaceTitle,
                ),
                const SizedBox(height: 8),
                SizedBox(
                  height: 120,
                  child: Image.memory(
                    pending.bytes,
                    key: const Key('logoPendingPreview'),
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
                      key: const Key('logoUpload'),
                      onPressed: !state.busy
                          ? () => _submit(context, notifier, l10n)
                          : null,
                      child: Text(
                        state.actionFailure != null
                            ? l10n.retry
                            : l10n.merchantLogoUpload,
                      ),
                    ),
                    TextButton(
                      key: const Key('logoDiscard'),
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
      out
        ..add(
          Text(
            state.operation == LogoOperation.upload
                ? l10n.merchantLogoUploading
                : l10n.merchantLogoRemoving,
            key: const Key('logoBusyLabel'),
          ),
        )
        ..add(
          LinearProgressIndicator(
            key: const Key('logoProgress'),
            value: state.operation == LogoOperation.upload
                ? state.progress
                : null,
          ),
        );
      if (state.operation == LogoOperation.upload) {
        out.add(
          TextButton(
            key: const Key('logoCancel'),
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
            key: const Key('logoActionError'),
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        ),
      );
    }
    if (pending == null) {
      out.add(
        Padding(
          padding: const EdgeInsetsDirectional.only(top: 8),
          child: OutlinedButton(
            key: const Key('logoPick'),
            onPressed: canAct ? () => _pick(context, notifier, l10n) : null,
            child: Text(
              state.logoId == null
                  ? l10n.merchantLogoAdd
                  : l10n.merchantLogoReplace,
            ),
          ),
        ),
      );
    }
    return out;
  }

  Widget _currentLogo(
    BuildContext context,
    AppLocalizations l10n,
    MerchantLogoState state,
    MerchantLogoNotifier notifier,
    bool canAct,
  ) {
    final bytes = state.logoBytes;
    final Widget image;
    if (bytes != null) {
      image = Image.memory(
        bytes,
        key: const Key('logoImage'),
        height: 96,
        fit: BoxFit.contain,
        semanticLabel: l10n.merchantLogoImageLabel,
        errorBuilder: (_, _, _) => const Icon(Icons.broken_image_outlined),
      );
    } else if (state.logoFailed) {
      image = IconButton(
        key: const Key('logoImageRetry'),
        tooltip: l10n.merchantMediaImageUnavailable,
        icon: const Icon(Icons.refresh),
        onPressed: notifier.retryBytes,
      );
    } else {
      image = const SizedBox(
        height: 96,
        child: Center(child: Icon(Icons.image_outlined)),
      );
    }
    return Card(
      key: const Key('logoCurrent'),
      child: Padding(
        padding: const EdgeInsetsDirectional.all(12),
        child: Row(
          children: [
            SizedBox(width: 96, height: 96, child: Center(child: image)),
            const SizedBox(width: 12),
            Expanded(
              child: Wrap(
                spacing: 8,
                children: [
                  TextButton(
                    key: const Key('logoRemove'),
                    onPressed: canAct
                        ? () => _remove(context, notifier, l10n)
                        : null,
                    child: Text(l10n.merchantLogoRemove),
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
      _snack(context, successText, key: const Key('logoSuccessSnack'));
      return;
    }
    if (result.issue != null) {
      _snack(
        context,
        mediaIssueText(l10n, result.issue!),
        key: const Key('logoIssueSnack'),
      );
    } else if (result.pickerUnavailable) {
      _snack(context, l10n.merchantMediaPickerUnavailable);
    }
  }

  Future<void> _pick(
    BuildContext context,
    MerchantLogoNotifier notifier,
    AppLocalizations l10n,
  ) async {
    final result = await notifier.pick();
    if (!context.mounted) return;
    // Selecting only previews; success is reported by the upload itself.
    if (result.ok) return;
    _report(context, l10n, result, '');
  }

  Future<void> _submit(
    BuildContext context,
    MerchantLogoNotifier notifier,
    AppLocalizations l10n,
  ) async {
    final result = await notifier.submit();
    if (!context.mounted) return;
    _report(context, l10n, result, l10n.merchantLogoUploaded);
  }

  Future<void> _remove(
    BuildContext context,
    MerchantLogoNotifier notifier,
    AppLocalizations l10n,
  ) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(l10n.merchantLogoRemoveConfirmTitle),
        content: Text(l10n.merchantLogoRemoveConfirmMessage),
        actions: [
          TextButton(
            key: const Key('logoRemoveCancel'),
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(l10n.merchantProductCancel),
          ),
          FilledButton(
            key: const Key('logoRemoveConfirm'),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(l10n.merchantLogoRemove),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    final result = await notifier.remove();
    if (!context.mounted) return;
    _report(context, l10n, result, l10n.merchantLogoRemoved);
  }
}
