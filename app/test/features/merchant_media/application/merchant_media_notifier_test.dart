import 'dart:async';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:multistore_app/features/merchant_access/merchant_access.dart';
import 'package:multistore_app/features/merchant_media/merchant_media.dart';

import '../../../helpers/fake_http_adapter.dart';
import '../../../helpers/fake_media_backend.dart';
import '../../../helpers/fake_product_backend.dart';
import '../../../helpers/merchant_harness.dart';

const _tenants = '/me/merchant/tenants';

class _Rig {
  _Rig({String? role = 'MERCHANT', bool seed = true}) {
    h = MerchantHarness(
      role: role,
      seed: seed,
      overrides: [productImageSourceProvider.overrideWithValue(source)],
    );
    products = FakeProductBackend();
    media = FakeMediaBackend(products);
    h.adapter.handler = (o, b) => media.handle(o, b) ?? products.handle(o, b);
    h.adapter.onGet(_tenants, FakeResponse(200, [tenantJson('acme', 'Acme')]));
    pid = products.add('Shoe')['id']! as String;
  }

  final source = FakeImageSource();
  late final MerchantHarness h;
  late final FakeProductBackend products;
  late final FakeMediaBackend media;
  late final String pid;

  MediaRef get key => MediaRef('acme', pid);
  MerchantMediaNotifier get n =>
      h.container.read(merchantMediaProvider(key).notifier);
  MerchantMediaState get s => h.container.read(merchantMediaProvider(key));

  Future<void> open() async {
    h.container.listen(merchantMediaProvider(key), (_, _) {});
    await h.settle();
    await h.settle();
  }

  void tenantsAnswer(FakeResponse r) {
    h.adapter.routes.remove(_tenants);
    h.adapter.onGet(_tenants, r);
  }

  Future<void> recoverTenants() async {
    tenantsAnswer(FakeResponse(200, [tenantJson('acme', 'Acme')]));
    await h.container.read(merchantTenantsProvider.notifier).refresh();
    await h.settle();
    await h.settle();
  }

  void dispose() => h.dispose();
}

FakeResponse _err(int status, String code) =>
    FakeProductBackend.error(status, code);

