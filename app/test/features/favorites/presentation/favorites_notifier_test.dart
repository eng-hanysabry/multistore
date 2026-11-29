import 'dart:async';

import 'package:multistore_app/core/storage/token_storage.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:multistore_app/core/error/app_error.dart';
import 'package:multistore_app/core/network/providers.dart';
import 'package:multistore_app/features/catalog/catalog.dart';
import 'package:multistore_app/features/favorites/domain/favorites_models.dart';
import 'package:multistore_app/features/favorites/presentation/favorites_providers.dart';

import '../../../helpers/fake_token_storage.dart';

class FakeFavoritesRepository implements FavoritesRepository {
  final pages = <String, CatalogPage<FavoriteEntry>>{};
  final failOn = <String, AppError>{};
  final calls = <String>[];
  final addGates = <String, Future<void>>{};

  FavoriteEntry entry(String id) => FavoriteEntry(
    productId: id,
    createdAt: '2026-01-01T00:00:00Z',
    name: 'Product $id',
    priceAmount: '1.000',
    priceCurrency: 'EGP',
  );

  @override
  Future<CatalogPage<FavoriteEntry>> listFavorites(
    String tenantCode, {
    int? limit,
    String? cursor,
  }) async {
    calls.add('list:$tenantCode:${cursor ?? '-'}');
    final error = failOn['list'];
    if (error != null) throw error;
    return pages[cursor ?? ''] ??
        const CatalogPage(items: [], nextCursor: null);
  }

  @override
  Future<void> addFavorite(String tenantCode, String productId) async {
    calls.add('add:$tenantCode:$productId');
    final gate = addGates[productId];
    if (gate != null) await gate;
    final error = failOn['add:$productId'];
    if (error != null) throw error;
  }

  @override
  Future<void> removeFavorite(String tenantCode, String productId) async {
    calls.add('remove:$tenantCode:$productId');
    final error = failOn['remove:$productId'];
    if (error != null) throw error;
  }
}

Future<ProviderContainer> customerContainer(
  FakeFavoritesRepository repo,
) async {
  final storage = FakeTokenStorage();
  await storage.writeSession(
    const StoredSession(
      accessToken: 'a',
      accessTokenExpiresIn: 900,
      refreshToken: '11111111-1111-1111-1111-111111111111',
    ),
  );
  final container = ProviderContainer(
    overrides: [
      tokenStorageProvider.overrideWithValue(storage),
      favoritesRepositoryProvider.overrideWithValue(repo),
    ],
  );
  // Let startup restoration finish.
  await Future<void>.delayed(Duration.zero);
  return container;
}

