import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:multistore_app/core/error/app_error.dart';
import 'package:multistore_app/core/network/providers.dart';
import 'package:multistore_app/core/routing/app_router.dart';
import 'package:multistore_app/design_system/components/state_views.dart';
import 'package:multistore_app/features/auth/auth.dart';
import 'package:multistore_app/features/merchant_access/merchant_access.dart';
import 'package:multistore_app/features/merchant_branding/application/merchant_branding_providers.dart';
import 'package:multistore_app/features/merchant_branding/domain/branding_failure.dart';
import 'package:multistore_app/features/merchant_branding/domain/merchant_branding.dart';
import 'package:multistore_app/features/merchant_branding/presentation/branding_texts.dart';
import 'package:multistore_app/features/merchant_logo/merchant_logo.dart';
import 'package:multistore_app/l10n/generated/app_localizations.dart';

/// Picker choices (a UI aid only: the merchant may type any `#RRGGBB`).
const List<String> brandingPaletteColors = [
  '#D32F2F',
  '#E64A19',
  '#F9A825',
  '#388E3C',
  '#00796B',
  '#1976D2',
  '#303F9F',
  '#7B1FA2',
  '#C2185B',
  '#455A64',
  '#212121',
  '#FFFFFF',
];

/// WCAG ratio a color needs against the white page to read as an accent.
const double brandingMinContrast = 3.0;

/// `/m/:tenantCode/branding` (IP-7 M5). Same gates as the other Merchant
/// screens: Loading (never Access Denied) while the session restores, no
/// record before the tenant list confirms the store, and a hand-off to store
/// selection as soon as access is lost.
class MerchantBrandingScreen extends ConsumerWidget {
  const MerchantBrandingScreen({super.key, required this.tenantCode});

  final String tenantCode;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final session = ref.watch(sessionControllerProvider);
    if (session.status == SessionStatus.restoring) return _loading(l10n);
    if (!session.isMerchant) {
      return MerchantAccessDeniedView(
        onBack: () => context.go(AppRoutes.entry),
      );
    }
    final store = ref.watch(merchantStoreProvider(tenantCode));
    switch (store.status) {
      case MerchantStoreStatus.denied:
        return MerchantAccessDeniedView(
          onBack: () => context.go(AppRoutes.entry),
        );
      case MerchantStoreStatus.loading:
        return _loading(l10n);
      case MerchantStoreStatus.notFound:
        return MerchantStoreUnavailableView(
          onBackToStores: () => context.go(AppRoutes.merchantStores),
        );
      case MerchantStoreStatus.error:
        final error = store.error ?? const UnexpectedError();
        if (isTenantAccessLoss(error)) {
          _goRevoked(context);
          return _loading(l10n);
        }
        return Scaffold(
          appBar: AppBar(title: Text(l10n.merchantBrandingTitle)),
          body: ErrorView(
            message: merchantErrorText(l10n, error),
            retryLabel: l10n.retry,
            onRetry: ref.read(merchantTenantsProvider.notifier).refresh,
          ),
        );
      case MerchantStoreStatus.ready:
        return _BrandingBody(tenantCode: tenantCode);
    }
  }

  Widget _loading(AppLocalizations l10n) => Scaffold(
    appBar: AppBar(title: Text(l10n.merchantBrandingTitle)),
    body: LoadingView(label: l10n.merchantBrandingLoading),
  );
}

void _goRevoked(BuildContext context) {
  WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!context.mounted) return;
    context.go(AppRoutes.merchantStoresRevokedPath);
  });
}

class _BrandingBody extends ConsumerWidget {
  const _BrandingBody({required this.tenantCode});

  final String tenantCode;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(merchantBrandingProvider(tenantCode));
    final notifier = ref.read(merchantBrandingProvider(tenantCode).notifier);
    if (state.status == MerchantBrandingStatus.accessRevoked) {
      _goRevoked(context);
      return Scaffold(
        appBar: AppBar(title: Text(l10n.merchantBrandingTitle)),
        body: LoadingView(label: l10n.merchantBrandingLoading),
      );
    }
    return Scaffold(
      appBar: AppBar(title: Text(l10n.merchantBrandingTitle)),
      body: switch (state.status) {
        MerchantBrandingStatus.idle || MerchantBrandingStatus.loading =>
          LoadingView(label: l10n.merchantBrandingLoading),
        MerchantBrandingStatus.error => ErrorView(
          key: const Key('brandingError'),
          message: brandingFailureText(
            l10n,
            state.failure ??
                const BrandingFailure(BrandingFailureKind.unexpected),
          ),
          retryLabel: l10n.retry,
          onRetry: notifier.load,
        ),
        MerchantBrandingStatus.accessRevoked => const SizedBox.shrink(),
        MerchantBrandingStatus.ready => _BrandingForm(
          // A different store (or a reload that changes the confirmed record
          // under a clean form) never reuses another store's typed values.
          key: ValueKey('branding-form-$tenantCode'),
          tenantCode: tenantCode,
        ),
      },
    );
  }
}

