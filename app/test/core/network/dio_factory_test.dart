import 'package:flutter_test/flutter_test.dart';
import 'package:multistore_app/core/config/environment.dart';
import 'package:dio/dio.dart';
import 'package:multistore_app/core/network/dio_factory.dart';

void main() {
  group('buildDio', () {
    test('uses API_BASE_URL as-is, with sane timeouts and JSON accept', () {
      final dio = buildDio(
        const Environment(apiBaseUrl: 'https://api.example.com/v1'),
      );
      expect(dio.options.baseUrl, 'https://api.example.com/v1');
      expect(dio.options.connectTimeout, const Duration(seconds: 10));
      expect(dio.options.receiveTimeout, const Duration(seconds: 15));
      expect(dio.options.sendTimeout, const Duration(seconds: 10));
      expect(dio.options.headers['Accept'], 'application/json');
      // No added interceptors: nothing can log headers or tokens (M0A).
      // (Dio always carries its internal content-type interceptor.)
      expect(dio.interceptors.any((i) => i is LogInterceptor), isFalse);
      expect(dio.interceptors.any((i) => i is InterceptorsWrapper), isFalse);
    });
  });

  group('resolveImageUrl', () {
    final base = Uri.parse('https://api.example.com');
    final prefixed = Uri.parse('https://host.example/api/v1');

    test('relative D3 path resolves against a plain origin', () {
      expect(
        resolveImageUrl(base, '/t/s1/products/p1/media/m1/image').toString(),
        'https://api.example.com/t/s1/products/p1/media/m1/image',
      );
    });

    test('base path prefix is preserved for leading-slash paths', () {
      expect(
        resolveImageUrl(
          prefixed,
          '/t/s1/products/p1/media/m1/image',
        ).toString(),
        'https://host.example/api/v1/t/s1/products/p1/media/m1/image',
      );
    });

    test('base path prefix trailing slash is handled', () {
      final trailing = Uri.parse('https://host.example/api/');
      expect(
        resolveImageUrl(trailing, '/t/s1/x').toString(),
        'https://host.example/api/t/s1/x',
      );
    });

    test('relative path without leading slash still resolves under prefix', () {
      expect(
        resolveImageUrl(prefixed, 't/s1/x').toString(),
        'https://host.example/api/v1/t/s1/x',
      );
    });

    test('absolute URL on the API origin is accepted', () {
      expect(
        resolveImageUrl(
          base,
          'https://api.example.com/t/s1/products/p1/media/m1/image',
        ).toString(),
        'https://api.example.com/t/s1/products/p1/media/m1/image',
      );
    });

    test('absolute URL on a foreign host or scheme is rejected', () {
      expect(resolveImageUrl(base, 'https://evil.example.com/t/s1/x'), isNull);
      expect(resolveImageUrl(base, 'http://api.example.com/t/s1/x'), isNull);
    });

    test('empty and unparsable values yield null', () {
      expect(resolveImageUrl(base, ''), isNull);
      expect(resolveImageUrl(base, 'ht tp://bad url'), isNull);
    });
  });
}
