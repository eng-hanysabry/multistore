import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:multistore_app/core/error/app_error.dart';
import 'package:multistore_app/core/error/error_mapper.dart';

DioException _error(
  DioExceptionType type, {
  int? status,
  Object? data,
  Headers? headers,
}) {
  return DioException(
    type: type,
    requestOptions: RequestOptions(
      path: '/t/x/products',
      headers: const {'Authorization': 'Bearer SECRET-TOKEN'},
    ),
    response: status == null
        ? null
        : Response(
            requestOptions: RequestOptions(path: '/t/x/products'),
            statusCode: status,
            data: data,
            headers: headers ?? Headers(),
          ),
  );
}

void main() {
  group('parseRetryAfter', () {
    test('parses delay-seconds', () {
      expect(parseRetryAfter('12'), const Duration(seconds: 12));
      expect(parseRetryAfter(' 7 '), const Duration(seconds: 7));
    });

    test('null, zero, negative and malformed yield null (never invented)', () {
      expect(parseRetryAfter(null), isNull);
      expect(parseRetryAfter('0'), isNull);
      expect(parseRetryAfter('-3'), isNull);
      expect(parseRetryAfter('soon'), isNull);
      expect(parseRetryAfter('1.5'), isNull);
      expect(parseRetryAfter(''), isNull);
    });
  });

  group('mapDioException', () {
    test('timeouts map to TimeoutError', () {
      for (final type in [
        DioExceptionType.connectionTimeout,
        DioExceptionType.sendTimeout,
        DioExceptionType.receiveTimeout,
        DioExceptionType.transformTimeout,
      ]) {
        expect(mapDioException(_error(type)), isA<TimeoutError>());
      }
    });

    test('connection failure maps to ConnectionError', () {
      expect(
        mapDioException(_error(DioExceptionType.connectionError)),
        isA<ConnectionError>(),
      );
    });

    test('cancel maps to a non-surfaced marker and isCancellation sees it', () {
      final e = _error(DioExceptionType.cancel);
      expect(mapDioException(e), isA<UnexpectedError>());
      expect(isCancellation(e), isTrue);
      expect(isCancellation(const UnexpectedError()), isFalse);
    });

    test(
      '429 maps to RateLimitError with parsed Retry-After and requestId',
      () {
        final headers = Headers()..set('retry-after', '23');
        final error = mapDioException(
          _error(
            DioExceptionType.badResponse,
            status: 429,
            data: {
              'code': 'RATE_LIMITED',
              'message': 'Too many requests. Retry later.',
              'requestId': 'req-9',
            },
            headers: headers,
          ),
        );
        expect(error, isA<RateLimitError>());
        final rateLimited = error as RateLimitError;
        expect(rateLimited.retryAfter, const Duration(seconds: 23));
        expect(rateLimited.requestId, 'req-9');
      },
    );

    test('429 with malformed Retry-After carries no invented wait', () {
      final headers = Headers()..set('retry-after', 'whenever');
      final error = mapDioException(
        _error(DioExceptionType.badResponse, status: 429, headers: headers),
      ) as RateLimitError;
      expect(error.retryAfter, isNull);
    });

    test('404 maps to ApiError with envelope fields', () {
      final error = mapDioException(
        _error(
          DioExceptionType.badResponse,
          status: 404,
          data: {
            'code': 'NOT_FOUND',
            'message': 'Not found.',
            'requestId': 'req-1',
          },
        ),
      ) as ApiError;
      expect(error.status, 404);
      expect(error.code, 'NOT_FOUND');
      expect(error.requestId, 'req-1');
      expect(error.isNotFound, isTrue);
    });

    test('401 maps to ApiError isUnauthorized', () {
      final error = mapDioException(
        _error(
          DioExceptionType.badResponse,
          status: 401,
          data: {'code': 'UNAUTHORIZED', 'message': 'x'},
        ),
      ) as ApiError;
      expect(error.isUnauthorized, isTrue);
      expect(error.isNotFound, isFalse);
    });

    test('400/409 keep envelope, unknown body falls back safely', () {
      final e400 = mapDioException(
        _error(
          DioExceptionType.badResponse,
          status: 400,
          data: {'code': 'VALIDATION', 'message': 'bad'},
        ),
      ) as ApiError;
      expect(e400.code, 'VALIDATION');
      final e409 = mapDioException(
        _error(DioExceptionType.badResponse, status: 409, data: 'nope'),
      ) as ApiError;
      expect(e409.code, 'UNKNOWN');
    });

    test('500 and unknown types map to UnexpectedError', () {
      expect(
        mapDioException(_error(DioExceptionType.badResponse, status: 500)),
        isA<UnexpectedError>(),
      );
      expect(
        mapDioException(_error(DioExceptionType.unknown)),
        isA<UnexpectedError>(),
      );
      expect(
        mapDioException(_error(DioExceptionType.badCertificate)),
        isA<UnexpectedError>(),
      );
    });

    test('no secret leakage: request headers never reach the error', () {
      for (final type in DioExceptionType.values) {
        final mapped = mapDioException(
          _error(
            type,
            status: type == DioExceptionType.badResponse ? 401 : null,
          ),
        );
        expect(mapped.toString(), isNot(contains('SECRET-TOKEN')));
        expect(mapped.toString(), isNot(contains('Bearer')));
      }
    });
  });
}