class _BrandingForm extends ConsumerStatefulWidget {
  const _BrandingForm({super.key, required this.tenantCode});

  final String tenantCode;

  @override
  ConsumerState<_BrandingForm> createState() => _BrandingFormState();
}

class _BrandingFormState extends ConsumerState<_BrandingForm> {
  late final TextEditingController _name;
  late final TextEditingController _primary;
  late final TextEditingController _secondary;
  bool _submitted = false;

  @override
  void initState() {
    super.initState();
    final saved = ref
        .read(merchantBrandingProvider(widget.tenantCode))
        .branding;
    _name = TextEditingController(text: saved?.displayName ?? '');
    _primary = TextEditingController(text: saved?.primaryColor ?? '');
    _secondary = TextEditingController(text: saved?.secondaryColor ?? '');
  }

  @override
  void dispose() {
    _name.dispose();
    _primary.dispose();
    _secondary.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _submitted = true);
    final name = _name.text;
    final primary = _primary.text.trim();
    final secondary = _secondary.text.trim();
    if (validateBrandingName(name) != null ||
        validatePrimaryColor(primary) != null ||
        validateSecondaryColor(secondary) != null) {
      return;
    }
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final result = await ref
        .read(merchantBrandingProvider(widget.tenantCode).notifier)
        .save(
          BrandingInput(
            displayName: name,
            primaryColor: primary,
            secondaryColor: secondary.isEmpty ? null : secondary,
          ),
        );
    if (!mounted || result.ignored) return;
    if (result.ok) {
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            l10n.merchantBrandingSaved,
            key: const Key('brandingSavedMessage'),
          ),
        ),
      );
    }
  }

  void _pick(TextEditingController c, String hex) {
    setState(() => c.text = hex);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(merchantBrandingProvider(widget.tenantCode));
    final saving = state.saving;
    final nameIssue = _submitted ? validateBrandingName(_name.text) : null;
    final primaryIssue = _submitted
        ? validatePrimaryColor(_primary.text.trim())
        : null;
    final secondaryIssue = _submitted
        ? validateSecondaryColor(_secondary.text.trim())
        : null;
    final failure = state.saveFailure;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // IP-7 M7: the store logo lives on the Branding screen.
        MerchantLogoSection(tenantCode: widget.tenantCode),
        const SizedBox(height: 16),
        if (state.branding == null)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(
              l10n.merchantBrandingNoRecord,
              key: const Key('brandingNoRecord'),
            ),
          ),
        TextField(
          key: const Key('brandingNameField'),
          controller: _name,
          enabled: !saving,
          textInputAction: TextInputAction.next,
          decoration: InputDecoration(
            labelText: l10n.merchantBrandingNameLabel,
            errorText: nameIssue == null
                ? null
                : brandingNameIssueText(l10n, nameIssue),
          ),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 16),
        _ColorField(
          fieldKey: const Key('brandingPrimaryField'),
          prefix: 'primary',
          label: l10n.merchantBrandingPrimaryLabel,
          controller: _primary,
          enabled: !saving,
          errorText: primaryIssue == null
              ? null
              : brandingColorIssueText(l10n, primaryIssue),
          onPick: (hex) => _pick(_primary, hex),
          onChanged: () => setState(() {}),
        ),
        const SizedBox(height: 16),
        _ColorField(
          fieldKey: const Key('brandingSecondaryField'),
          prefix: 'secondary',
          label: l10n.merchantBrandingSecondaryLabel,
          controller: _secondary,
          enabled: !saving,
          errorText: secondaryIssue == null
              ? null
              : brandingColorIssueText(l10n, secondaryIssue),
          onPick: (hex) => _pick(_secondary, hex),
          onChanged: () => setState(() {}),
          clearLabel: l10n.merchantBrandingClearSecondary,
          onClear: () => _pick(_secondary, ''),
        ),
        const SizedBox(height: 16),
        _Preview(
          name: _name.text,
          primary: _primary.text.trim(),
          secondary: _secondary.text.trim(),
        ),
        if (failure != null) ...[
          const SizedBox(height: 16),
          Text(
            brandingFailureText(l10n, failure),
            key: const Key('brandingSaveError'),
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
          if (failure.outcomeUnknown)
            Align(
              child: TextButton(
                key: const Key('brandingReloadButton'),
                onPressed: saving
                    ? null
                    : ref
                          .read(
                            merchantBrandingProvider(widget.tenantCode)
                                .notifier,
                          )
                          .load,
                child: Text(l10n.merchantBrandingReload),
              ),
            ),
        ],
        const SizedBox(height: 24),
        FilledButton(
          key: const Key('brandingSaveButton'),
          onPressed: saving ? null : _save,
          child: saving
              ? Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                    const SizedBox(width: 8),
                    Text(l10n.merchantBrandingSaving),
                  ],
                )
              : Text(l10n.merchantBrandingSave),
        ),
      ],
    );
  }
}

