import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:multistore_app/core/network/providers.dart';
import 'package:multistore_app/features/auth/auth.dart';
import 'package:multistore_app/features/merchant_access/merchant_access.dart';
import 'package:multistore_app/features/merchant_media/merchant_media.dart';

import '../../../helpers/fake_http_adapter.dart';
import '../../../helpers/fake_media_backend.dart';
import '../../../helpers/fake_product_backend.dart';
import '../../../helpers/merchant_harness.dart';

const _tenants = '/me/merchant/tenants';
final _t0 = DateTime.utc(2026, 12, 2, 12);

/// One "process": a container over fakes. Two rigs sharing one
/// [FakeRecordStorage] simulate an Android restart.
class _Proc {
  _Proc({
    FakeRecordStorage? storage,
    bool android = true,
    String? role = 'MERCHANT',
    bool seed = true,
  }) {
    this.storage = storage ?? FakeRecordStorage();
    source.supportsRecovery = android;
    h = MerchantHarness(
      role: role,
      seed: seed,
      overrides: [
        productImageSourceProvider.overrideWithValue(source),
        recordStorageProvider.overrideWithValue(this.storage),
        mediaClockProvider.overrideWithValue(() => now),
      ],
    );
    products = FakeProductBackend();
    media = FakeMediaBackend(products);
    h.adapter.handler = (o, b) => media.handle(o, b) ?? products.handle(o, b);
    h.adapter.onGet(_tenants, FakeResponse(200, [tenantJson('acme', 'Acme')]));
    pid = products.add('Shoe')['id']! as String;
  }

  final source = FakeImageSource();
  late final FakeRecordStorage storage;
  late final MerchantHarness h;
  late final FakeProductBackend products;
  late final FakeMediaBackend media;
  late final String pid;
  DateTime now = _t0;

  LostPickState get recovery => h.container.read(lostPickRecoveryProvider);
  LostPickRecovery get recoveryN =>
      h.container.read(lostPickRecoveryProvider.notifier);

  void saveContext({String? replace, DateTime? at, String? tenant}) {
    storage.values[pickContextKey] = PickContext(
      tenantCode: tenant ?? 'acme',
      productId: pid,
      replaceMediaId: replace,
      startedAt: at ?? _t0,
    ).encode();
  }

  MediaRef get key => MediaRef('acme', pid);
  MerchantMediaState get media$ => h.container.read(merchantMediaProvider(key));

  /// Holds startup session restoration until [releaseRestore] runs.
  final Completer<void> _gate = Completer<void>();
  void holdRestore() => h.storage.readGate = _gate.future;
  Future<void> releaseRestore() async {
    _gate.complete();
    await h.settle();
  }

  Future<void> openMedia() async {
    h.container.listen(merchantMediaProvider(key), (_, _) {});
    for (var i = 0; i < 3; i++) {
      await h.settle();
    }
  }

  void dispose() => h.dispose();
}

