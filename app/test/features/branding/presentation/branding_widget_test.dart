import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:multistore_app/core/error/app_error.dart';
import 'package:multistore_app/features/branding/branding.dart';

import '../../../helpers/fake_catalog_repository.dart';
import '../../../helpers/test_app.dart';

class FakeBrandingRepository implements BrandingRepository {
  final calls = <String>[];
  StoreProfile? profile;
  AppError? error;

  @override
  Future<StoreProfile?> getStoreProfile(String tenantCode) async {
    calls.add(tenantCode);
    final e = error;
    if (e != null) throw e;
    return profile;
  }
}

class FakeContactLauncher implements ContactLauncher {
  final opened = <Uri>[];
  bool result = true;

  @override
  Future<bool> open(Uri uri) async {
    opened.add(uri);
    return result;
  }
}

const brandedProfile = StoreProfile(
  displayName: 'Tea Shop',
  primaryColor: '#112233',
  secondaryColor: '#AABBCC',
  logoUrl: '/t/s1/branding/logo',
  contactDetails: ContactDetails(
    phone: '+201012345678',
    whatsapp: '+201098765432',
    email: 'shop@example.com',
  ),
);

void main() {
  testWidgets('store home applies the branding name, colors and logo', (
    tester,
  ) async {
    final branding = FakeBrandingRepository()..profile = brandedProfile;
    await tester.pumpWidget(
      buildTestApp(
        initialLocation: '/t/s1',
        repo: FakeCatalogRepository(),
        extraOverrides: [
          brandingRepositoryProvider.overrideWithValue(branding),
        ],
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Tea Shop'), findsOneWidget);
    expect(find.byKey(const Key('storeLogo')), findsOneWidget);
    expect(branding.calls, ['s1']);
  });

  testWidgets('404 (null profile) keeps the default title and no logo', (
    tester,
  ) async {
    final branding = FakeBrandingRepository(); // profile null
    await tester.pumpWidget(
      buildTestApp(
        initialLocation: '/t/s1',
        repo: FakeCatalogRepository(),
        extraOverrides: [
          brandingRepositoryProvider.overrideWithValue(branding),
        ],
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Store s1'), findsOneWidget);
    expect(find.byKey(const Key('storeLogo')), findsNothing);
    expect(find.text('Tea Shop'), findsNothing);
  });

  testWidgets('network failure keeps the default theme without crashing', (
    tester,
  ) async {
    final branding = FakeBrandingRepository()..error = const ConnectionError();
    await tester.pumpWidget(
      buildTestApp(
        initialLocation: '/t/s1',
        repo: FakeCatalogRepository(),
        extraOverrides: [
          brandingRepositoryProvider.overrideWithValue(branding),
        ],
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Store s1'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('switching tenant never shows the previous tenant branding', (
    tester,
  ) async {
    final branding = FakeBrandingRepository()..profile = brandedProfile;
    await tester.pumpWidget(
      buildTestApp(
        initialLocation: '/t/s1',
        repo: FakeCatalogRepository(),
        extraOverrides: [
          brandingRepositoryProvider.overrideWithValue(branding),
        ],
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Tea Shop'), findsOneWidget);

    // Navigate to another tenant whose profile is absent.
    branding.profile = null;
    await tester.pumpWidget(
      buildTestApp(
        initialLocation: '/t/s2',
        repo: FakeCatalogRepository(),
        extraOverrides: [
          brandingRepositoryProvider.overrideWithValue(branding),
        ],
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Store s2'), findsOneWidget);
    expect(find.text('Tea Shop'), findsNothing);
  });

  testWidgets('contact store shows only published channels and launches them', (
    tester,
  ) async {
    final branding = FakeBrandingRepository()..profile = brandedProfile;
    final launcher = FakeContactLauncher();
    await tester.pumpWidget(
      buildTestApp(
        initialLocation: '/t/s1/contact',
        repo: FakeCatalogRepository(),
        extraOverrides: [
          brandingRepositoryProvider.overrideWithValue(branding),
          contactLauncherProvider.overrideWithValue(launcher),
        ],
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('contactChannel_phone')), findsOneWidget);
    expect(find.byKey(const Key('contactChannel_whatsapp')), findsOneWidget);
    expect(find.byKey(const Key('contactChannel_email')), findsOneWidget);

    await tester.tap(find.byKey(const Key('contactChannel_phone')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('contactChannel_whatsapp')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('contactChannel_email')));
    await tester.pumpAndSettle();
    expect(launcher.opened.map((u) => u.toString()).toList(), [
      'tel:+201012345678',
      'https://wa.me/201098765432',
      'mailto:shop@example.com',
    ]);
  });

  testWidgets('invalid channels are hidden; empty contact shows empty state', (
    tester,
  ) async {
    final branding = FakeBrandingRepository()
      ..profile = const StoreProfile(
        displayName: 'X',
        contactDetails: ContactDetails(phone: 'not-a-phone'),
      );
    await tester.pumpWidget(
      buildTestApp(
        initialLocation: '/t/s1/contact',
        repo: FakeCatalogRepository(),
        extraOverrides: [
          brandingRepositoryProvider.overrideWithValue(branding),
        ],
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('contactChannel_phone')), findsNothing);
    expect(find.text('No contact channels published yet'), findsOneWidget);
  });

  testWidgets(
    'unavailable launcher surfaces a notice instead of a fake success',
    (tester) async {
      final branding = FakeBrandingRepository()..profile = brandedProfile;
      await tester.pumpWidget(
        buildTestApp(
          initialLocation: '/t/s1/contact',
          repo: FakeCatalogRepository(),
          extraOverrides: [
            brandingRepositoryProvider.overrideWithValue(branding),
            contactLauncherProvider.overrideWithValue(
              FakeContactLauncher()..result = false,
            ),
          ],
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('contactChannel_phone')));
      await tester.pumpAndSettle();
      expect(
        find.text("Couldn't open this contact channel on your device"),
        findsOneWidget,
      );
    },
  );

  testWidgets('contact store renders in Arabic RTL', (tester) async {
    final branding = FakeBrandingRepository()..profile = brandedProfile;
    await tester.pumpWidget(
      buildTestApp(
        initialLocation: '/t/s1/contact',
        repo: FakeCatalogRepository(),
        locale: const Locale('ar'),
        extraOverrides: [
          brandingRepositoryProvider.overrideWithValue(branding),
        ],
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('تواصل مع المتجر'), findsOneWidget);
    expect(find.text('واتساب'), findsOneWidget);
    final context = tester.element(find.text('واتساب'));
    expect(Directionality.of(context), TextDirection.rtl);
  });
}