Color? _colorOf(String hex) {
  final rgb = parseHexRgb(hex);
  return rgb == null ? null : Color(0xFF000000 | rgb);
}

class _ColorField extends StatelessWidget {
  const _ColorField({
    required this.fieldKey,
    required this.prefix,
    required this.label,
    required this.controller,
    required this.enabled,
    required this.errorText,
    required this.onPick,
    required this.onChanged,
    this.clearLabel,
    this.onClear,
  });

  final Key fieldKey;
  final String prefix;
  final String label;
  final TextEditingController controller;
  final bool enabled;
  final String? errorText;
  final void Function(String hex) onPick;
  final VoidCallback onChanged;
  final String? clearLabel;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final value = controller.text.trim();
    final color = _colorOf(value);
    final rgb = parseHexRgb(value);
    final low =
        rgb != null && contrastRatio(rgb, 0xFFFFFF) < brandingMinContrast;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              key: Key('${prefix}Swatch'),
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: color,
                border: Border.all(color: Theme.of(context).dividerColor),
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: TextField(
                key: fieldKey,
                controller: controller,
                enabled: enabled,
                autocorrect: false,
                textDirection: TextDirection.ltr,
                keyboardType: TextInputType.text,
                decoration: InputDecoration(
                  labelText: label,
                  hintText: l10n.merchantBrandingColorHint,
                  errorText: errorText,
                ),
                onChanged: (_) => onChanged(),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final hex in brandingPaletteColors)
              Semantics(
                button: true,
                label: l10n.merchantBrandingPickColor(hex),
                child: InkWell(
                  key: Key('${prefix}Pick-$hex'),
                  onTap: enabled ? () => onPick(hex) : null,
                  borderRadius: BorderRadius.circular(16),
                  child: Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: _colorOf(hex),
                      shape: BoxShape.circle,
                      border: Border.all(color: Theme.of(context).dividerColor),
                    ),
                  ),
                ),
              ),
          ],
        ),
        if (onClear != null && value.isNotEmpty)
          TextButton(
            key: Key('${prefix}Clear'),
            onPressed: enabled ? onClear : null,
            child: Text(clearLabel ?? ''),
          ),
        if (rgb != null)
          Text(
            low
                ? l10n.merchantBrandingContrastLow
                : l10n.merchantBrandingContrastGood,
            key: Key('${prefix}Contrast'),
            style: Theme.of(context).textTheme.bodySmall,
          ),
      ],
    );
  }
}

/// A local, non-authoritative preview of what is typed (the public store view
/// is the source of truth after a save).
class _Preview extends StatelessWidget {
  const _Preview({
    required this.name,
    required this.primary,
    required this.secondary,
  });

  final String name;
  final String primary;
  final String secondary;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final p = _colorOf(primary);
    final s = _colorOf(secondary);
    final onP = p == null
        ? null
        : (p.computeLuminance() > 0.5 ? Colors.black : Colors.white);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l10n.merchantBrandingPreview,
          style: Theme.of(context).textTheme.titleSmall,
        ),
        const SizedBox(height: 8),
        Container(
          key: const Key('brandingPreview'),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: p ?? Theme.of(context).colorScheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: s ?? Colors.transparent, width: 4),
          ),
          child: Text(name, style: TextStyle(color: onP)),
        ),
      ],
    );
  }
}
