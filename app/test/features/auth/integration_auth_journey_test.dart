import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:multistore_app/core/network/providers.dart';

import '../../helpers/fake_http_adapter.dart';
import '../../helpers/fake_token_storage.dart';
import '../../helpers/test_app.dart';

/// C4: the full customer journey over a Fake Dio adapter + fake secure
/// storage with the REAL auth api, repository, interceptor, coordinator,
/// session controller and router. No external network.
void main() {
  const tokens1 = {
    'accessToken': 'access-1',
    'accessTokenExpiresIn': 900,
    'refreshToken': '11111111-1111-1111-1111-111111111111',
    'role': 'CUSTOMER',
  };
  const tokens2 = {
    'accessToken': 'access-2',
    'accessTokenExpiresIn': 900,
    'refreshToken': '22222222-2222-2222-2222-222222222222',
    'role': 'CUSTOMER',
  };
  const categoriesPage = {
    'items': [
      {'id': 'c1', 'name': 'Tea', 'createdAt': '2026-01-01T00:00:00Z'},
    ],
    'nextCursor': null,
  };

  late FakeHttpAdapter adapter;
  late FakeTokenStorage storage;

  setUp(() {
    adapter = FakeHttpAdapter();
    storage = FakeTokenStorage();
  });

  testWidgets('guest → register → verify auto-login → 401/refresh → logout', (
    tester,
  ) async {
    adapter.onPost('/auth/register', const FakeResponse(201, {'message': 'm'}));
    adapter.onPost('/auth/verify-email', const FakeResponse(200, tokens1));
    // authenticated catalog request: 401 once, then served after refresh
    adapter.onGet(
      '/t/s1/categories',
      const FakeResponse(401, {'code': 'TOKEN_INVALID'}),
    );
    adapter.onPost('/auth/refresh', const FakeResponse(200, tokens2));
    adapter.onGet('/t/s1/categories', const FakeResponse(200, categoriesPage));
    adapter.onPost('/auth/logout', const FakeResponse(204, ''));

    await tester.pumpWidget(buildTestApp(tokenStorage: storage));
    await tester.pumpAndSettle();
    final context = tester.element(find.byType(Navigator).first);
    final container = ProviderScope.containerOf(context, listen: false);
    container.read(dioProvider).httpClientAdapter = adapter;

    // 1. Guest opens tenant store.
    await tester.enterText(find.byType(TextField), 's1');
    await tester.tap(find.byType(FilledButton));
    await tester.pumpAndSettle();
    expect(find.text('Store s1'), findsOneWidget);
    expect(find.byKey(const Key('authSignInButton')), findsOneWidget);

    // 2-3. Guest opens Register and registers.
    await tester.tap(find.byKey(const Key('authSignInButton')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('authToRegisterButton')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('authEmailField')), 'a@b.co');
    await tester.enterText(
      find.byKey(const Key('authPasswordField')),
      'password123',
    );
    await tester.tap(find.byKey(const Key('authSubmitButton')));
    await tester.pumpAndSettle();
    expect(find.text('Verify your email'), findsOneWidget);

    // 4-7. Verification auto-logs-in: tokens stored, Customer state, no
    // login call, back on the same tenant store.
    await tester.enterText(find.byKey(const Key('authCodeField')), '123456');
    await tester.tap(find.byKey(const Key('authSubmitButton')));
    await tester.pumpAndSettle();
    expect(storage.session?.accessToken, 'access-1');
    expect(container.read(sessionControllerProvider).isCustomer, isTrue);
    expect(adapter.requests.where((u) => u.path == '/auth/login'), isEmpty);
    expect(find.text('Store s1'), findsOneWidget);
    expect(find.byKey(const Key('authSignOutButton')), findsOneWidget);

    // 8-11. Authenticated request 401s once, refreshes once, persists the
    // rotated pair, retries once and shows the catalog.
    await tester.tap(find.text('Categories'));
    await tester.pumpAndSettle();
    expect(find.text('Tea'), findsOneWidget);
    expect(adapter.requests.where((u) => u.path == '/auth/refresh').length, 1);
    expect(storage.session?.refreshToken, tokens2['refreshToken']);
    expect(
      adapter.requests.where((u) => u.path == '/t/s1/categories').length,
      2,
    );

    // Back to the store home, which hosts the sign-out action.
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Store s1'), findsOneWidget);

    // 12-13. Logout: server call + local clear, back to guest on the same
    // tenant store.
    await tester.tap(find.byKey(const Key('authSignOutButton')));
    await tester.pumpAndSettle();
    expect(adapter.requests.where((u) => u.path == '/auth/logout').length, 1);
    expect(storage.session, isNull);
    expect(container.read(sessionControllerProvider).isCustomer, isFalse);
    expect(find.text('Store s1'), findsOneWidget);
    expect(find.byKey(const Key('authSignInButton')), findsOneWidget);
  });
}
