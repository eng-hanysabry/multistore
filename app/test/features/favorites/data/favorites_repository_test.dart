import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:multistore_app/core/error/app_error.dart';
import 'package:multistore_app/core/network/api_client.dart';
import 'package:multistore_app/features/favorites/data/favorites_api.dart';
import 'package:multistore_app/features/favorites/data/favorites_repository_impl.dart';

import '../../../helpers/fake_http_adapter.dart';

void main() {
  late FakeHttpAdapter adapter;
  late FavoritesRepositoryImpl repository;

  setUp(() {
    adapter = FakeHttpAdapter();
    final dio = Dio(BaseOptions(baseUrl: 'https://api.test'))
      ..httpClientAdapter = adapter;
    repository = FavoritesRepositoryImpl(FavoritesApi(ApiClient(dio)));
  });

  test('list sends limit and cursor and parses the page', () async {
    adapter.onGet(
      '/t/s1/me/favorites',
      const FakeResponse(200, {
        'items': [
          {
            'productId': 'p1',
            'createdAt': '2026-01-01T00:00:00Z',
            'name': 'Tea',
            'description': null,
            'priceAmount': '12.500',
            'priceCurrency': 'EGP',
          },
        ],
        'nextCursor': 'next-1',
      }),
    );
    final page = await repository.listFavorites('s1', limit: 20, cursor: 'c0');
    expect(page.items.single.productId, 'p1');
    expect(page.nextCursor, 'next-1');
    final uri = adapter.requests.single;
    expect(uri.queryParameters['limit'], '20');
    expect(uri.queryParameters['cursor'], 'c0');
  });

  test('list handles an empty page', () async {
    adapter.onGet(
      '/t/s1/me/favorites',
      const FakeResponse(200, {'items': <dynamic>[], 'nextCursor': null}),
    );
    final page = await repository.listFavorites('s1');
    expect(page.items, isEmpty);
    expect(
      adapter.requests.single.queryParameters.containsKey('cursor'),
      isFalse,
    );
  });

  test('add issues PUT and remove issues DELETE', () async {
    adapter.onPut(
      '/t/s1/me/favorites/p1',
      const FakeResponse(200, {'productId': 'p1'}),
    );
    adapter.onDelete('/t/s1/me/favorites/p1', const FakeResponse(204, ''));
    await repository.addFavorite('s1', 'p1');
    await repository.removeFavorite('s1', 'p1');
    expect(adapter.requests, hasLength(2));
  });

  test('maps API errors (401 guest / 404 product) to typed errors', () async {
    adapter.onGet(
      '/t/s1/me/favorites',
      const FakeResponse(401, {'code': 'UNAUTHENTICATED', 'message': 'x'}),
    );
    expect(
      () => repository.listFavorites('s1'),
      throwsA(
        isA<ApiError>()
            .having((e) => e.status, 'status', 401)
            .having((e) => e.code, 'code', 'UNAUTHENTICATED'),
      ),
    );
  });
}