void main() {
  late _Proc p;
  tearDown(() => p.dispose());

  group('startup recovery', () {
    test('where the platform cannot lose a pick nothing is called', () async {
      p = _Proc(android: false);
      p.saveContext();
      await p.recoveryN.recoverOnce();
      expect(p.source.recoveryCalls, 0);
      expect(p.storage.values, isNotEmpty, reason: 'record untouched');
      expect(p.recovery.pick, isNull);
    });

    test('nothing was lost: no state, one call, record removed', () async {
      p = _Proc();
      p.saveContext();
      await p.recoveryN.recoverOnce();
      expect(p.source.recoveryCalls, 1);
      expect(p.recovery.pick, isNull);
      expect(p.recovery.problem, isNull);
      expect(p.recovery.noticePending, isFalse);
      expect(p.storage.values, isEmpty);
    });

    test(
      'a recovered image keeps its store, product and replace target',
      () async {
        p = _Proc();
        p.saveContext(replace: FakeMediaBackend.mediaId(1));
        p.source.recoveryQueue.add(PickOutcome.picked(tinyPng));
        await p.recoveryN.recoverOnce();
        final pick = p.recovery.pick!;
        expect(pick.bytes, tinyPng);
        expect(pick.context.tenantCode, 'acme');
        expect(pick.context.productId, p.pid);
        expect(pick.context.replaceMediaId, FakeMediaBackend.mediaId(1));
        expect(p.recovery.noticePending, isTrue);
        expect(p.storage.values, isEmpty, reason: 'one time: record spent');
      },
    );

    test('it runs once per process', () async {
      p = _Proc();
      p.saveContext();
      p.source.recoveryQueue
        ..add(PickOutcome.picked(tinyPng))
        ..add(PickOutcome.picked(fakeJpeg()));
      await p.recoveryN.recoverOnce();
      await p.recoveryN.recoverOnce();
      expect(p.source.recoveryCalls, 1);
      expect(p.recovery.pick!.bytes, tinyPng);
    });

    test(
      'an image with no saved context is not guessed onto a product',
      () async {
        p = _Proc();
        p.source.recoveryQueue.add(PickOutcome.picked(tinyPng));
        await p.recoveryN.recoverOnce();
        expect(p.recovery.pick, isNull);
        expect(p.recovery.problem, LostPickProblem.noContext);
      },
    );

    test('an expired context is refused', () async {
      p = _Proc();
      p.saveContext(at: _t0.subtract(const Duration(minutes: 31)));
      p.source.recoveryQueue.add(PickOutcome.picked(tinyPng));
      await p.recoveryN.recoverOnce();
      expect(p.recovery.pick, isNull);
      expect(p.recovery.problem, LostPickProblem.noContext);
    });

    test('a corrupt or unreadable context is treated as missing', () async {
      p = _Proc();
      p.storage.values[pickContextKey] = '{not json';
      p.source.recoveryQueue.add(PickOutcome.picked(tinyPng));
      await p.recoveryN.recoverOnce();
      expect(p.recovery.problem, LostPickProblem.noContext);

      final q = _Proc();
      addTearDown(q.dispose);
      q.storage.failReads = true;
      q.source.recoveryQueue.add(PickOutcome.picked(tinyPng));
      await q.recoveryN.recoverOnce();
      expect(q.recovery.problem, LostPickProblem.noContext);
    });

    test(
      'invalid, oversized or unreadable recovered files are refused',
      () async {
        for (final outcome in <PickOutcome>[
          PickOutcome.picked(Uint8List.fromList([1, 2, 3, 4, 5, 6, 7, 8])),
          PickOutcome.picked(Uint8List(0)),
          const PickOutcome.tooLarge(),
          const PickOutcome.unavailable(),
        ]) {
          final q = _Proc();
          addTearDown(q.dispose);
          q.saveContext();
          q.source.recoveryQueue.add(outcome);
          await q.recoveryN.recoverOnce();
          expect(q.recovery.pick, isNull, reason: '${outcome.status}');
          expect(q.recovery.problem, LostPickProblem.unusableFile);
          expect(q.storage.values, isEmpty);
        }
        p = _Proc();
      },
    );

    test('an exception during recovery does not stop startup', () async {
      p = _Proc();
      p.saveContext();
      p.source.recoveryThrows = StateError('plugin');
      await p.recoveryN.recoverOnce();
      expect(p.recovery.pick, isNull);
      expect(p.recovery.problem, LostPickProblem.unusableFile);
    });

    test('a failing delete of the record does not lose the image', () async {
      p = _Proc();
      p.saveContext();
      p.storage.failDeletes = true;
      p.source.recoveryQueue.add(PickOutcome.picked(tinyPng));
      await p.recoveryN.recoverOnce();
      expect(p.recovery.pick, isNotNull);
    });
  });

  group('context is kept only while the gallery is open', () {
    test('saved before the gallery opens, removed when it answers', () async {
      p = _Proc();
      await p.openMedia();
      String? during;
      p.source.onPick = () async => during = p.storage.values[pickContextKey];
      p.source.queue.add(PickOutcome.picked(tinyPng));
      await p.h.container.read(merchantMediaProvider(p.key).notifier).pick();
      final saved = PickContext.decode(during)!;
      expect(saved.tenantCode, 'acme');
      expect(saved.productId, p.pid);
      expect(saved.replaceMediaId, isNull);
      expect(saved.startedAt, _t0);
      expect(during, isNot(contains('/')), reason: 'no path');
      expect(p.storage.values, isEmpty);
      expect(p.media$.pending, isNotNull);
    });

    test('a replace records its target', () async {
      p = _Proc();
      final row = p.media.add(p.pid);
      await p.openMedia();
      String? during;
      p.source.onPick = () async => during = p.storage.values[pickContextKey];
      p.source.queue.add(const PickOutcome.cancelled());
      await p.h.container
          .read(merchantMediaProvider(p.key).notifier)
          .pick(replaceMediaId: row['id']! as String);
      expect(PickContext.decode(during)!.replaceMediaId, row['id']);
      expect(p.storage.values, isEmpty);
    });

    test('nothing is written where recovery is unsupported', () async {
      p = _Proc(android: false);
      await p.openMedia();
      var wrote = false;
      p.source.onPick = () async => wrote = p.storage.values.isNotEmpty;
      p.source.queue.add(PickOutcome.picked(tinyPng));
      await p.h.container.read(merchantMediaProvider(p.key).notifier).pick();
      expect(wrote, isFalse);
    });

    test('a failing store never blocks the pick', () async {
      p = _Proc();
      p.storage
        ..failWrites = true
        ..failDeletes = true;
      await p.openMedia();
      p.source.queue.add(PickOutcome.picked(tinyPng));
      await p.h.container.read(merchantMediaProvider(p.key).notifier).pick();
      expect(p.media$.pending, isNotNull);
    });
  });

  group('after an Android restart', () {
    test('the image reappears as the pending image of ITS product; nothing is uploaded', () async {
      // Process 1: the gallery opened, the context was saved, the process died.
      final first = _Proc();
      String? saved;
      first.source.onPick = () async =>
          saved = first.storage.values[pickContextKey];
      await first.openMedia();
      first.source.queue.add(PickOutcome.picked(tinyPng));
      await first.h.container
          .read(merchantMediaProvider(first.key).notifier)
          .pick();
      first.dispose();
      expect(saved, isNotNull);

      // Process 2: same record on disk, the plugin kept the file.
      final storage = FakeRecordStorage()..values[pickContextKey] = saved!;
      p = _Proc(storage: storage);
      p.source.recoveryQueue.add(PickOutcome.picked(tinyPng));
      await p.recoveryN.recoverOnce();
      await p.openMedia();
      expect(p.media$.status, MerchantMediaStatus.ready);
      expect(p.media$.pending!.bytes, tinyPng);
      expect(p.media$.pending!.isReplace, isFalse);
      expect(p.recovery.pick, isNull, reason: 'taken over once');
      expect(p.media.count('POST'), 0, reason: 'the user still presses Upload');
      final result = await p.h.container
          .read(merchantMediaProvider(p.key).notifier)
          .submit();
      expect(result.ok, isTrue);
      expect(p.media.count('POST'), 1);
    });

    test('a recovered replace goes back to the same image', () async {
      p = _Proc();
      final row = p.media.add(p.pid);
      p.saveContext(replace: row['id']! as String);
      p.source.recoveryQueue.add(PickOutcome.picked(fakeJpeg()));
      await p.recoveryN.recoverOnce();
      await p.openMedia();
      expect(p.media$.pending!.replaceMediaId, row['id']);
    });

    test(
      'the image to replace is gone: the file is dropped with a notice',
      () async {
        p = _Proc();
        p.saveContext(replace: FakeMediaBackend.mediaId(9));
        p.source.recoveryQueue.add(PickOutcome.picked(tinyPng));
        await p.recoveryN.recoverOnce();
        await p.openMedia();
        expect(p.media$.pending, isNull);
        expect(p.recovery.pick, isNull);
        expect(p.recovery.problem, LostPickProblem.contextInvalid);
      },
    );

    test('another product never receives it', () async {
      p = _Proc();
      p.saveContext();
      p.source.recoveryQueue.add(PickOutcome.picked(tinyPng));
      await p.recoveryN.recoverOnce();
      final other = p.products.add('Boot')['id']! as String;
      final otherKey = MediaRef('acme', other);
      p.h.container.listen(merchantMediaProvider(otherKey), (_, _) {});
      for (var i = 0; i < 3; i++) {
        await p.h.settle();
      }
      expect(
        p.h.container.read(merchantMediaProvider(otherKey)).pending,
        isNull,
      );
      expect(p.recovery.pick, isNotNull, reason: 'still waiting for its own');
    });

    test('an image that expired while waiting is dropped', () async {
      p = _Proc();
      p.saveContext();
      p.source.recoveryQueue.add(PickOutcome.picked(tinyPng));
      await p.recoveryN.recoverOnce();
      p.now = _t0.add(const Duration(minutes: 40));
      await p.openMedia();
      expect(p.media$.pending, isNull);
      expect(p.recovery.problem, LostPickProblem.noContext);
    });

    test(
      'the store is no longer valid for this user: nothing is shown',
      () async {
        p = _Proc();
        p.saveContext();
        p.source.recoveryQueue.add(PickOutcome.picked(tinyPng));
        await p.recoveryN.recoverOnce();
        p.h.container.listen(merchantTenantsProvider, (_, _) {});
        p.h.adapter.routes.remove(_tenants);
        p.h.adapter.onGet(
          _tenants,
          FakeResponse(200, [tenantJson('other', 'Other')]),
        );
        await p.h.container.read(merchantTenantsProvider.notifier).refresh();
        for (var i = 0; i < 3; i++) {
          await p.h.settle();
        }
        expect(p.recovery.pick, isNull);
        expect(p.recovery.problem, LostPickProblem.contextInvalid);
        await p.openMedia();
        expect(p.media$.pending, isNull);
      },
    );

    test('signing out drops the recovered image', () async {
      p = _Proc();
      p.saveContext();
      p.source.recoveryQueue.add(PickOutcome.picked(tinyPng));
      await p.recoveryN.recoverOnce();
      expect(p.recovery.pick, isNotNull);
      await p.h.container.read(sessionControllerProvider.notifier).signOut();
      await p.h.settle();
      expect(p.recovery.pick, isNull);
    });

    test('notice bookkeeping: shown once, consume clears', () async {
      p = _Proc();
      p.saveContext();
      p.source.recoveryQueue.add(PickOutcome.picked(tinyPng));
      await p.recoveryN.recoverOnce();
      p.recoveryN.noticeShown();
      expect(p.recovery.noticePending, isFalse);
      expect(p.recovery.pick, isNotNull);
      p.recoveryN.noticeShown();
      p.recoveryN.discard();
      expect(p.recovery.pick, isNull);
    });
  });

  group('session state at the moment recovery finishes', () {
    Future<void> recoverWith(_Proc q) async {
      q.saveContext();
      q.source.recoveryQueue.add(PickOutcome.picked(tinyPng));
      await q.recoveryN.recoverOnce();
    }

    void expectNothingHeld(_Proc q) {
      expect(q.recovery.pick, isNull);
      expect(q.recovery.problem, isNull);
      expect(q.recovery.noticePending, isFalse);
    }

    test(
      'recovery finishing after restoration already resolved to Guest',
      () async {
        p = _Proc(seed: false);
        p.h.start();
        await p.h.settle();
        expect(p.h.session.status, SessionStatus.guest);
        await recoverWith(p);
        expectNothingHeld(p);
        expect(p.storage.values, isEmpty, reason: 'still one time');
      },
    );

    test('Guest also drops a failure notice', () async {
      p = _Proc(seed: false);
      p.h.start();
      await p.h.settle();
      p.saveContext();
      p.source.recoveryQueue.add(const PickOutcome.tooLarge());
      await p.recoveryN.recoverOnce();
      expectNothingHeld(p);
    });

    test('recovery finishing while restoring, then Guest: dropped', () async {
      p = _Proc(seed: false);
      p.holdRestore();
      p.h.start();
      await p.h.settle();
      expect(p.h.session.status, SessionStatus.restoring);
      await recoverWith(p);
      expect(p.recovery.pick, isNotNull, reason: 'a Merchant may still come');
      await p.releaseRestore();
      expect(p.h.session.status, SessionStatus.guest);
      expectNothingHeld(p);
    });

    test('recovery finishing while restoring, then Merchant: kept', () async {
      p = _Proc();
      p.holdRestore();
      p.h.start();
      await p.h.settle();
      expect(p.h.session.status, SessionStatus.restoring);
      await recoverWith(p);
      expect(p.recovery.pick, isNotNull);
      await p.releaseRestore();
      expect(p.h.session.isMerchant, isTrue);
      expect(p.recovery.pick, isNotNull);
      expect(p.recovery.pick!.context.tenantCode, 'acme');
      expect(p.recovery.noticePending, isTrue);
    });

    test('a Customer session never retains it', () async {
      p = _Proc(role: 'CUSTOMER');
      p.h.start();
      await p.h.settle();
      expect(p.h.session.isCustomer, isTrue);
      await recoverWith(p);
      expectNothingHeld(p);
    });

    test(
      'recovery finishing while restoring, then Customer: dropped',
      () async {
        p = _Proc(role: 'CUSTOMER');
        p.holdRestore();
        p.h.start();
        await p.h.settle();
        await recoverWith(p);
        expect(p.recovery.pick, isNotNull);
        await p.releaseRestore();
        expect(p.h.session.isCustomer, isTrue);
        expectNothingHeld(p);
      },
    );

    test(
      'a Merchant session already restored keeps a valid recovery',
      () async {
        p = _Proc();
        p.h.start();
        await p.h.settle();
        expect(p.h.session.isMerchant, isTrue);
        await recoverWith(p);
        expect(p.recovery.pick, isNotNull);
      },
    );

    test('no image bytes or paths reach persistent storage', () async {
      p = _Proc(seed: false);
      p.holdRestore();
      p.h.start();
      p.saveContext();
      p.source.recoveryQueue.add(PickOutcome.picked(tinyPng));
      await p.recoveryN.recoverOnce();
      expect(p.storage.values, isEmpty);
      await p.releaseRestore();
      expect(p.storage.values, isEmpty);
    });
  });

  group('PickContext', () {
    test('round trips and rejects malformed records', () {
      final c = PickContext(
        tenantCode: 'acme',
        productId: 'p1',
        replaceMediaId: 'm1',
        startedAt: _t0,
      );
      final back = PickContext.decode(c.encode())!;
      expect(back.tenantCode, 'acme');
      expect(back.replaceMediaId, 'm1');
      expect(back.startedAt, _t0);
      expect(c.isExpired(_t0.add(const Duration(minutes: 29))), isFalse);
      expect(c.isExpired(_t0.add(const Duration(minutes: 31))), isTrue);
      for (final bad in <String?>[
        null,
        '',
        '[]',
        '{}',
        '{"tenantCode":"","productId":"p","startedAt":"2026-12-02T12:00:00Z"}',
        '{"tenantCode":"a","productId":"","startedAt":"2026-12-02T12:00:00Z"}',
        '{"tenantCode":"a","productId":"p","startedAt":"nope"}',
        '{"tenantCode":"a","productId":"p","startedAt":5}',
        '{"tenantCode":"a","productId":"p","startedAt":"2026-12-02T12:00:00Z","replaceMediaId":""}',
        '{"tenantCode":"a","productId":"p","startedAt":"2026-12-02T12:00:00Z","replaceMediaId":3}',
      ]) {
        expect(PickContext.decode(bad), isNull, reason: '$bad');
      }
    });

    test('the record holds ids and a time only', () {
      final raw = PickContext(
        tenantCode: 'acme',
        productId: 'p1',
        startedAt: _t0,
      ).encode();
      expect(raw, isNot(contains('/')));
      expect(raw, isNot(contains('token')));
    });
  });
}
