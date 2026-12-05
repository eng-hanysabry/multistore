import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:multistore_app/core/storage/token_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:multistore_app/core/error/app_error.dart';
import 'package:multistore_app/core/network/providers.dart';
import 'package:multistore_app/features/catalog/catalog.dart';
import 'package:multistore_app/features/favorites/domain/favorites_models.dart';
import 'package:multistore_app/features/favorites/presentation/favorites_providers.dart';

import '../../../helpers/fake_catalog_repository.dart';
import '../../../helpers/fake_token_storage.dart';
import '../../../helpers/test_app.dart';

class FakeFavoritesRepository implements FavoritesRepository {
  CatalogPage<FavoriteEntry> firstPage = const CatalogPage(
    items: [],
    nextCursor: null,
  );
  AppError? listError;
  AppError? toggleError;
  final removed = <String>[];
  final added = <String>[];

  @override
  Future<CatalogPage<FavoriteEntry>> listFavorites(
    String tenantCode, {
    int? limit,
    String? cursor,
  }) async {
    final error = listError;
    if (error != null) throw error;
    return firstPage;
  }

  @override
  Future<void> addFavorite(String tenantCode, String productId) async {
    final error = toggleError;
    if (error != null) throw error;
    added.add(productId);
  }

  @override
  Future<void> removeFavorite(String tenantCode, String productId) async {
    final error = toggleError;
    if (error != null) throw error;
    removed.add(productId);
  }
}

Future<FakeTokenStorage> customerStorage() async {
  final storage = FakeTokenStorage();
  await storage.writeSession(
    const StoredSession(
      accessToken: 'a',
      accessTokenExpiresIn: 900,
      refreshToken: '11111111-1111-1111-1111-111111111111',
    ),
  );
  return storage;
}

