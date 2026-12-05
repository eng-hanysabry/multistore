import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:multistore_app/features/auth/application/session_controller.dart';
import 'package:multistore_app/core/network/providers.dart';
import 'package:multistore_app/features/auth/domain/auth_models.dart';
import 'package:multistore_app/features/merchant_access/application/merchant_providers.dart';

import '../../helpers/fake_http_adapter.dart';
import '../../helpers/merchant_harness.dart';

const _path = '/me/merchant/tenants';

void tall(WidgetTester t) {
  t.view.physicalSize = const Size(800, 2600);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
}

FakeResponse _list(List<(String, String)> stores) =>
    FakeResponse(200, [for (final s in stores) tenantJson(s.$1, s.$2)]);

void main() {
  setUp(() {});
  group('guards', () {
    testWidgets('guest on /m goes to /m/login keeping from', (t) async {
      final a = MerchantApp(seed: false);
      await a.pump(t);
      expect(a.location, '/m/login?from=%2Fm');
      expect(find.byKey(const Key('merchantLoginHint')), findsOneWidget);
      expect(a.hits(_path), 0);
    });
    testWidgets('guest on /m/acme goes to login with from=/m/acme', (t) async {
      final a = MerchantApp(seed: false);
      await a.pump(t, location: '/m/acme');
      expect(a.location, '/m/login?from=%2Fm%2Facme');
      expect(a.hits(_path), 0);
    });
    testWidgets('merchant login has no register/reset/verify links', (t) async {
      final a = MerchantApp(seed: false);
      await a.pump(t, location: '/m/login');
      expect(find.byKey(const Key('authToRegisterButton')), findsNothing);
      expect(find.byKey(const Key('authToResetButton')), findsNothing);
      expect(find.byKey(const Key('authGoToVerifyButton')), findsNothing);
    });
    testWidgets('customer session sees Access Denied and no request', (
      t,
    ) async {
      final a = MerchantApp(role: 'CUSTOMER');
      await a.pump(t);
      expect(find.byKey(const Key('merchantAccessDenied')), findsOneWidget);
      expect(a.hits(_path), 0);
      expect(a.container.read(sessionControllerProvider).isCustomer, isTrue);
      expect(a.storage.clearCalls, 0);
    });
    testWidgets('customer on /m/stores is denied, no request', (t) async {
      final a = MerchantApp(role: 'CUSTOMER');
      await a.pump(t, location: '/m/stores');
      expect(find.byKey(const Key('merchantAccessDenied')), findsOneWidget);
      expect(a.hits(_path), 0);
    });
    testWidgets('customer on /m/acme is denied, no request', (t) async {
      final a = MerchantApp(role: 'CUSTOMER');
      await a.pump(t, location: '/m/acme');
      expect(find.byKey(const Key('merchantAccessDenied')), findsOneWidget);
      expect(find.text('Acme'), findsNothing);
      expect(a.hits(_path), 0);
    });
    testWidgets('legacy role-less session is a customer: denied', (t) async {
      final a = MerchantApp(role: null);
      await a.pump(t);
      expect(find.byKey(const Key('merchantAccessDenied')), findsOneWidget);
      expect(a.hits(_path), 0);
    });
    testWidgets('signed-in merchant on /m/login is sent to /m', (t) async {
      final a = MerchantApp();
      a.adapter.onGet(_path, _list([('acme', 'Acme')]));
      await a.pump(t, location: '/m/login');
      expect(a.location, isNot('/m/login'));
    });
  });

  group('merchant login', () {
    testWidgets('merchant mode is sent and from is honored', (t) async {
      final a = MerchantApp(seed: false);
      a.auth.nextTokens = const AuthTokensFixture().merchant;
      a.adapter.onGet(_path, _list([('a', 'A'), ('b', 'B')]));
      await a.pump(t, location: '/m/login?from=%2Fm%2Fstores');
      await t.enterText(find.byKey(const Key('authEmailField')), 'm@x.test');
      await t.enterText(
        find.byKey(const Key('authPasswordField')),
        'Passw0rd!x',
      );
      await t.tap(find.byKey(const Key('authSubmitButton')));
      await t.pumpAndSettle();
      expect(a.auth.loginModes.single.wire, 'MERCHANT');
      expect(a.location, '/m/stores');
      expect(a.container.read(sessionControllerProvider).isMerchant, isTrue);
      expect(a.storage.written.single.role, 'MERCHANT');
    });
    testWidgets('open-redirect from is ignored: lands on /m flow', (t) async {
      final a = MerchantApp(seed: false);
      a.auth.nextTokens = const AuthTokensFixture().merchant;
      a.adapter.onGet(_path, _list([('a', 'A'), ('b', 'B')]));
      await a.pump(t, location: '/m/login?from=https%3A%2F%2Fevil.example');
      await t.enterText(find.byKey(const Key('authEmailField')), 'm@x.test');
      await t.enterText(
        find.byKey(const Key('authPasswordField')),
        'Passw0rd!x',
      );
      await t.tap(find.byKey(const Key('authSubmitButton')));
      await t.pumpAndSettle();
      expect(a.location, startsWith('/m'));
      expect(a.location, isNot(contains('evil')));
    });
  });

  group('entry resolution', () {
    testWidgets('one store opens its shell', (t) async {
      final a = MerchantApp();
      a.adapter.onGet(_path, _list([('acme', 'Acme')]));
      await a.pump(t);
      expect(a.location, '/m/acme');
      expect(find.byKey(const Key('merchantShellGreeting')), findsOneWidget);
    });
    testWidgets('several stores open selection', (t) async {
      final a = MerchantApp();
      a.adapter.onGet(_path, _list([('a', 'Alpha'), ('b', 'Beta')]));
      await a.pump(t);
      expect(a.location, '/m/stores');
      expect(find.text('Alpha'), findsOneWidget);
      expect(find.text('Beta'), findsOneWidget);
    });
    testWidgets('no stores shows the empty state', (t) async {
      final a = MerchantApp();
      a.adapter.onGet(_path, const FakeResponse(200, []));
      await a.pump(t);
      expect(find.byKey(const Key('merchantStoresEmpty')), findsOneWidget);
      expect(a.location, '/m');
    });
    testWidgets('error shows retry and recovers', (t) async {
      final a = MerchantApp();
      a.adapter.onGet(_path, const FakeResponse(500, {'code': 'X'}));
      await a.pump(t);
      expect(find.text('Retry'), findsOneWidget);
      a.adapter.onGet(_path, _list([('acme', 'Acme')]), replace: true);
      await t.tap(find.text('Retry'));
      await t.pumpAndSettle();
      expect(a.location, '/m/acme');
      expect(a.hits(_path), 2);
    });
  });

  group('store routes', () {
    testWidgets('listed store shows name and code, routed tiles enabled', (
      t,
    ) async {
      final a = MerchantApp();
      a.adapter.onGet(_path, _list([('acme', 'Acme'), ('b', 'B')]));
      await a.pump(t, location: '/m/acme');
      expect(find.text('Welcome, Acme'), findsOneWidget);
      expect(find.text('Store code: acme'), findsOneWidget);
      for (final id in [
        'categories',
        'products',
        'media',
        'branding',
        'contact',
        'logo',
      ]) {
        final tile = t.widget<ListTile>(find.byKey(Key('merchantTile_$id')));
        // IP-7 M2 opened categories, M3 products and M5 branding; the others
        // stay placeholders.
        expect(
          tile.enabled,
          id == 'categories' ||
              id == 'products' ||
              id == 'branding' ||
              id == 'contact',
          reason: id,
        );
      }
    });
    testWidgets('unlisted store is generic: no name, no code echoed', (
      t,
    ) async {
      final a = MerchantApp();
      a.adapter.onGet(_path, _list([('acme', 'Acme')]));
      await a.pump(t, location: '/m/secret-shop');
      expect(find.byKey(const Key('merchantStoreNotFound')), findsOneWidget);
      expect(find.textContaining('secret-shop'), findsNothing);
    });
    testWidgets('route tenant code is not sent as header, query or body', (
      t,
    ) async {
      final a = MerchantApp();
      a.adapter.onGet(_path, _list([('acme', 'Acme')]));
      await a.pump(t, location: '/m/acme');
      for (final uri in a.adapter.requests) {
        expect(uri.hasQuery, isFalse);
      }
      for (final h in a.adapter.headersSeen) {
        expect(
          h.keys.map((k) => k.toLowerCase()),
          isNot(contains('x-tenant-code')),
        );
      }
      expect(a.adapter.bodiesSeen.every((b) => b == null), isTrue);
    });
    testWidgets('switch store goes to selection', (t) async {
      final a = MerchantApp();
      tall(t);
      a.adapter.onGet(_path, _list([('a', 'Alpha'), ('b', 'Beta')]));
      await a.pump(t, location: '/m/a');
      await t.ensureVisible(find.byKey(const Key('merchantSwitchStore')));
      await t.tap(find.byKey(const Key('merchantSwitchStore')));
      await t.pumpAndSettle();
      expect(a.location, '/m/stores');
      await t.tap(find.byKey(const Key('merchantStoreTile_b')));
      await t.pumpAndSettle();
      expect(a.location, '/m/b');
      expect(find.text('Welcome, Beta'), findsOneWidget);
      expect(find.text('Welcome, Alpha'), findsNothing);
    });
    testWidgets('membership revoked on reload (403) returns to selection', (
      t,
    ) async {
      final a = MerchantApp();
      tall(t);
      a.adapter.onGet(_path, _list([('a', 'Alpha'), ('b', 'Beta')]));
      await a.pump(t, location: '/m/a');
      expect(find.text('Welcome, Alpha'), findsOneWidget);
      a.adapter.onGet(
        _path,
        const FakeResponse(403, {'code': 'FORBIDDEN'}),
        replace: true,
      );
      unawaited(a.container.read(merchantTenantsProvider.notifier).refresh());
      for (var i = 0; i < 5; i++) {
        await t.pump(const Duration(milliseconds: 50));
      }
      expect(a.location, '/m/stores?access=revoked');
      expect(find.text('Welcome, Alpha'), findsNothing);
    });
    testWidgets('store removed from list on reload shows unavailable', (
      t,
    ) async {
      final a = MerchantApp();
      tall(t);
      a.adapter.onGet(_path, _list([('a', 'Alpha'), ('b', 'Beta')]));
      await a.pump(t, location: '/m/a');
      a.adapter.onGet(_path, _list([('b', 'Beta')]), replace: true);
      unawaited(a.container.read(merchantTenantsProvider.notifier).refresh());
      await t.pumpAndSettle();
      expect(find.byKey(const Key('merchantStoreNotFound')), findsOneWidget);
      expect(find.text('Welcome, Alpha'), findsNothing);
    });
    testWidgets('selection with access=revoked shows the banner', (t) async {
      final a = MerchantApp();
      a.adapter.onGet(_path, _list([('a', 'Alpha'), ('b', 'Beta')]));
      await a.pump(t, location: '/m/stores?access=revoked');
      expect(find.byKey(const Key('merchantRevokedBanner')), findsOneWidget);
    });
  });

  group('token refresh and logout', () {
    testWidgets('401 → refresh (MERCHANT) → list loads', (t) async {
      final a = MerchantApp();
      a.adapter.onPost(
        '/auth/refresh',
        FakeResponse(200, const AuthTokensFixture().merchantJson),
      );
      a.adapter.onGet(
        _path,
        const FakeResponse(401, {'code': 'TOKEN_INVALID'}),
      );
      a.adapter.onGet(_path, _list([('acme', 'Acme')]));
      await a.pump(t);
      expect(a.hits('/auth/refresh'), 1);
      expect(a.location, '/m/acme');
    });
    testWidgets('refresh failure ends the session and returns to login', (
      t,
    ) async {
      final a = MerchantApp();
      a.adapter.onPost(
        '/auth/refresh',
        const FakeResponse(401, {'code': 'TOKEN_INVALID'}),
      );
      a.adapter.onGet(
        _path,
        const FakeResponse(401, {'code': 'TOKEN_INVALID'}),
      );
      await a.pump(t);
      expect(
        a.container.read(sessionControllerProvider).status,
        SessionStatus.guest,
      );
      expect(a.location, startsWith('/m/login'));
      expect(a.storage.session, isNull);
    });
    testWidgets('logout confirm clears session, storage and state', (t) async {
      final a = MerchantApp();
      tall(t);
      a.adapter.onGet(_path, _list([('acme', 'Acme')]));
      await a.pump(t, location: '/m/acme');
      await t.ensureVisible(find.byKey(const Key('merchantLogout')));
      await t.tap(find.byKey(const Key('merchantLogout')));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('merchantLogoutConfirm')));
      await t.pumpAndSettle();
      expect(a.auth.logoutTokens, [merchantRefresh]);
      expect(a.storage.session, isNull);
      expect(
        a.container.read(sessionControllerProvider).status,
        SessionStatus.guest,
      );
      expect(a.location, startsWith('/m/login'));
      expect(find.text('Welcome, Acme'), findsNothing);
    });
    testWidgets('logout cancel keeps the session', (t) async {
      final a = MerchantApp();
      tall(t);
      a.adapter.onGet(_path, _list([('acme', 'Acme')]));
      await a.pump(t, location: '/m/acme');
      await t.ensureVisible(find.byKey(const Key('merchantLogout')));
      await t.tap(find.byKey(const Key('merchantLogout')));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('merchantLogoutCancel')));
      await t.pumpAndSettle();
      expect(a.auth.logoutTokens, isEmpty);
      expect(a.container.read(sessionControllerProvider).isMerchant, isTrue);
    });
    testWidgets('logout with a failing server still clears locally', (t) async {
      final a = MerchantApp();
      a.adapter.onGet(_path, _list([('acme', 'Acme')]));
      await a.pump(t, location: '/m/acme');
      a.auth.nextError = null;
      await a.container.read(sessionControllerProvider.notifier).signOut();
      await t.pumpAndSettle();
      expect(a.storage.session, isNull);
    });
    testWidgets(
      'a second merchant login after logout does not see old stores',
      (t) async {
        final a = MerchantApp();
        a.adapter.onGet(_path, _list([('old', 'OldStore')]));
        await a.pump(t, location: '/m/old');
        await a.container.read(sessionControllerProvider.notifier).signOut();
        await t.pumpAndSettle();
        expect(find.text('OldStore'), findsNothing);
        expect(a.container.read(merchantTenantsProvider).tenants, isEmpty);
      },
    );
  });

  group('session expiry during feature operations (IP-7 M8)', () {
    const branding = '/t/acme/merchant/branding';
    const record = <String, Object?>{
      'displayName': 'Acme',
      'primaryColor': '#112233',
      'secondaryColor': null,
      'logoMediaId': null,
      'updatedAt': '2026-12-01T10:00:00.000Z',
    };

    testWidgets('screen load hits 401: refresh succeeds, content shows', (
      t,
    ) async {
      final a = MerchantApp();
      a.adapter.onPost(
        '/auth/refresh',
        FakeResponse(200, const AuthTokensFixture().merchantJson),
      );
      a.adapter.onGet(_path, _list([('acme', 'Acme')]));
      a.adapter.onGet(
        branding,
        const FakeResponse(401, {'code': 'TOKEN_INVALID'}),
      );
      a.adapter.onGet(branding, const FakeResponse(200, record));
      tall(t);
      await a.pump(t, location: '/m/acme/branding');
      expect(a.hits('/auth/refresh'), 1);
      final field =
          t.widget(find.byKey(const Key('brandingNameField'))) as TextField;
      expect(field.controller!.text, 'Acme');
      expect(
        a.container.read(sessionControllerProvider).isMerchant,
        isTrue,
        reason: 'a recovered session stays a Merchant session',
      );
    });

    testWidgets(
      'save hits 401 and refresh fails: session cleared, back to login',
      (t) async {
        final a = MerchantApp();
        a.adapter.onGet(_path, _list([('acme', 'Acme')]));
        a.adapter.onGet(branding, const FakeResponse(200, record));
        a.adapter.onPatch(
          branding,
          const FakeResponse(401, {'code': 'TOKEN_INVALID'}),
        );
        a.adapter.onPost(
          '/auth/refresh',
          const FakeResponse(401, {'code': 'TOKEN_INVALID'}),
        );
        tall(t);
        await a.pump(t, location: '/m/acme/branding');
        await t.enterText(find.byKey(const Key('brandingNameField')), 'New');
        await t.pump();
        await t.tap(find.byKey(const Key('brandingSaveButton')));
        await t.pumpAndSettle();
        expect(
          a.container.read(sessionControllerProvider).status,
          SessionStatus.guest,
        );
        expect(a.storage.session, isNull);
        expect(a.location, startsWith('/m/login'));
        var patches = 0;
        for (var i = 0; i < a.adapter.requests.length; i++) {
          if (a.adapter.requests[i].path == branding &&
              a.adapter.methods[i] == 'PATCH') {
            patches++;
          }
        }
        expect(patches, 1, reason: 'no blind retry once the session is gone');
      },
    );
  });
}

class AuthTokensFixture {
  const AuthTokensFixture();

  AuthTokens get merchant => const AuthTokens(
    accessToken: 'm-access-new',
    accessTokenExpiresIn: 900,
    refreshToken: '66666666-6666-6666-6666-666666666666',
    role: AuthRole.merchant,
  );

  Map<String, Object> get merchantJson => const {
    'accessToken': 'm-access-2',
    'accessTokenExpiresIn': 900,
    'refreshToken': '44444444-4444-4444-4444-444444444444',
    'role': 'MERCHANT',
  };
}
