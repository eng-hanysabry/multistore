import 'package:flutter_test/flutter_test.dart';
import 'package:multistore_app/core/error/app_error.dart';
import 'package:multistore_app/core/network/providers.dart';
import 'package:multistore_app/features/merchant_categories/application/merchant_categories_providers.dart';
import 'package:multistore_app/features/merchant_categories/data/merchant_category_dtos.dart';
import 'package:multistore_app/features/merchant_categories/domain/merchant_categories_repository.dart';
import 'package:multistore_app/features/merchant_categories/domain/merchant_category.dart';

import '../../../helpers/fake_category_backend.dart';
import '../../../helpers/fake_http_adapter.dart';
import '../../../helpers/merchant_harness.dart';

Map<String, Object?> _row([Map<String, Object?>? over]) => {
  'id': 'c1',
  'tenantId': 't',
  'name': 'Shoes',
  'status': 'PUBLISHED',
  'publishedAt': '2026-11-30T08:00:00.000Z',
  'createdBy': 'u',
  'createdAt': '2026-11-30T07:00:00.000Z',
  'updatedAt': '2026-11-30T07:30:00.000Z',
  ...?over,
};

void main() {
  group('DTO parsing', () {
    test('maps a record and drops tenant and creator ids', () {
      final c = merchantCategoryFromJson(_row());
      expect(c.id, 'c1');
      expect(c.name, 'Shoes');
      expect(c.status, CategoryStatus.published);
      expect(c.publishedAt, DateTime.utc(2026, 11, 30, 8));
      expect(c.createdAt, isNotNull);
      expect(c.updatedAt, isNotNull);
    });
    test('draft has no publishedAt', () {
      final c = merchantCategoryFromJson(
        _row({'status': 'DRAFT', 'publishedAt': null}),
      );
      expect(c.isDraft, isTrue);
      expect(c.publishedAt, isNull);
    });
    test('unparseable timestamps become null, not errors', () {
      final c = merchantCategoryFromJson(_row({'createdAt': 'x'}));
      expect(c.createdAt, isNull);
    });
    final bad = <String, Object?>{
      'missing id': _row({'id': null}),
      'empty id': _row({'id': ''}),
      'numeric id': _row({'id': 5}),
      'missing name': _row({'name': null}),
      'numeric name': _row({'name': 5}),
      'unknown status': _row({'status': 'ARCHIVED'}),
      'lowercase status': _row({'status': 'draft'}),
      'missing status': _row({'status': null}),
      'not an object': 'x',
      'null': null,
    };
    bad.forEach((label, json) {
      test('rejects $label', () {
        expect(
          () => merchantCategoryFromJson(json),
          throwsA(isA<InvalidDataError>()),
        );
      });
    });
    test('one invalid item rejects the whole list', () {
      expect(
        () => merchantCategoriesFromJson([
          _row(),
          _row({'status': 'x'}),
        ]),
        throwsA(isA<InvalidDataError>()),
      );
    });
    test('list keeps backend order, empty list is fine', () {
      expect(merchantCategoriesFromJson(const []), isEmpty);
      final list = merchantCategoriesFromJson([
        _row({'id': 'b'}),
        _row({'id': 'a'}),
      ]);
      expect(list.map((c) => c.id), ['b', 'a']);
    });
  });

  group('API requests', () {
    late MerchantHarness h;
    late FakeCategoryBackend backend;
    late MerchantCategoriesRepositoryHolder repo;

    setUp(() {
      h = MerchantHarness();
      backend = FakeCategoryBackend();
      h.adapter.handler = backend.handle;
      repo = MerchantCategoriesRepositoryHolder(h);
    });
    tearDown(() => h.dispose());

    test('list: GET, bare array, no body, no tenant header or query', () async {
      backend.add('Shoes', status: 'PUBLISHED');
      backend.add('Hats');
      final items = await repo.repo.list('acme');
      expect(items.map((c) => c.name), ['Shoes', 'Hats']);
      expect(h.adapter.methods.single, 'GET');
      expect(h.adapter.requests.single.path, '/t/acme/merchant/categories');
      expect(h.adapter.requests.single.query, isEmpty);
      final headers = h.adapter.headersSeen.single.keys.map(
        (k) => k.toLowerCase(),
      );
      expect(headers.any((k) => k.contains('tenant')), isFalse);
    });
    test('create: POST name only with an Idempotency-Key', () async {
      final c = await repo.repo.create('acme', 'Hats', idempotencyKey: 'k-1');
      expect(c.isDraft, isTrue);
      final r = backend.seen.single;
      expect(r.method, 'POST');
      expect(r.path, '/t/acme/merchant/categories');
      expect(r.key, 'k-1');
      expect(r.body, {'name': 'Hats'});
    });
    test('rename: PATCH name only, no Idempotency-Key', () async {
      final row = backend.add('Hats');
      final c = await repo.repo.rename('acme', row['id']! as String, 'Caps');
      expect(c.name, 'Caps');
      final r = backend.seen.single;
      expect(r.method, 'PATCH');
      expect(r.path, '/t/acme/merchant/categories/${row['id']}');
      expect(r.key, isNull);
      expect(r.body, {'name': 'Caps'});
    });
    test('publish: POST with Idempotency-Key', () async {
      final row = backend.add('Hats');
      final c = await repo.repo.publish(
        'acme',
        row['id']! as String,
        idempotencyKey: 'k-2',
      );
      expect(c.isPublished, isTrue);
      final r = backend.seen.single;
      expect(r.method, 'POST');
      expect(r.path, endsWith('/${row['id']}/publish'));
      expect(r.key, 'k-2');
    });
    test('unpublish: POST without an Idempotency-Key', () async {
      final row = backend.add('Hats', status: 'PUBLISHED');
      final c = await repo.repo.unpublish('acme', row['id']! as String);
      expect(c.isDraft, isTrue);
      final r = backend.seen.single;
      expect(r.path, endsWith('/${row['id']}/unpublish'));
      expect(r.key, isNull);
    });
    test('delete: DELETE, 204, row removed', () async {
      final row = backend.add('Hats');
      await repo.repo.delete('acme', row['id']! as String);
      expect(backend.seen.single.method, 'DELETE');
      expect(backend.rows, isEmpty);
    });
    test('path segments are URL-encoded', () async {
      await expectLater(
        repo.repo.rename('a/b', 'x y', 'N'),
        throwsA(isA<AppError>()),
      );
      expect(h.adapter.requests.single.path, isNot(contains(' ')));
    });
    test('wrong-shaped success body is InvalidDataError', () async {
      backend.failNextMethod('POST', const FakeResponse(201, {'id': 'x'}));
      await expectLater(
        repo.repo.create('acme', 'A', idempotencyKey: 'k'),
        throwsA(isA<InvalidDataError>()),
      );
    });
    test('list that is not an array is InvalidDataError', () async {
      backend.failNextMethod('GET', const FakeResponse(200, {'a': 1}));
      await expectLater(
        repo.repo.list('acme'),
        throwsA(isA<InvalidDataError>()),
      );
    });
    test('API errors surface as typed ApiError with code', () async {
      backend.failNextMethod(
        'DELETE',
        FakeCategoryBackend.error(409, 'CATEGORY_IN_USE'),
      );
      final row = backend.add('Hats');
      try {
        await repo.repo.delete('acme', row['id']! as String);
        fail('should throw');
      } on ApiError catch (e) {
        expect(e.status, 409);
        expect(e.code, 'CATEGORY_IN_USE');
      }
    });
  });
}

/// Reads the repository through the real providers (shared ApiClient).
class MerchantCategoriesRepositoryHolder {
  MerchantCategoriesRepositoryHolder(this.h);
  final MerchantHarness h;
  MerchantCategoriesRepository get repo =>
      h.container.read(merchantCategoriesRepositoryProvider);
}
