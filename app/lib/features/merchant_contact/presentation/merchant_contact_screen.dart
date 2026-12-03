import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:multistore_app/core/error/app_error.dart';
import 'package:multistore_app/core/network/providers.dart';
import 'package:multistore_app/core/routing/app_router.dart';
import 'package:multistore_app/design_system/components/state_views.dart';
import 'package:multistore_app/features/auth/auth.dart';
import 'package:multistore_app/features/merchant_access/merchant_access.dart';
import 'package:multistore_app/features/merchant_contact/application/merchant_contact_providers.dart';
import 'package:multistore_app/features/merchant_contact/domain/contact_failure.dart';
import 'package:multistore_app/features/merchant_contact/domain/merchant_contact.dart';
import 'package:multistore_app/features/merchant_contact/presentation/contact_texts.dart';
import 'package:multistore_app/l10n/generated/app_localizations.dart';

/// `/m/:tenantCode/contact` (IP-7 M6). Same gates as the other Merchant
/// screens: Loading (never Access Denied) while the session restores, no
/// record before the tenant list confirms the store, and a hand-off to store
/// selection as soon as access is lost.
class MerchantContactScreen extends ConsumerWidget {
  const MerchantContactScreen({super.key, required this.tenantCode});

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
          appBar: AppBar(title: Text(l10n.merchantContactTitle)),
          body: ErrorView(
            message: merchantErrorText(l10n, error),
            retryLabel: l10n.retry,
            onRetry: ref.read(merchantTenantsProvider.notifier).refresh,
          ),
        );
      case MerchantStoreStatus.ready:
        return _ContactBody(tenantCode: tenantCode);
    }
  }

  Widget _loading(AppLocalizations l10n) => Scaffold(
    appBar: AppBar(title: Text(l10n.merchantContactTitle)),
    body: LoadingView(label: l10n.merchantContactLoading),
  );
}

void _goRevoked(BuildContext context) {
  WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!context.mounted) return;
    context.go(AppRoutes.merchantStoresRevokedPath);
  });
}

class _ContactBody extends ConsumerWidget {
  const _ContactBody({required this.tenantCode});

  final String tenantCode;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(merchantContactProvider(tenantCode));
    final notifier = ref.read(merchantContactProvider(tenantCode).notifier);
    if (state.status == MerchantContactStatus.accessRevoked) {
      _goRevoked(context);
      return Scaffold(
        appBar: AppBar(title: Text(l10n.merchantContactTitle)),
        body: LoadingView(label: l10n.merchantContactLoading),
      );
    }
    return Scaffold(
      appBar: AppBar(title: Text(l10n.merchantContactTitle)),
      body: switch (state.status) {
        MerchantContactStatus.idle || MerchantContactStatus.loading =>
          LoadingView(label: l10n.merchantContactLoading),
        MerchantContactStatus.error => ErrorView(
          key: const Key('contactError'),
          message: contactFailureText(
            l10n,
            state.failure ??
                const ContactFailure(ContactFailureKind.unexpected),
          ),
          retryLabel: l10n.retry,
          onRetry: notifier.load,
        ),
        MerchantContactStatus.accessRevoked => const SizedBox.shrink(),
        MerchantContactStatus.ready => _ContactForm(
          // A different store (or a reload that changes the confirmed record
          // under a clean form) never reuses another store's typed values.
          key: ValueKey('contact-form-$tenantCode'),
          tenantCode: tenantCode,
        ),
      },
    );
  }
}

class _ContactForm extends ConsumerStatefulWidget {
  const _ContactForm({super.key, required this.tenantCode});

  final String tenantCode;

  @override
  ConsumerState<_ContactForm> createState() => _ContactFormState();
}

class _ContactFormState extends ConsumerState<_ContactForm> {
  late final TextEditingController _phone;
  late final TextEditingController _whatsapp;
  late final TextEditingController _email;
  bool _submitted = false;

  @override
  void initState() {
    super.initState();
    final saved = ref.read(merchantContactProvider(widget.tenantCode)).contact;
    _phone = TextEditingController(text: saved?.phone ?? '');
    _whatsapp = TextEditingController(text: saved?.whatsapp ?? '');
    _email = TextEditingController(text: saved?.email ?? '');
  }

  @override
  void dispose() {
    _phone.dispose();
    _whatsapp.dispose();
    _email.dispose();
    super.dispose();
  }

  /// The FULL final state: what every field holds now (edited or not).
  MerchantContact _finalState() => contactFromText(
    phone: _phone.text.trim(),
    whatsapp: _whatsapp.text.trim(),
    email: _email.text.trim(),
  );

