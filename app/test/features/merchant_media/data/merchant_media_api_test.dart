import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:multistore_app/core/config/environment.dart';
import 'package:multistore_app/core/error/app_error.dart';
import 'package:multistore_app/core/network/api_client.dart';
import 'package:multistore_app/core/network/dio_factory.dart';
import 'package:multistore_app/features/merchant_media/data/merchant_media_api.dart';
import 'package:multistore_app/features/merchant_media/domain/image_validation.dart';
import 'package:multistore_app/features/merchant_media/domain/operation_cancel.dart';

import '../../../helpers/fake_http_adapter.dart';
import '../../../helpers/fake_media_backend.dart';

void main() {
  late FakeHttpAdapter adapter;
  late MerchantMediaApi api;
  const base = '/t/acme/merchant/products/p1/media';

  setUp(() {
    adapter = FakeHttpAdapter();
    final dio = buildDio(const Environment(apiBaseUrl: 'https://api.test'));
    dio.httpClientAdapter = adapter;
    api = MerchantMediaApi(ApiClient(dio));
  });

  String raw() => latin1.decode(adapter.rawBodiesSeen.last);

  test(
    'upload: multipart field "file", neutral name, Idempotency-Key',
    () async {
      adapter.onPost(base, const FakeResponse(201, {'id': 'm1'}));
      final out = await api.upload(
        'acme',
        'p1',
        bytes: tinyPng,
        kind: ImageKind.png,
        idempotencyKey: 'key-1',
      );
      expect(out['id'], 'm1');
      expect(adapter.requests.single.path, base);
      expect(adapter.methods.single, 'POST');
      final headers = adapter.headersSeen.single;
      expect(headers['Idempotency-Key'], 'key-1');
      expect(
        headers['content-type'].toString(),
        startsWith('multipart/form-data'),
      );
      final body = raw();
      expect(body, contains('name="file"'));
      expect(body, contains('filename="product-image.png"'));
      expect(body, contains('image/png'));
      // No local path or original name can reach the backend.
      expect(body, isNot(contains('/data/')));
      expect(body, isNot(contains('/storage/')));
    },
  );

  test(
    'replace posts to the replace route without an Idempotency-Key',
    () async {
      adapter.onPost('$base/m1/replace', const FakeResponse(200, {'id': 'm1'}));
      await api.replace(
        'acme',
        'p1',
        'm1',
        bytes: fakeJpeg(),
        kind: ImageKind.jpeg,
      );
      expect(adapter.requests.single.path, '$base/m1/replace');
      expect(
        adapter.headersSeen.single.containsKey('Idempotency-Key'),
        isFalse,
      );
      expect(raw(), contains('filename="product-image.jpg"'));
    },
  );

  test('delete sends the key and accepts 204', () async {
    adapter.onDelete('$base/m1', const FakeResponse(204, ''));
    await api.delete('acme', 'p1', 'm1', 'key-2');
    expect(adapter.methods.single, 'DELETE');
    expect(adapter.headersSeen.single['Idempotency-Key'], 'key-2');
  });

  test('list reads the JSON array', () async {
    adapter.onGet(
      base,
      const FakeResponse(200, [
        {'id': 'm1'},
      ]),
    );
    expect(await api.list('acme', 'p1'), hasLength(1));
  });

  test('thumbnail asks for size=thumb on the public image route', () async {
    adapter.onGet(
      '/t/acme/products/p1/media/m1/image',
      FakeResponse(200, '', bytes: tinyPng),
    );
    final bytes = await api.thumbnail('acme', 'p1', 'm1');
    expect(bytes, isNotEmpty);
    expect(adapter.requests.single.queryParameters['size'], 'thumb');
  });

  test('an empty image body is invalid data', () async {
    adapter.onGet(
      '/t/acme/products/p1/media/m1/image',
      const FakeResponse(200, '', bytes: <int>[]),
    );
    await expectLater(
      api.thumbnail('acme', 'p1', 'm1'),
      throwsA(isA<InvalidDataError>()),
    );
  });

  test('ids are percent-encoded into the path', () async {
    adapter.onGet(
      '/t/a%20b/merchant/products/p%2F1/media',
      const FakeResponse(200, []),
    );
    await api.list('a b', 'p/1');
    expect(adapter.requests.single.path, contains('a%20b'));
  });

  test(
    '413, 415 and a STORAGE_FAILURE 500 are API errors; other 5xx are not',
    () async {
      for (final (status, code, expected) in [
        (413, 'PAYLOAD_TOO_LARGE', true),
        (415, 'UNSUPPORTED_MEDIA_TYPE', true),
        (500, 'STORAGE_FAILURE', true),
        (500, 'INTERNAL', false),
        (502, 'STORAGE_FAILURE', false),
      ]) {
        adapter.routes.clear();
        adapter.onPost(
          base,
          FakeResponse(status, {'code': code, 'message': 'x'}),
        );
        await expectLater(
          api.upload(
            'acme',
            'p1',
            bytes: tinyPng,
            kind: ImageKind.png,
            idempotencyKey: 'k',
          ),
          throwsA(
            expected
                ? isA<ApiError>().having((e) => e.code, 'code', code)
                : isA<UnexpectedError>(),
          ),
          reason: '$status $code',
        );
      }
    },
  );

  test('cancel aborts the upload before the answer', () async {
    final gate = Completer<void>();
    adapter.onPost(base, FakeResponse(201, const {}, gate: gate.future));
    final cancel = OperationCancel();
    final run = api.upload(
      'acme',
      'p1',
      bytes: tinyPng,
      kind: ImageKind.png,
      idempotencyKey: 'k',
      cancel: cancel,
    );
    final caught = expectLater(run, throwsA(anything));
    await Future<void>.delayed(const Duration(milliseconds: 10));
    cancel.cancel();
    gate.complete();
    await caught;
  });
}
