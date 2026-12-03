import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:multistore_app/core/branding/branding_revision.dart';
import 'package:multistore_app/core/network/providers.dart';
import 'package:multistore_app/features/branding/branding.dart';
import 'package:multistore_app/features/branding/data/branding_repository_impl.dart';
import 'package:multistore_app/features/branding/data/store_profile_api.dart';
import 'package:multistore_app/features/branding/data/url_launcher_contact_launcher.dart';

final brandingRepositoryProvider = Provider<BrandingRepository>(
  (ref) =>
      BrandingRepositoryImpl(StoreProfileApi(ref.watch(apiClientProvider))),
);

/// Public store profile for one tenant (M4). Keyed by tenant code so a
/// tenant switch can never show another tenant's branding; auto-dispose and
/// in-memory only (no cross-tenant caching). A 404 (no published profile)
/// is null; network errors surface as AsyncError and the UI keeps the
/// default theme either way. retry returns null: no automatic retry loops.
final storeProfileProvider = FutureProvider.autoDispose
    .family<StoreProfile?, String>(retry: (retryCount, error) => null, (
      ref,
      tenantCode,
    ) {
      // A confirmed Merchant save bumps this store's revision (IP-7 M5).
      ref.watch(brandingRevisionProvider(tenantCode));
      return ref.watch(brandingRepositoryProvider).getStoreProfile(tenantCode);
    });

/// Production launcher: url_launcher behind the ContactLauncher abstraction
/// (approved in the IP-6 finalization batch). Widgets never call the plugin
/// directly; tests override this provider with a fake that captures URIs.
final contactLauncherProvider = Provider<ContactLauncher>(
  (ref) => UrlLauncherContactLauncher(),
);
