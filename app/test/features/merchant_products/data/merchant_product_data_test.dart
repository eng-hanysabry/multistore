import 'package:flutter_test/flutter_test.dart';
import 'package:multistore_app/core/error/app_error.dart';
import 'package:multistore_app/features/merchant_products/application/merchant_products_providers.dart';
import 'package:multistore_app/features/merchant_products/data/merchant_product_dtos.dart';
import 'package:multistore_app/features/merchant_products/domain/merchant_product.dart';
import 'package:multistore_app/features/merchant_products/domain/merchant_products_repository.dart';
import 'package:multistore_app/features/merchant_products/domain/product_input.dart';

import '../../../helpers/fake_product_backend.dart';
import '../../../helpers/merchant_harness.dart';

Map<String, Object?> _row([Map<String, Object?>? over]) => {
  'id': 'p1',
  'tenantId': 't',
  'categoryId': '00000001-0000-4000-8000-000000000000',
  'name': 'Shoe',
  'description': 'Nice',
  'priceAmount': '10.500',
  'priceCurrency': 'EGP',
  'status': 'DRAFT',
  'publishedAt': null,
  'createdBy': 'u',
  'createdAt': '2026-11-30T07:00:00.000Z',
  'updatedAt': '2026-11-30T07:30:00.000Z',
  ...?over,
};

