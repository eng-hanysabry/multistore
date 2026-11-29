import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:multistore_app/core/network/dio_factory.dart';
import 'package:multistore_app/core/network/providers.dart';
import 'package:multistore_app/design_system/components/app_network_image.dart';
import 'package:multistore_app/l10n/generated/app_localizations.dart';

/// Store logo (M4): `Image.network` only, on the logoUrl the store-profile
/// API sent (relative `/t/{tenantCode}/branding/logo`), resolved against the
/// configured API base URL with its path prefix preserved (same rule as
/// product images). Loading, error (incl. 404) and missing-logo states use
/// the shared placeholders; nothing is hardcoded or invented.
class StoreLogo extends ConsumerWidget {
  const StoreLogo({super.key, required this.logoUrl, this.height = 96});

  /// The raw logoUrl from the profile; null renders nothing at all.
  final String? logoUrl;
  final double height;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final url = logoUrl;
    if (url == null) return const SizedBox.shrink();
    final base = Uri.tryParse(ref.watch(environmentProvider).apiBaseUrl);
    final resolved = base == null ? null : resolveImageUrl(base, url);
    return SizedBox(
      height: height,
      width: double.infinity,
      child: AppNetworkImage(
        key: const Key('storeLogo'),
        url: resolved?.toString(),
        errorLabel: AppLocalizations.of(context).imageUnavailable,
        fit: BoxFit.contain,
        height: height,
      ),
    );
  }
}
