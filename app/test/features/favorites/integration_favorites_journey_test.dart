import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:multistore_app/core/storage/token_storage.dart';
import 'package:material_ui/material_ui.dart';
import 'package:multistore_app/core/network/providers.dart';
import 'package:multistore_app/core/routing/app_router.dart';

import '../../helpers/fake_http_adapter.dart';
import '../../helpers/fake_token_storage.dart';
import '../../helpers/test_app.dart';

/// M3 integration journeys (A, B, E) over a Fake Dio adapter + fake secure
/// storage with the REAL api client, repository, interceptor, coordinator,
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
  const productsPage = {
    'items': [
      {
        'id': 'p1',
        'name': 'Green Tea',
        'description': null,
        'priceAmount': '12.500',
        'priceCurrency': 'EGP',
        'categoryId': null,
        'publishedAt': '2026-01-01T00:00:00Z',
        'imageUrl': null,
      },
    ],
    'nextCursor': null,
  };
  const favoritesWithP1 = {
    'items': [
      {
        'productId': 'p1',
        'createdAt': '2026-01-02T00:00:00Z',
        'name': 'Green Tea',
        'description': null,
        'priceAmount': '12.500',
        'priceCurrency': 'EGP',
      },
    ],
    'nextCursor': null,
  };
  const emptyFavorites = {'items': <dynamic>[], 'nextCursor': null};

  late FakeHttpAdapter adapter;
  late FakeTokenStorage storage;

  setUp(() {
    adapter = FakeHttpAdapter();
    storage = FakeTokenStorage();
  });

  testWidgets('Journey A: guest favorites tap → login (tenant kept) → back '
      'to the same store favorites', (tester) async {
    adapter.onGet(
      '/t/s1/store-profile',
      const FakeResponse(404, {'code': 'NOT_FOUND', 'message': 'x'}),
    );
    adapter.onPost('/auth/login', const FakeResponse(200, tokens1));
    adapter.onGet(
      '/t/s1/me/favorites',
      const FakeResponse(200, favoritesWithP1),
    );

    await tester.pumpWidget(buildTestApp(tokenStorage: storage));
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(
      tester.element(find.byType(Navigator).first),
      listen: false,
    );
    container.read(dioProvider).httpClientAdapter = adapter;

    // 1. Guest opens the store.
    await tester.enterText(find.byType(TextField), 's1');
    await tester.tap(find.byType(FilledButton));
    await tester.pumpAndSettle();

    // 2-3. Guest taps Favorites → redirected to Login, tenant preserved.
    await tester.tap(find.byKey(const Key('favoritesNavTile')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('authSubmitButton')), findsOneWidget);

    // 4. Login with the fake API.
    await tester.enterText(find.byKey(const Key('authEmailField')), 'a@b.co');
    await tester.enterText(
      find.byKey(const Key('authPasswordField')),
      'password123',
    );
    await tester.tap(find.byKey(const Key('authSubmitButton')));
    await tester.pumpAndSettle();

    // 5-6. Back in the same store's favorites (from-param), list loaded.
    expect(find.text('Favorites'), findsWidgets);
    expect(find.text('Green Tea'), findsOneWidget);
    expect(adapter.requests.any((u) => u.path == '/t/s1/me/favorites'), isTrue);
    expect(adapter.requests.any((u) => u.path.contains('/t/s2/')), isFalse);
  });

  testWidgets('Journey B: customer adds from products, removes from '
      'favorites; card and details stay in sync', (tester) async {
    await storage.writeSession(
      const StoredSession(
        accessToken: 'access-1',
        accessTokenExpiresIn: 900,
        refreshToken: '11111111-1111-1111-1111-111111111111',
      ),
    );
    adapter.onGet(
      '/t/s1/store-profile',
      const FakeResponse(404, {'code': 'NOT_FOUND', 'message': 'x'}),
    );
    adapter.onGet('/t/s1/products', const FakeResponse(200, productsPage));
    adapter.onGet(
      '/t/s1/products/p1',
      FakeResponse(200, productsPage['items']![0]),
    );
    adapter.onGet(
      '/t/s1/me/favorites',
      const FakeResponse(200, emptyFavorites),
    );
    adapter.onGet(
      '/t/s1/me/favorites',
      const FakeResponse(200, favoritesWithP1),
    );
    adapter.onGet(
      '/t/s1/me/favorites',
      const FakeResponse(200, favoritesWithP1),
    );
    adapter.onGet(
      '/t/s1/me/favorites',
      const FakeResponse(200, emptyFavorites),
    );
    adapter.onPut(
      '/t/s1/me/favorites/p1',
      const FakeResponse(200, {'productId': 'p1'}),
    );
    adapter.onDelete('/t/s1/me/favorites/p1', const FakeResponse(204, ''));

    await tester.pumpWidget(buildTestApp(tokenStorage: storage));
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(
      tester.element(find.byType(Navigator).first),
      listen: false,
    );
    container.read(dioProvider).httpClientAdapter = adapter;

    // 1. Customer opens the store and the products list.
    await tester.enterText(find.byType(TextField), 's1');
    await tester.tap(find.byType(FilledButton));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Products'));
    await tester.pumpAndSettle();
    expect(find.text('Green Tea'), findsOneWidget);

    // 2-3. Add the product; the button turns filled after the PUT succeeds.
    expect(find.byIcon(Icons.favorite_border), findsOneWidget);
    await tester.tap(find.byKey(const Key('favoriteButton_p1')));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.favorite), findsOneWidget);

    // 4. Open Favorites: the entry is listed.
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('favoritesNavTile')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('favoriteItem_p1')), findsOneWidget);

    // 5-6. Remove it: the list empties and the button state resets.
    await tester.tap(find.byKey(const Key('favoriteButton_p1')));
    await tester.pumpAndSettle();
    expect(find.text('No favorites yet'), findsOneWidget);

    // Card and details show the unfilled button again.
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Products'));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.favorite_border), findsOneWidget);
    await tester.tap(find.text('Green Tea'));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.favorite_border), findsOneWidget);
  });

  testWidgets('Journey E: 401 → single-flight refresh → served; refresh '
      'failure revokes the session and drops favorites', (tester) async {
    await storage.writeSession(
      const StoredSession(
        accessToken: 'access-1',
        accessTokenExpiresIn: 900,
        refreshToken: '11111111-1111-1111-1111-111111111111',
      ),
    );
    adapter.onGet(
      '/t/s1/me/favorites',
      const FakeResponse(401, {'code': 'TOKEN_INVALID', 'message': 'x'}),
    );
    adapter.onPost('/auth/refresh', const FakeResponse(200, tokens2));
    adapter.onGet(
      '/t/s1/me/favorites',
      const FakeResponse(200, favoritesWithP1),
    );

    adapter.onGet(
      '/t/s1/store-profile',
      const FakeResponse(404, {'code': 'NOT_FOUND', 'message': 'x'}),
    );
    await tester.pumpWidget(buildTestApp(tokenStorage: storage));
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(
      tester.element(find.byType(Navigator).first),
      listen: false,
    );
    container.read(dioProvider).httpClientAdapter = adapter;

    // Customer opens the store, then Favorites: 401 -> refresh -> served.
    await tester.enterText(find.byType(TextField), 's1');
    await tester.tap(find.byType(FilledButton));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('favoritesNavTile')));
    await tester.pumpAndSettle();
    expect(find.text('Green Tea'), findsOneWidget);

    // Now the refresh fails: session revoked, guest guard sends to login and
    // no customer favorites remain on screen.
    adapter.onGet(
      '/t/s1/me/favorites',
      const FakeResponse(401, {'code': 'TOKEN_INVALID', 'message': 'x'}),
      replace: true,
    );
    adapter.onPost(
      '/auth/refresh',
      const FakeResponse(401, {'code': 'TOKEN_INVALID', 'message': 'x'}),
      replace: true,
    );
    await tester.drag(find.text('Green Tea'), const Offset(0, 300));
    await tester.pumpAndSettle();
    // Session revoked: no customer data survives the downgrade.
    expect(container.read(sessionControllerProvider).isCustomer, isFalse);
    expect(storage.session, isNull);
    expect(find.text('Green Tea'), findsNothing);
    // The favorites route stays customer-only: a fresh navigation hits the
    // guest guard and lands on login with the tenant kept.
    container.read(routerProvider).go('/t/s1/favorites');
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('authSubmitButton')), findsOneWidget);
    // Single-flight: the pull fired two concurrent favorites GETs, both 401,
    // and they shared ONE refresh attempt (the second refresh call in the
    // whole journey). No request carried customer data after revocation.
    final favoritesCalls = adapter.requests
        .where((u) => u.path == '/t/s1/me/favorites')
        .length;
    final refreshCalls = adapter.requests
        .where((u) => u.path == '/auth/refresh')
        .length;
    expect(favoritesCalls, 4);
    expect(refreshCalls, 2);
  });
}