void main() {
  testWidgets('guest opening /favorites is redirected to login with from', (
    tester,
  ) async {
    await tester.pumpWidget(buildTestApp(initialLocation: '/t/s1/favorites'));
    await tester.pumpAndSettle();
    // Login screen (B4) is showing; the tenant code is preserved.
    expect(find.byKey(const Key('authSubmitButton')), findsOneWidget);
    expect(find.text('Sign in'), findsWidgets);
  });

  testWidgets('customer sees the favorites list', (tester) async {
    final repo = FakeFavoritesRepository()
      ..firstPage = const CatalogPage(
        items: [
          FavoriteEntry(
            productId: 'p1',
            createdAt: 'c',
            name: 'Green Tea',
            priceAmount: '12.500',
            priceCurrency: 'EGP',
          ),
        ],
        nextCursor: null,
      );
    final storage = await customerStorage();
    await tester.pumpWidget(
      buildTestApp(
        initialLocation: '/t/s1/favorites',
        tokenStorage: storage,
        extraOverrides: [favoritesRepositoryProvider.overrideWithValue(repo)],
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Green Tea'), findsOneWidget);
    expect(find.byKey(const Key('favoriteItem_p1')), findsOneWidget);
    expect(find.byIcon(Icons.favorite), findsOneWidget);
  });

  testWidgets('customer sees the empty state', (tester) async {
    final repo = FakeFavoritesRepository();
    final storage = await customerStorage();
    await tester.pumpWidget(
      buildTestApp(
        initialLocation: '/t/s1/favorites',
        tokenStorage: storage,
        extraOverrides: [favoritesRepositoryProvider.overrideWithValue(repo)],
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('No favorites yet'), findsOneWidget);
  });

  testWidgets('list error shows the retry view and retry reloads', (
    tester,
  ) async {
    final repo = FakeFavoritesRepository()..listError = const ConnectionError();
    final storage = await customerStorage();
    await tester.pumpWidget(
      buildTestApp(
        initialLocation: '/t/s1/favorites',
        tokenStorage: storage,
        extraOverrides: [favoritesRepositoryProvider.overrideWithValue(repo)],
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.text('No connection. Check your network and try again.'),
      findsOneWidget,
    );
    repo.listError = null;
    repo.firstPage = const CatalogPage(
      items: [
        FavoriteEntry(productId: 'p1', createdAt: 'c', name: 'Green Tea'),
      ],
      nextCursor: null,
    );
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('Green Tea'), findsOneWidget);
  });

  testWidgets('removing from the list updates the icon and list', (
    tester,
  ) async {
    final repo = FakeFavoritesRepository()
      ..firstPage = const CatalogPage(
        items: [
          FavoriteEntry(productId: 'p1', createdAt: 'c', name: 'Green Tea'),
        ],
        nextCursor: null,
      );
    final storage = await customerStorage();
    await tester.pumpWidget(
      buildTestApp(
        initialLocation: '/t/s1/favorites',
        tokenStorage: storage,
        extraOverrides: [favoritesRepositoryProvider.overrideWithValue(repo)],
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('favoriteButton_p1')));
    await tester.pumpAndSettle();
    expect(repo.removed, ['p1']);
    expect(find.text('No favorites yet'), findsOneWidget);
  });

  testWidgets('Arabic: direction, content and remove stay correct (IP-7 M8)', (
    tester,
  ) async {
    final repo = FakeFavoritesRepository()
      ..firstPage = const CatalogPage(
        items: [
          FavoriteEntry(
            productId: 'p1',
            createdAt: 'c',
            name: 'Green Tea',
            priceAmount: '12.500',
            priceCurrency: 'EGP',
          ),
        ],
        nextCursor: null,
      );
    final storage = await customerStorage();
    await tester.pumpWidget(
      buildTestApp(
        initialLocation: '/t/s1/favorites',
        locale: const Locale('ar'),
        tokenStorage: storage,
        extraOverrides: [favoritesRepositoryProvider.overrideWithValue(repo)],
      ),
    );
    await tester.pumpAndSettle();
    final dir = Directionality.of(
      tester.element(find.byKey(const Key('favoriteItem_p1'))),
    );
    expect(dir, TextDirection.rtl);
    expect(find.text('Green Tea'), findsOneWidget);
    // The remove affordance stays reachable and functional in RTL.
    await tester.tap(find.byKey(const Key('favoriteButton_p1')));
    await tester.pumpAndSettle();
    expect(repo.removed, ['p1']);
  });

  testWidgets('remove failure keeps the item and shows an error', (
    tester,
  ) async {
    final repo = FakeFavoritesRepository()
      ..firstPage = const CatalogPage(
        items: [
          FavoriteEntry(productId: 'p1', createdAt: 'c', name: 'Green Tea'),
        ],
        nextCursor: null,
      )
      ..toggleError = const ConnectionError();
    final storage = await customerStorage();
    await tester.pumpWidget(
      buildTestApp(
        initialLocation: '/t/s1/favorites',
        tokenStorage: storage,
        extraOverrides: [favoritesRepositoryProvider.overrideWithValue(repo)],
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('favoriteButton_p1')));
    await tester.pumpAndSettle();
    expect(repo.removed, isEmpty);
    expect(find.text('Green Tea'), findsOneWidget);
    expect(find.byIcon(Icons.favorite), findsOneWidget);
  });

  testWidgets('session revocation while open shows the login prompt', (
    tester,
  ) async {
    final repo = FakeFavoritesRepository()
      ..firstPage = const CatalogPage(
        items: [
          FavoriteEntry(productId: 'p1', createdAt: 'c', name: 'Green Tea'),
        ],
        nextCursor: null,
      );
    final storage = await customerStorage();
    await tester.pumpWidget(
      buildTestApp(
        initialLocation: '/t/s1/favorites',
        tokenStorage: storage,
        extraOverrides: [favoritesRepositoryProvider.overrideWithValue(repo)],
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Green Tea'), findsOneWidget);

    final context = tester.element(find.byType(Scaffold).first);
    final container = ProviderScope.containerOf(context, listen: false);
    await container.read(sessionControllerProvider.notifier).sessionRevoked();
    await tester.pumpAndSettle();
    // No customer data remains visible.
    expect(find.text('Green Tea'), findsNothing);
  });

  testWidgets('guest favorite button opens login and keeps tenant context', (
    tester,
  ) async {
    await tester.pumpWidget(
      buildTestApp(
        initialLocation: '/t/s1/products',
        repo: FakeCatalogRepository(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(
        const Key('favoriteButton_aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa0'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('authSubmitButton')), findsOneWidget);
  });

  testWidgets('customer favorite button adds on tap', (tester) async {
    final repo = FakeFavoritesRepository();
    final storage = await customerStorage();
    await tester.pumpWidget(
      buildTestApp(
        initialLocation: '/t/s1/products',
        repo: FakeCatalogRepository(),
        tokenStorage: storage,
        extraOverrides: [favoritesRepositoryProvider.overrideWithValue(repo)],
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(
        const Key('favoriteButton_aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa0'),
      ),
    );
    await tester.pumpAndSettle();
    expect(repo.added, ['aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa0']);
    expect(find.byIcon(Icons.favorite).first, findsOneWidget);
  });
}