void main() {
  group('ProductRecord parsing', () {
    test('maps every field; priceAmount stays the decimal STRING', () {
      final p = merchantProductFromJson(_row());
      expect(p.id, 'p1');
      expect(p.name, 'Shoe');
      expect(p.description, 'Nice');
      expect(p.categoryId, isNotNull);
      expect(p.priceAmount, '10.500');
      expect(p.priceAmount, isA<String>());
      expect(p.priceCurrency, 'EGP');
      expect(p.status, ProductStatus.draft);
      expect(p.publishedAt, isNull);
      expect(p.createdAt, DateTime.utc(2026, 11, 30, 7));
      expect(p.updatedAt, isNotNull);
    });
    test('nullable fields may be null', () {
      final p = merchantProductFromJson(
        _row({
          'categoryId': null,
          'description': null,
          'priceAmount': null,
          'priceCurrency': null,
        }),
      );
      expect(p.categoryId, isNull);
      expect(p.description, isNull);
      expect(p.priceAmount, isNull);
      expect(p.priceCurrency, isNull);
    });
    test('a numeric priceAmount is kept as text, not computed with', () {
      expect(
        merchantProductFromJson(_row({'priceAmount': 12.5})).priceAmount,
        '12.5',
      );
    });
    test('published record has publishedAt', () {
      final p = merchantProductFromJson(
        _row({
          'status': 'PUBLISHED',
          'publishedAt': '2026-11-30T08:00:00.000Z',
        }),
      );
      expect(p.isPublished, isTrue);
      expect(p.publishedAt, DateTime.utc(2026, 11, 30, 8));
    });
    final bad = <String, Object?>{
      'missing id': _row({'id': null}),
      'empty id': _row({'id': ''}),
      'missing name': _row({'name': null}),
      'unknown status': _row({'status': 'ARCHIVED'}),
      'lowercase status': _row({'status': 'draft'}),
      'object price': _row({'priceAmount': <String, Object?>{}}),
      'numeric description': _row({'description': 5}),
      'numeric currency': _row({'priceCurrency': 5}),
      'numeric category': _row({'categoryId': 5}),
      'not an object': 'x',
      'null': null,
    };
    bad.forEach((label, json) {
      test('rejects $label', () {
        expect(
          () => merchantProductFromJson(json),
          throwsA(isA<InvalidDataError>()),
        );
      });
    });
    test('one invalid item rejects the whole list; order is kept', () {
      expect(
        () => merchantProductsFromJson([
          _row(),
          _row({'status': 'x'}),
        ]),
        throwsA(isA<InvalidDataError>()),
      );
      expect(merchantProductsFromJson(const []), isEmpty);
      expect(
        merchantProductsFromJson([
          _row({'id': 'b'}),
          _row({'id': 'a'}),
        ]).map((p) => p.id),
        ['b', 'a'],
      );
    });
  });

  group('API request contracts (mock server only)', () {
    late MerchantHarness h;
    late FakeProductBackend backend;
    late MerchantProductsRepositoryHolder repo;

    setUp(() {
      h = MerchantHarness();
      backend = FakeProductBackend();
      h.adapter.handler = backend.handle;
      repo = MerchantProductsRepositoryHolder(h);
    });
    tearDown(() => h.dispose());

    ProductDraft draft({
      String price = '',
      String currency = '',
      String? category,
    }) => validateProductInput(
      ProductFormInput(
        name: 'Shoe',
        categoryId: category,
        price: price,
        currency: currency,
      ),
    ).draft!;

    test('list: GET bare array, no body, no tenant header or query', () async {
      backend.add('A');
      backend.add('B', status: 'PUBLISHED');
      final items = await repo.repo.list('acme');
      expect(items.map((p) => p.name), ['A', 'B']);
      expect(h.adapter.methods.single, 'GET');
      expect(h.adapter.requests.single.path, '/t/acme/merchant/products');
      expect(h.adapter.requests.single.query, isEmpty);
      final headers = h.adapter.headersSeen.single.keys.map(
        (k) => k.toLowerCase(),
      );
      expect(headers.any((k) => k.contains('tenant')), isFalse);
    });
    test('get: GET one product by id', () async {
      final row = backend.add('A');
      final p = await repo.repo.get('acme', row['id']! as String);
      expect(p.name, 'A');
      expect(
        backend.seen.single.path,
        '/t/acme/merchant/products/${row['id']}',
      );
    });
    test('create: POST with Idempotency-Key and a JSON NUMBER price', () async {
      final created = await repo.repo.create(
        'acme',
        draft(price: '10.125', currency: 'EGP'),
        idempotencyKey: 'k-1',
      );
      final r = backend.seen.single;
      expect(r.method, 'POST');
      expect(r.key, 'k-1');
      expect(r.body, {
        'name': 'Shoe',
        'priceAmount': 10.125,
        'priceCurrency': 'EGP',
      });
      expect((r.body! as Map)['priceAmount'], isA<num>());
      expect((r.body! as Map)['priceAmount'], isNot(isA<String>()));
      expect(
        created.priceAmount,
        '10.125',
        reason: 'response parsed as String',
      );
    });
    test(
      'create with 1, 2 and 3 decimals is accepted by the server rules',
      () async {
        for (final v in ['10.5', '10.50', '10.125']) {
          final p = await repo.repo.create(
            'acme',
            draft(price: v, currency: 'USD'),
            idempotencyKey: 'k-$v',
          );
          expect(p.priceAmount, isNotNull, reason: v);
        }
      },
    );
    test('create without price sends neither price field', () async {
      await repo.repo.create('acme', draft(), idempotencyKey: 'k');
      expect(backend.seen.single.body, {'name': 'Shoe'});
    });
    test(
      'update: PATCH changed fields only, no Idempotency-Key, no null',
      () async {
        final row = backend.add('A', description: 'old');
        await repo.repo.update('acme', row['id']! as String, {'name': 'B'});
        final r = backend.seen.single;
        expect(r.method, 'PATCH');
        expect(r.key, isNull);
        expect(r.body, {'name': 'B'});
      },
    );
    test('update price: number again, pair together', () async {
      final row = backend.add('A', priceAmount: '1.000', priceCurrency: 'EGP');
      final p = await repo.repo.update('acme', row['id']! as String, {
        'priceAmount': 12.5,
        'priceCurrency': 'EGP',
      });
      expect((backend.seen.single.body! as Map)['priceAmount'], isA<num>());
      expect(p.priceAmount, '12.500');
    });
    test('publish: POST empty body with an Idempotency-Key', () async {
      final row = backend.add('A');
      backend.images[row['id']! as String] = 1;
      final p = await repo.repo.publish(
        'acme',
        row['id']! as String,
        idempotencyKey: 'pk',
      );
      expect(p.isPublished, isTrue);
      final r = backend.seen.single;
      expect(r.path, endsWith('/publish'));
      expect(r.key, 'pk');
    });
    test('unpublish and delete send no Idempotency-Key', () async {
      final row = backend.add('A', status: 'PUBLISHED');
      final id = row['id']! as String;
      await repo.repo.unpublish('acme', id);
      await repo.repo.delete('acme', id);
      expect(backend.seen.map((r) => (r.method, r.key)), [
        ('POST', null),
        ('DELETE', null),
      ]);
      expect(backend.seen.first.path, endsWith('/unpublish'));
    });
    test('the tenant code is only a path segment', () async {
      await repo.repo.list('acme');
      await repo.repo.create('acme', draft(), idempotencyKey: 'k');
      for (final r in backend.seen) {
        expect(r.path, startsWith('/t/acme/merchant/products'));
        expect(
          (r.body is Map
                  ? r.body! as Map<Object?, Object?>
                  : const <String, Object?>{})
              .containsKey('tenantCode'),
          isFalse,
        );
      }
    });
    test('API errors surface as typed ApiError with the code', () async {
      final row = backend.add('A');
      await expectLater(
        repo.repo.publish('acme', row['id']! as String, idempotencyKey: 'k'),
        throwsA(
          isA<ApiError>().having((e) => e.code, 'code', 'IMAGE_REQUIRED'),
        ),
      );
    });
  });
}

class MerchantProductsRepositoryHolder {
  MerchantProductsRepositoryHolder(this.h);
  final MerchantHarness h;
  MerchantProductsRepository get repo =>
      h.container.read(merchantProductsRepositoryProvider);
}
