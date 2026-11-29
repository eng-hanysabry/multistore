import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:multistore_app/design_system/components/state_views.dart';
import 'package:multistore_app/features/branding/branding.dart';
import 'package:multistore_app/l10n/generated/app_localizations.dart';

/// Contact Store (M4): shows only the channels the store actually
/// published, each validated before its link is built. Taps open the
/// device app via the injected [ContactLauncher]; when the launcher is
/// cannot be opened on the device a localized notice is shown.
/// Nothing is sent through the backend: no messages, no calls.
class ContactStoreScreen extends ConsumerWidget {
  const ContactStoreScreen({super.key, required this.tenantCode});

  final String tenantCode;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final asyncProfile = ref.watch(storeProfileProvider(tenantCode));
    return Scaffold(
      appBar: AppBar(title: Text(l10n.contactStoreTitle)),
      body: switch (asyncProfile) {
        AsyncLoading() => const LoadingView(),
        AsyncError() => ErrorView(
          message: l10n.errorGeneric,
          retryLabel: l10n.retry,
          onRetry: () => ref.invalidate(storeProfileProvider(tenantCode)),
        ),
        AsyncData(:final value) => _channels(context, ref, l10n, value),
      },
    );
  }

  Widget _channels(
    BuildContext context,
    WidgetRef ref,
    AppLocalizations l10n,
    StoreProfile? profile,
  ) {
    final contact = profile?.contactDetails ?? const ContactDetails();
    final channels = <_Channel>[
      if (phoneLink(contact.phone) case final uri?)
        _Channel(
          key: 'contactChannel_phone',
          icon: Icons.phone_outlined,
          label: l10n.contactPhone,
          value: contact.phone!,
          uri: uri,
        ),
      if (whatsAppLink(contact.whatsapp) case final uri?)
        _Channel(
          key: 'contactChannel_whatsapp',
          icon: Icons.chat_outlined,
          label: l10n.contactWhatsapp,
          value: contact.whatsapp!,
          uri: uri,
        ),
      if (emailLink(contact.email) case final uri?)
        _Channel(
          key: 'contactChannel_email',
          icon: Icons.email_outlined,
          label: l10n.contactEmail,
          value: contact.email!,
          uri: uri,
        ),
    ];
    if (channels.isEmpty) {
      return EmptyView(title: l10n.contactStoreEmpty);
    }
    return ListView(
      children: [
        for (final channel in channels)
          ListTile(
            key: Key(channel.key),
            leading: Icon(channel.icon),
            title: Text(channel.label),
            subtitle: Text(channel.value),
            onTap: () => _open(context, ref, l10n, channel.uri),
          ),
      ],
    );
  }

  Future<void> _open(
    BuildContext context,
    WidgetRef ref,
    AppLocalizations l10n,
    Uri uri,
  ) async {
    final opened = await ref.read(contactLauncherProvider).open(uri);
    if (!opened && context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(l10n.contactOpenUnsupported)));
    }
  }
}

class _Channel {
  const _Channel({
    required this.key,
    required this.icon,
    required this.label,
    required this.value,
    required this.uri,
  });

  final String key;
  final IconData icon;
  final String label;
  final String value;
  final Uri uri;
}