void main() {
  test('guest never loads favorites', () async {
    final repo = FakeFavoritesRepository();
    final container = ProviderContainer(
      overrides: [
        tokenStorageProvider.overrideWithValue(FakeTokenStorage()),
        favoritesRepositoryProvider.overrideWithValue(repo),
      ],
    );
    addTearDown(container.dispose);
    await Future<void>.delayed(Duration.zero);
    final state = container.read(favoritesProvider('s1'));
    expect(state.isCustomer, isFalse);
    expect(repo.calls, isEmpty);
    // A guest toggle is rejected without any request.
    await container.read(favoritesProvider('s1').notifier).toggleFavorite('p1');
    expect(repo.calls, isEmpty);
  });

  test('customer first load fetches the first page', () async {
    final repo = FakeFavoritesRepository()
      ..pages[''] = const CatalogPage(
        items: [FavoriteEntry(productId: 'p1', createdAt: 'c', name: 'Tea')],
        nextCursor: 'n1',
      );
    final container = await customerContainer(repo);
    addTearDown(container.dispose);
    final sub = container.listen(favoritesProvider('s1'), (_, _) {});
    addTearDown(sub.close);
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);
    final state = container.read(favoritesProvider('s1'));
    expect(state.isCustomer, isTrue);
    expect(state.list.items.map((e) => e.productId), ['p1']);
    expect(state.list.nextCursor, 'n1');
    expect(state.favoriteIds, contains('p1'));
    expect(repo.calls, ['list:s1:-']);
  });

  test('loadMore appends the next page and dedupes', () async {
    final repo = FakeFavoritesRepository()
      ..pages[''] = const CatalogPage(
        items: [FavoriteEntry(productId: 'p1', createdAt: 'c', name: 'A')],
        nextCursor: 'n1',
      )
      ..pages['n1'] = const CatalogPage(
        items: [
          FavoriteEntry(productId: 'p1', createdAt: 'c', name: 'A'),
          FavoriteEntry(productId: 'p2', createdAt: 'c', name: 'B'),
        ],
        nextCursor: null,
      );
    final container = await customerContainer(repo);
    addTearDown(container.dispose);
    container.listen(favoritesProvider('s1'), (_, _) {});
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);
    final notifier = container.read(favoritesProvider('s1').notifier);
    await Future.wait([notifier.loadMore(), notifier.loadMore()]);
    final state = container.read(favoritesProvider('s1'));
    // The duplicate concurrent load was dropped: one page-2 request.
    expect(repo.calls.where((c) => c == 'list:s1:n1'), hasLength(1));
    expect(state.list.items.map((e) => e.productId), ['p1', 'p2']);
    expect(state.list.nextCursor, isNull);
  });

  test(
    'toggle add confirms with the server, then updates ids and list',
    () async {
      final repo = FakeFavoritesRepository()
        ..pages[''] = const CatalogPage(items: [], nextCursor: null);
      final container = await customerContainer(repo);
      addTearDown(container.dispose);
      container.listen(favoritesProvider('s1'), (_, _) {});
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      await container
          .read(favoritesProvider('s1').notifier)
          .toggleFavorite('p9');
      final state = container.read(favoritesProvider('s1'));
      expect(repo.calls, contains('add:s1:p9'));
      expect(state.favoriteIds, contains('p9'));
      expect(state.pendingToggles, isEmpty);
    },
  );

  test('toggle failure keeps the old state and rethrows', () async {
    final repo = FakeFavoritesRepository()
      ..pages[''] = const CatalogPage(items: [], nextCursor: null)
      ..failOn['add:p1'] = const ConnectionError();
    final container = await customerContainer(repo);
    addTearDown(container.dispose);
    container.listen(favoritesProvider('s1'), (_, _) {});
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);
    await expectLater(
      container.read(favoritesProvider('s1').notifier).toggleFavorite('p1'),
      throwsA(isA<ConnectionError>()),
    );
    final state = container.read(favoritesProvider('s1'));
    expect(state.favoriteIds, isNot(contains('p1')));
    expect(state.pendingToggles, isEmpty);
  });

  test('a second tap while in flight is ignored', () async {
    final repo = FakeFavoritesRepository()
      ..pages[''] = const CatalogPage(items: [], nextCursor: null);
    final completer = Completer<void>();
    repo.addGates['p1'] = completer.future;
    final container = await customerContainer(repo);
    addTearDown(container.dispose);
    container.listen(favoritesProvider('s1'), (_, _) {});
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);
    final notifier = container.read(favoritesProvider('s1').notifier);
    final first = notifier.toggleFavorite('p1');
    expect(container.read(favoritesProvider('s1')).pendingToggles, {'p1'});
    final second = notifier.toggleFavorite('p1');
    completer.complete();
    await Future.wait([first, second]);
    expect(repo.calls.where((c) => c == 'add:s1:p1'), hasLength(1));
  });

  test('remove drops the entry from ids and the loaded list', () async {
    final repo = FakeFavoritesRepository()
      ..pages[''] = const CatalogPage(
        items: [FavoriteEntry(productId: 'p1', createdAt: 'c', name: 'Tea')],
        nextCursor: null,
      );
    final container = await customerContainer(repo);
    addTearDown(container.dispose);
    container.listen(favoritesProvider('s1'), (_, _) {});
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);
    await container.read(favoritesProvider('s1').notifier).toggleFavorite('p1');
    final state = container.read(favoritesProvider('s1'));
    expect(repo.calls, contains('remove:s1:p1'));
    expect(state.favoriteIds, isNot(contains('p1')));
    expect(state.list.items, isEmpty);
  });

  test('tenant isolation: each tenant has its own state', () async {
    final repo = FakeFavoritesRepository();
    final container = await customerContainer(repo);
    addTearDown(container.dispose);
    container.listen(favoritesProvider('s1'), (_, _) {});
    container.listen(favoritesProvider('s2'), (_, _) {});
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);
    expect(repo.calls, containsAll(['list:s1:-', 'list:s2:-']));
    await container.read(favoritesProvider('s2').notifier).toggleFavorite('p1');
    expect(container.read(favoritesProvider('s1')).favoriteIds, isEmpty);
    expect(container.read(favoritesProvider('s2')).favoriteIds, {'p1'});
  });

  test(
    'session end clears all favorites state (no cross-account leak)',
    () async {
      final repo = FakeFavoritesRepository()
        ..pages[''] = const CatalogPage(
          items: [FavoriteEntry(productId: 'p1', createdAt: 'c', name: 'Tea')],
          nextCursor: null,
        );
      final storage = FakeTokenStorage();
      await storage.writeSession(
        const StoredSession(
          accessToken: 'a',
          accessTokenExpiresIn: 900,
          refreshToken: '11111111-1111-1111-1111-111111111111',
        ),
      );
      final container = ProviderContainer(
        overrides: [
          tokenStorageProvider.overrideWithValue(storage),
          favoritesRepositoryProvider.overrideWithValue(repo),
        ],
      );
      addTearDown(container.dispose);
      await Future<void>.delayed(Duration.zero);
      container.listen(favoritesProvider('s1'), (_, _) {});
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      expect(container.read(favoritesProvider('s1')).favoriteIds, {'p1'});
      await container.read(sessionControllerProvider.notifier).sessionRevoked();
      await Future<void>.delayed(Duration.zero);
      final state = container.read(favoritesProvider('s1'));
      expect(state.isCustomer, isFalse);
      expect(state.favoriteIds, isEmpty);
      expect(state.list.items, isEmpty);
    },
  );
}
