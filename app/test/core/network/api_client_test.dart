import 'package:flutter_test/flutter_test.dart';
import 'package:multistore_app/core/error/app_error.dart';
import 'package:multistore_app/core/network/api_client.dart';
import 'package:multistore_app/core/config/environment.dart';
import 'package:multistore_app/core/network/dio_factory.dart';

import '../../helpers/fake_http_adapter.dart';

void main() {
  late FakeHttpAdapter adapter;
  late ApiClient client;

  setUp(() {
    adapter = FakeHttpAdapter();
    final dio = buildDio(
      const Environment(apiBaseUrl: 'https://api.example.com/v1'),
    )..httpClientAdapter = adapter;
    client = ApiClient(dio);
  });

  test('joins request paths onto the base URL prefix', () async {
    adapter.onGet(
      '/v1/t/s1/categories',
      const FakeResponse(200, <String, Object?>{
        'items': [],
        'nextCursor': null,
      }),
    );
    final body = await client.getJson('/t/s1/categories');
    expect(body, <String, Object?>{'items': [], 'nextCursor': null});
    expect(
      adapter.requests.single.toString(),
      'https://api.example.com/v1/t/s1/categories',
    );
  });

  test('sends query parameters', () async {
    adapter.onGet(
      '/v1/t/s1/products',
      const FakeResponse(200, <String, Object?>{'items': []}),
    );
    await client.getJson(
      '/t/s1/products',
      queryParameters: {'q': 'tea', 'limit': '20'},
    );
    expect(adapter.requests.single.queryParameters['q'], 'tea');
    expect(adapter.requests.single.queryParameters['limit'], '20');
  });

  test('non-object JSON body is InvalidDataError', () async {
    adapter.onGet('/v1/t/s1/x', const FakeResponse(200, ['not', 'object']));
    expect(() => client.getJson('/t/s1/x'), throwsA(isA<InvalidDataError>()));
  });

  test('429 maps to RateLimitError with Retry-After from headers', () async {
    adapter.onGet(
      '/v1/t/s1/x',
      const FakeResponse(
        429,
        {
          'code': 'RATE_LIMITED',
          'message': 'Too many requests. Retry later.',
          'requestId': 'r1',
        },
        headers: {'retry-after': '30'},
      ),
    );
    await expectLater(
      () => client.getJson('/t/s1/x'),
      throwsA(
        isA<RateLimitError>().having(
          (e) => e.retryAfter,
          'retryAfter',
          const Duration(seconds: 30),
        ),
      ),
    );
  });

  test('404 maps to ApiError with envelope code', () async {
    adapter.onGet(
      '/v1/t/s1/x',
      const FakeResponse(404, {
        'code': 'NOT_FOUND',
        'message': 'Not found.',
        'requestId': 'r2',
      }),
    );
    await expectLater(
      () => client.getJson('/t/s1/x'),
      throwsA(isA<ApiError>().having((e) => e.code, 'code', 'NOT_FOUND')),
    );
  });
}