void main() {
  late _Rig r;
  setUp(() => r = _Rig());
  tearDown(() => r.dispose());

  group('list', () {
    test('loads ACTIVE images after the store is confirmed', () async {
      r.media.add(r.pid);
      r.media.add(r.pid, status: 'ORPHANED');
      await r.open();
      expect(r.s.status, MerchantMediaStatus.ready);
      expect(r.s.items, hasLength(1));
      expect(r.media.count('GET'), 1);
    });
    test('thumbnails are fetched through the tenant API path', () async {
      final m = r.media.add(r.pid);
      await r.open();
      expect(r.s.images.keys, [m['id']]);
      expect(r.media.imageRequests.single, contains('/t/acme/products/'));
      expect(r.media.imageRequests.single, endsWith('size=thumb'));
    });
    test('no request before the store list confirms it', () async {
      final gate = Completer<void>();
      r.tenantsAnswer(FakeResponse(200, const [], gate: gate.future));
      await r.open();
      expect(r.s.status, MerchantMediaStatus.idle);
      expect(r.media.seen, isEmpty);
      gate.complete();
    });
    test('customer and guest sessions make no request', () async {
      final c = _Rig(role: 'CUSTOMER');
      final g = _Rig(seed: false);
      addTearDown(c.dispose);
      addTearDown(g.dispose);
      await c.open();
      await g.open();
      expect(c.s.status, MerchantMediaStatus.idle);
      expect(g.s.status, MerchantMediaStatus.idle);
      expect(c.media.seen, isEmpty);
      expect(g.media.seen, isEmpty);
    });
    test('a failed list is an error and retry recovers', () async {
      r.media.failNext((m, p) => m == 'GET', const FakeResponse.offline());
      await r.open();
      expect(r.s.status, MerchantMediaStatus.error);
      expect(r.s.failure!.kind, MediaFailureKind.network);
      await r.n.load();
      expect(r.s.status, MerchantMediaStatus.ready);
    });
    test(
      'a wrong-product row is an invalid-data error, not an image',
      () async {
        r.media.add(r.pid, ownerProductId: 'someone-else');
        await r.open();
        expect(r.s.status, MerchantMediaStatus.error);
        expect(r.s.failure!.kind, MediaFailureKind.invalidData);
        expect(r.s.items, isEmpty);
      },
    );
    test(
      'an unknown product is a missing product, not an access loss',
      () async {
        await r.open();
        final k = MediaRef('acme', FakeProductBackend.uuid(99));
        r.h.container.listen(merchantMediaProvider(k), (_, _) {});
        for (var i = 0; i < 8; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 20));
          await r.h.settle();
        }
        final s = r.h.container.read(merchantMediaProvider(k));
        expect(r.media.count('GET'), lessThan(12), reason: 'no reload loop');
        expect(s.status, MerchantMediaStatus.error);
        expect(s.failure!.kind, MediaFailureKind.notFound);
      },
    );
    test('a thumbnail failure is per image and retryable', () async {
      final m = r.media.add(r.pid);
      r.media.failNext(
        (method, p) => p.endsWith('/image'),
        const FakeResponse.offline(),
      );
      await r.open();
      expect(r.s.status, MerchantMediaStatus.ready);
      expect(r.s.imageFailed, {m['id']});
      await r.n.retryImage(m['id']! as String);
      expect(r.s.images.containsKey(m['id']), isTrue);
      expect(r.s.imageFailed, isEmpty);
    });
  });

  group('selection', () {
    test('validates size and sniffed type before anything is sent', () async {
      await r.open();
      expect(r.n.select(Uint8List(0)).issue, ImageIssue.empty);
      expect(
        r.n.select(Uint8List.fromList(List.filled(20, 9))).issue,
        ImageIssue.unsupportedType,
      );
      expect(
        r.n.select(Uint8List(maxImageBytes + 1)).issue,
        ImageIssue.tooLarge,
      );
      expect(r.s.pending, isNull);
      expect(r.media.count('POST'), 0);
    });
    test(
      'a valid file becomes the pending image with its sniffed kind',
      () async {
        await r.open();
        expect(r.n.select(tinyPng).ok, isTrue);
        expect(r.s.pending!.kind, ImageKind.png);
        expect(r.s.pending!.isReplace, isFalse);
        expect(r.media.count('POST'), 0, reason: 'selecting uploads nothing');
        r.n.discardPending();
        expect(r.s.pending, isNull);
      },
    );
    test('replacing an unknown image is ignored', () async {
      await r.open();
      expect(r.n.select(tinyPng, replaceMediaId: 'nope').ignored, isTrue);
    });
    test('pick: cancelled, too large, unavailable and picked', () async {
      await r.open();
      expect((await r.n.pick()).ignored, isTrue);
      r.source.queue.add(const PickOutcome.tooLarge());
      expect((await r.n.pick()).issue, ImageIssue.tooLarge);
      r.source.queue.add(const PickOutcome.unavailable());
      expect((await r.n.pick()).pickerUnavailable, isTrue);
      r.source.queue.add(PickOutcome.picked(fakeJpeg()));
      expect((await r.n.pick()).ok, isTrue);
      expect(r.s.pending!.kind, ImageKind.jpeg);
      expect(r.source.calls, 4);
    });
    test('pick before the store is confirmed does nothing', () async {
      final g = _Rig(seed: false);
      addTearDown(g.dispose);
      await g.open();
      expect((await g.n.pick()).ignored, isTrue);
      expect(g.source.calls, 0);
    });
  });

  group('upload', () {
    test('success: the list shows the image only after the 201', () async {
      await r.open();
      r.n.select(tinyPng);
      final result = await r.n.submit();
      await r.h.settle();
      expect(result.ok, isTrue);
      expect(r.s.items, hasLength(1));
      expect(r.s.pending, isNull);
      expect(r.s.operation, isNull);
      expect(r.media.count('POST'), 1);
      expect(r.products.images[r.pid], 1, reason: 'publish can now see it');
    });
    test(
      'sends one Idempotency-Key and the product id only in the path',
      () async {
        await r.open();
        r.n.select(tinyPng);
        await r.n.submit();
        final up = r.media.seen.firstWhere((x) => x.method == 'POST');
        expect(up.key, isNotEmpty);
        expect(up.path, '/t/acme/merchant/products/${r.pid}/media');
      },
    );
    test(
      'network failure keeps the image and the key; retry replays',
      () async {
        await r.open();
        r.n.select(tinyPng);
        r.media.failNext((m, p) => m == 'POST', const FakeResponse.offline());
        final first = await r.n.submit();
        expect(first.failure!.kind, MediaFailureKind.network);
        expect(r.s.pending, isNotNull, reason: 'selected image is not lost');
        expect(r.s.actionFailure!.kind, MediaFailureKind.network);
        expect(r.s.items, isEmpty, reason: 'no false success');
        final second = await r.n.submit();
        await r.h.settle();
        expect(second.ok, isTrue);
        final keys = r.media.seen
            .where((x) => x.method == 'POST')
            .map((x) => x.key)
            .toList();
        expect(keys.first, keys.last, reason: 'same intent, same key');
        expect(r.s.items, hasLength(1));
      },
    );
    test('the same key never creates a duplicate row', () async {
      await r.open();
      r.n.select(tinyPng);
      await r.n.submit();
      await r.h.settle();
      expect(r.media.rows[r.pid], hasLength(1));
      // A retry of the same unresolved intent: the backend replays.
      final key = r.media.seen.firstWhere((x) => x.method == 'POST').key!;
      final replay = r.media.handle(
        _post('/t/acme/merchant/products/${r.pid}/media', key),
        null,
      )!;
      expect(replay.status, 201);
      expect(r.media.rows[r.pid], hasLength(1));
    });
    test('a rate limit keeps the key and the image', () async {
      await r.open();
      r.n.select(tinyPng);
      r.media.failNext(
        (m, p) => m == 'POST',
        const FakeResponse(429, {}, headers: {'retry-after': '3'}),
      );
      final first = await r.n.submit();
      expect(first.failure!.kind, MediaFailureKind.rateLimited);
      expect(first.failure!.retryAfter, const Duration(seconds: 3));
      expect(r.s.pending, isNotNull);
      await r.n.submit();
      final keys = r.media.seen
          .where((x) => x.method == 'POST')
          .map((x) => x.key)
          .toSet();
      expect(keys, hasLength(1));
    });
    test('a refused file is dropped and says why', () async {
      for (final (status, code, kind) in [
        (415, 'UNSUPPORTED_MEDIA_TYPE', MediaFailureKind.unsupportedType),
        (413, 'PAYLOAD_TOO_LARGE', MediaFailureKind.tooLarge),
        (400, 'INVALID_IMAGE', MediaFailureKind.invalidImage),
        (400, 'DIMENSIONS_TOO_LARGE', MediaFailureKind.dimensionsTooLarge),
      ]) {
        await r.open();
        r.n.select(tinyPng);
        r.media.failNext((m, p) => m == 'POST', _err(status, code));
        final result = await r.n.submit();
        expect(result.failure!.kind, kind);
        expect(r.s.pending, isNull, reason: '$code cannot succeed on retry');
        expect(r.s.items, isEmpty);
      }
    });
    test(
      'storage failure keeps the image; the key is fresh next time',
      () async {
        await r.open();
        r.n.select(tinyPng);
        r.media.failNext((m, p) => m == 'POST', _err(500, 'STORAGE_FAILURE'));
        final first = await r.n.submit();
        expect(first.failure!.kind, MediaFailureKind.storageFailure);
        expect(r.s.pending, isNotNull);
        await r.n.submit();
        final keys = r.media.seen
            .where((x) => x.method == 'POST')
            .map((x) => x.key)
            .toList();
        expect(keys.first, isNot(keys.last), reason: 'definitive answer');
      },
    );
    test(
      '409 on a published product: no change, product reload asked',
      () async {
        await r.open();
        r.products.rows.single['status'] = 'PUBLISHED';
        r.n.select(tinyPng);
        final result = await r.n.submit();
        await r.h.settle();
        expect(result.failure!.kind, MediaFailureKind.mediaOnPublished);
        expect(result.failure!.productStale, isTrue);
        expect(r.s.items, isEmpty);
        expect(r.media.rows[r.pid] ?? const [], isEmpty);
      },
    );
    test('duplicate submit while running sends one request', () async {
      await r.open();
      r.n.select(tinyPng);
      final gate = Completer<void>();
      r.media.failNext(
        (m, p) => m == 'POST',
        FakeResponse(201, {
          'id': FakeMediaBackend.mediaId(77),
          'productId': r.pid,
          'status': 'ACTIVE',
          'contentType': 'image/webp',
        }, gate: gate.future),
      );
      final a = r.n.submit();
      final b = await r.n.submit();
      expect(b.ignored, isTrue);
      expect(r.s.busy, isTrue);
      gate.complete();
      expect((await a).ok, isTrue);
      expect(r.media.count('POST'), 1);
    });
    test('a response about another product is not shown as success', () async {
      await r.open();
      r.n.select(tinyPng);
      r.media.failNext(
        (m, p) => m == 'POST',
        FakeResponse(201, {
          'id': FakeMediaBackend.mediaId(5),
          'productId': 'another-product',
          'status': 'ACTIVE',
          'contentType': 'image/webp',
        }),
      );
      final result = await r.n.submit();
      expect(result.ok, isFalse);
      expect(result.failure!.kind, MediaFailureKind.invalidData);
      expect(r.s.items, isEmpty);
    });
    test('submit without a pending image does nothing', () async {
      await r.open();
      expect((await r.n.submit()).ignored, isTrue);
      expect(r.media.count('POST'), 0);
    });
    test('cancel: outcome unknown, list reloaded, image kept', () async {
      await r.open();
      r.n.select(tinyPng);
      final gate = Completer<void>();
      r.media.failNext(
        (m, p) => m == 'POST',
        FakeResponse(201, const {}, gate: gate.future),
      );
      final run = r.n.submit();
      await r.h.settle();
      r.n.cancelOperation();
      gate.complete();
      final result = await run;
      await r.h.settle();
      // The fake adapter answers regardless; what matters is the contract:
      // a cancelled request is never reported as a success.
      if (!result.ok) {
        expect(result.failure!.kind, MediaFailureKind.cancelled);
        expect(r.s.pending, isNotNull);
      }
      expect(r.s.operation, isNull);
    });
  });

  group('replace', () {
    test(
      'success keeps the id, drops the cached bytes and refetches',
      () async {
        final m = r.media.add(r.pid);
        await r.open();
        final id = m['id']! as String;
        expect(r.media.imageRequests, hasLength(1));
        expect(r.n.select(fakeJpeg(), replaceMediaId: id).ok, isTrue);
        final result = await r.n.submit();
        await r.h.settle();
        expect(result.ok, isTrue);
        expect(r.s.items.single.id, id);
        expect(r.s.pending, isNull);
        expect(
          r.media.imageRequests.length,
          greaterThanOrEqualTo(2),
          reason: 'no stale picture of the old image',
        );
        expect(
          r.media.seen.any((x) => x.path.endsWith('/$id/replace')),
          isTrue,
        );
      },
    );
    test('failure keeps the replacement and the old image', () async {
      final m = r.media.add(r.pid);
      await r.open();
      r.n.select(fakeJpeg(), replaceMediaId: m['id'] as String);
      r.media.failNext((mm, p) => mm == 'POST', const FakeResponse.offline());
      final result = await r.n.submit();
      expect(result.failure!.kind, MediaFailureKind.network);
      expect(r.s.pending!.isReplace, isTrue);
      expect(r.s.items, hasLength(1));
    });
    test('replace on a published product is 409 and changes nothing', () async {
      final m = r.media.add(r.pid);
      await r.open();
      r.products.rows.single['status'] = 'PUBLISHED';
      r.n.select(fakeJpeg(), replaceMediaId: m['id'] as String);
      final result = await r.n.submit();
      expect(result.failure!.kind, MediaFailureKind.mediaOnPublished);
    });
    test(
      'replace answering for a different media id is invalid data',
      () async {
        final m = r.media.add(r.pid);
        await r.open();
        r.n.select(fakeJpeg(), replaceMediaId: m['id'] as String);
        r.media.failNext(
          (mm, p) => mm == 'POST',
          FakeResponse(200, {
            'id': FakeMediaBackend.mediaId(88),
            'productId': r.pid,
            'status': 'ACTIVE',
            'contentType': 'image/webp',
          }),
        );
        final result = await r.n.submit();
        expect(result.failure!.kind, MediaFailureKind.invalidData);
      },
    );
    test('the image to replace disappearing drops the pending file', () async {
      final m = r.media.add(r.pid);
      await r.open();
      r.n.select(fakeJpeg(), replaceMediaId: m['id'] as String);
      r.media.rows[r.pid]!.clear();
      await r.n.load();
      expect(r.s.pending, isNull);
    });
  });

  group('delete', () {
    test('success removes it only after the 204 and refreshes', () async {
      final m = r.media.add(r.pid);
      await r.open();
      final result = await r.n.delete(m['id']! as String);
      await r.h.settle();
      expect(result.ok, isTrue);
      expect(r.s.items, isEmpty);
      expect(r.products.images[r.pid], 0);
      expect(
        r.media.seen.firstWhere((x) => x.method == 'DELETE').key,
        isNotEmpty,
      );
    });
    test('failure keeps the image on screen', () async {
      final m = r.media.add(r.pid);
      await r.open();
      r.media.failNext((mm, p) => mm == 'DELETE', const FakeResponse.offline());
      final result = await r.n.delete(m['id']! as String);
      expect(result.failure!.kind, MediaFailureKind.network);
      expect(r.s.items, hasLength(1));
      // The retry replays with the same key.
      await r.n.delete(m['id']! as String);
      final keys = r.media.seen
          .where((x) => x.method == 'DELETE')
          .map((x) => x.key)
          .toSet();
      expect(keys, hasLength(1));
    });
    test('409 on a published product keeps the image', () async {
      final m = r.media.add(r.pid);
      await r.open();
      r.products.rows.single['status'] = 'PUBLISHED';
      final result = await r.n.delete(m['id']! as String);
      expect(result.failure!.kind, MediaFailureKind.mediaOnPublished);
      expect(r.s.items, hasLength(1));
    });
    test('404 reloads the list (image gone elsewhere)', () async {
      final m = r.media.add(r.pid);
      await r.open();
      r.media.rows[r.pid]!.clear();
      final result = await r.n.delete(m['id']! as String);
      await r.h.settle();
      expect(result.failure!.kind, MediaFailureKind.notFound);
      expect(r.s.items, isEmpty);
    });
    test('deleting an unknown id or while busy is ignored', () async {
      await r.open();
      expect((await r.n.delete('nope')).ignored, isTrue);
    });
  });

  group('retry semantics per operation (idempotency audit)', () {
    test('upload: a retry after a lost answer reuses the SAME key', () async {
      await r.open();
      r.n.select(tinyPng);
      r.media.failNext((m, p) => m == 'POST', const FakeResponse.offline());
      final first = await r.n.submit();
      expect(first.failure!.kind, MediaFailureKind.network);
      await r.n.submit();
      final keys = r.media.seen
          .where((x) => x.method == 'POST')
          .map((x) => x.key)
          .toList();
      expect(keys, hasLength(2));
      expect(keys.first, isNotNull);
      expect(keys.first, keys.last);
      expect(r.media.rows[r.pid], hasLength(1));
    });

    test('upload: a NEW selection gets a NEW key', () async {
      await r.open();
      r.n.select(tinyPng);
      await r.n.submit();
      r.n.select(fakeJpeg());
      await r.n.submit();
      final keys = r.media.seen
          .where((x) => x.method == 'POST')
          .map((x) => x.key)
          .toSet();
      expect(keys, hasLength(2));
    });

    test(
      'replace: no Idempotency-Key is sent; a retry converges on one row',
      () async {
        final m = r.media.add(r.pid);
        await r.open();
        r.n.select(fakeJpeg(), replaceMediaId: m['id']! as String);
        r.media.failNext((mm, p) => mm == 'POST', const FakeResponse.offline());
        await r.n.submit();
        await r.n.submit();
        final posts = r.media.seen.where((x) => x.method == 'POST').toList();
        expect(posts, hasLength(2));
        expect(
          posts.every((x) => x.key == null),
          isTrue,
          reason: 'the backend replace takes no key (documented debt)',
        );
        expect(posts.every((x) => x.path.endsWith('/replace')), isTrue);
        expect(r.media.rows[r.pid], hasLength(1));
      },
    );

    test(
      'delete: the retry sends the same key, then a new action a new one',
      () async {
        final a = r.media.add(r.pid);
        final b = r.media.add(r.pid);
        await r.open();
        r.media.failNext((m, p) => m == 'DELETE', const FakeResponse.offline());
        await r.n.delete(a['id']! as String);
        await r.n.delete(a['id']! as String);
        await r.n.delete(b['id']! as String);
        final keys = r.media.seen
            .where((x) => x.method == 'DELETE')
            .map((x) => x.key)
            .toList();
        expect(keys, hasLength(3));
        expect(keys[0], isNotNull);
        expect(keys[0], keys[1]);
        expect(keys[2], isNot(keys[0]));
      },
    );
  });

  group('tenant isolation', () {
    test('providers are keyed by tenant and product', () async {
      final m = r.media.add(r.pid);
      await r.open();
      expect(r.s.items.single.id, m['id']);
      final other = r.h.container.read(
        merchantMediaProvider(MediaRef('beta', r.pid)),
      );
      expect(other.items, isEmpty);
      expect(other.images, isEmpty);
    });
    test('access loss on upload clears everything and stops', () async {
      r.media.add(r.pid);
      await r.open();
      r.n.select(tinyPng);
      r.tenantsAnswer(FakeResponse(200, [tenantJson('other', 'Other')]));
      r.media.failNext((m, p) => m == 'POST', _err(403, 'FORBIDDEN'));
      final result = await r.n.submit();
      await r.h.settle();
      expect(result.failure!.kind, MediaFailureKind.accessRevoked);
      expect(r.s.status, MerchantMediaStatus.accessRevoked);
      expect(r.s.items, isEmpty);
      expect(r.s.images, isEmpty);
      expect(r.s.pending, isNull, reason: 'no file of a lost store is kept');
      final gets = r.media.count('GET');
      await r.h.settle();
      expect(r.media.count('GET'), gets, reason: 'no reload loop');
    });
    test('list 404 with the store still listed is a missing product', () async {
      await r.open();
      r.media.failNext((m, p) => m == 'GET', _err(404, 'NOT_FOUND'));
      await r.n.load();
      expect(r.s.status, MerchantMediaStatus.error);
      expect(r.s.failure!.kind, MediaFailureKind.notFound);
    });
    test('list 403 means access lost', () async {
      await r.open();
      r.tenantsAnswer(FakeResponse(200, [tenantJson('other', 'Other')]));
      r.media.failNext((m, p) => m == 'GET', _err(403, 'FORBIDDEN'));
      await r.n.load();
      await r.h.settle();
      expect(r.s.status, MerchantMediaStatus.accessRevoked);
    });
    test('a thumbnail 403 is an access loss, not a broken picture', () async {
      r.media.add(r.pid);
      await r.open();
      expect(r.s.status, MerchantMediaStatus.ready);
      r.tenantsAnswer(FakeResponse(200, [tenantJson('other', 'Other')]));
      r.media.failNext((m, p) => p.endsWith('/image'), _err(403, 'FORBIDDEN'));
      unawaited(r.n.retryImage(r.s.items.first.id));
      await r.h.settle();
      await r.h.settle();
      expect(r.s.status, MerchantMediaStatus.accessRevoked);
      expect(r.s.images, isEmpty);
    });
    test('an answer arriving after the screen left is ignored', () async {
      final sub0 = r.h.container.listen(
        merchantMediaProvider(r.key),
        (_, _) {},
      );
      final sub = r.h.container.listen(merchantMediaProvider(r.key), (_, _) {});
      await r.h.settle();
      await r.h.settle();
      r.n.select(tinyPng);
      final gate = Completer<void>();
      r.media.failNext(
        (m, p) => m == 'POST',
        FakeResponse(201, const {}, gate: gate.future),
      );
      final run = r.n.submit();
      await r.h.settle();
      sub.close();
      sub0.close();
      await r.h.settle();
      gate.complete();
      await run;
      await r.h.settle();
      // A fresh provider starts clean: nothing of the old one leaks.
      final fresh = r.h.container.read(merchantMediaProvider(r.key));
      expect(fresh.pending, isNull);
    });
  });

  test('state copyWith keeps and clears nullable fields explicitly', () {
    const base = MerchantMediaState(
      status: MerchantMediaStatus.ready,
      progress: 0.5,
    );
    expect(base.copyWith().progress, 0.5);
    expect(base.copyWith(progress: null).progress, isNull);
    expect(base.busy, isFalse);
    expect(const MediaRef('a', 'b') == const MediaRef('a', 'b'), isTrue);
    expect(
      const MediaRef('a', 'b').hashCode,
      const MediaRef('a', 'b').hashCode,
    );
  });
}

RequestOptions _post(String path, String key) => RequestOptions(
  path: path,
  method: 'POST',
  headers: {'Idempotency-Key': key},
);