  Future<void> _save() async {
    setState(() => _submitted = true);
    final finalState = _finalState();
    if (!isContactValid(finalState)) return;
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final result = await ref
        .read(merchantContactProvider(widget.tenantCode).notifier)
        .save(finalState);
    if (!mounted || result.ignored) return;
    if (result.ok) {
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            l10n.merchantContactSaved,
            key: const Key('contactSavedMessage'),
          ),
        ),
      );
    }
  }

  void _clear(TextEditingController c) => setState(() => c.clear());

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(merchantContactProvider(widget.tenantCode));
    final saving = state.saving;
    final phoneIssue = _submitted
        ? validateContactPhone(_phone.text.trim())
        : null;
    final whatsappIssue = _submitted
        ? validateContactPhone(_whatsapp.text.trim())
        : null;
    final emailIssue = _submitted
        ? validateContactEmail(_email.text.trim())
        : null;
    final failure = state.saveFailure;
    final notifier = ref.read(
      merchantContactProvider(widget.tenantCode).notifier,
    );
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (state.contact == null || state.contact!.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(
              l10n.merchantContactNoRecord,
              key: const Key('contactNoRecord'),
            ),
          ),
        _ChannelField(
          prefix: 'phone',
          label: l10n.merchantContactPhoneLabel,
          controller: _phone,
          enabled: !saving,
          keyboardType: TextInputType.phone,
          errorText: phoneIssue == null
              ? null
              : contactPhoneIssueText(l10n, phoneIssue),
          clearLabel: l10n.merchantContactClearPhone,
          onClear: () => _clear(_phone),
          onChanged: () => _edited(),
        ),
        const SizedBox(height: 16),
        _ChannelField(
          prefix: 'whatsapp',
          label: l10n.merchantContactWhatsappLabel,
          controller: _whatsapp,
          enabled: !saving,
          keyboardType: TextInputType.phone,
          errorText: whatsappIssue == null
              ? null
              : contactPhoneIssueText(l10n, whatsappIssue),
          clearLabel: l10n.merchantContactClearWhatsapp,
          onClear: () => _clear(_whatsapp),
          onChanged: () => _edited(),
        ),
        const SizedBox(height: 16),
        _ChannelField(
          prefix: 'email',
          label: l10n.merchantContactEmailLabel,
          controller: _email,
          enabled: !saving,
          keyboardType: TextInputType.emailAddress,
          errorText: emailIssue == null
              ? null
              : contactEmailIssueText(l10n, emailIssue),
          clearLabel: l10n.merchantContactClearEmail,
          onClear: () => _clear(_email),
          onChanged: () => _edited(),
        ),
        if (failure != null) ...[
          const SizedBox(height: 16),
          Text(
            contactFailureText(l10n, failure),
            key: const Key('contactSaveError'),
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
          if (failure.outcomeUnknown)
            Align(
              child: TextButton(
                key: const Key('contactReloadButton'),
                onPressed: saving ? null : notifier.load,
                child: Text(l10n.merchantContactReload),
              ),
            ),
        ],
        const SizedBox(height: 24),
        FilledButton(
          key: const Key('contactSaveButton'),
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
                    Text(l10n.merchantContactSaving),
                  ],
                )
              : Text(l10n.merchantContactSave),
        ),
      ],
    );
  }

  void _edited() => setState(() {});
}

class _ChannelField extends StatelessWidget {
  const _ChannelField({
    required this.prefix,
    required this.label,
    required this.controller,
    required this.enabled,
    required this.keyboardType,
    required this.errorText,
    required this.clearLabel,
    required this.onClear,
    required this.onChanged,
  });

  final String prefix;
  final String label;
  final TextEditingController controller;
  final bool enabled;
  final TextInputType keyboardType;
  final String? errorText;
  final String clearLabel;
  final VoidCallback onClear;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          key: Key('${prefix}Field'),
          controller: controller,
          enabled: enabled,
          autocorrect: false,
          // Numbers and addresses are left-to-right content in both languages.
          textDirection: TextDirection.ltr,
          keyboardType: keyboardType,
          decoration: InputDecoration(labelText: label, errorText: errorText),
          onChanged: (_) => onChanged(),
        ),
        if (controller.text.isNotEmpty)
          TextButton(
            key: Key('${prefix}Clear'),
            onPressed: enabled ? onClear : null,
            child: Text(clearLabel),
          ),
      ],
    );
  }
}
