import 'dart:async';
import 'dart:typed_data';

import 'package:dio/dio.dart' show CancelToken;
import 'package:flutter_test/flutter_test.dart';
import 'package:multistore_app/core/branding/branding_revision.dart';
import 'package:multistore_app/core/network/providers.dart';
import 'package:multistore_app/features/merchant_branding/merchant_branding.dart';
import 'package:multistore_app/features/merchant_logo/domain/merchant_logo_repository.dart';
import 'package:multistore_app/features/merchant_logo/merchant_logo.dart';
import 'package:multistore_app/features/merchant_media/merchant_media.dart';

import '../../../helpers/fake_branding_backend.dart';
import '../../../helpers/fake_http_adapter.dart';
import '../../../helpers/fake_logo_backend.dart';
import '../../../helpers/fake_media_backend.dart';
import '../../../helpers/merchant_harness.dart';

const _tenants = '/me/merchant/tenants';

/// Scripted repository behind test-controlled gates (M7 R-04). The fake
/// "transport" never applies the cancellation it is asked for, so the test
/// decides exactly when a response arrives: the lost-cancellation race in
/// which a 2xx lands after the provider was rebuilt or disposed.
class _GatedRepo implements MerchantLogoRepository {
  int uploadCalls = 0;
  int removeCalls = 0;
  int bytesCalls = 0;
  String? lastUploadKey;
  String? lastRemoveKey;
  OperationCancel? lastUploadCancel;
  OperationCancel? lastRemoveCancel;
  Completer<StoreLogo>? uploadGate;
  Completer<void>? removeGate;

  @override
  Future<StoreLogo> upload(
    String tenantCode, {
    required Uint8List bytes,
    required ImageKind kind,
    required String idempotencyKey,
    void Function(int sent, int total)? onProgress,
    OperationCancel? cancel,
  }) {
    uploadCalls++;
    lastUploadKey = idempotencyKey;
    lastUploadCancel = cancel;
    return uploadGate!.future;
  }

  @override
  Future<void> remove(
    String tenantCode, {
    required String idempotencyKey,
    OperationCancel? cancel,
  }) {
    removeCalls++;
    lastRemoveKey = idempotencyKey;
    lastRemoveCancel = cancel;
    return removeGate!.future;
  }

  @override
  Future<Uint8List> logoBytes(String tenantCode) async {
    bytesCalls++;
    return tinyPng;
  }
}

class _Rig {
  _Rig({
    String? role = 'MERCHANT',
    bool seed = true,
    MerchantLogoRepository? repo,
  }) {
    h = MerchantHarness(
      role: role,
      seed: seed,
      overrides: [
        productImageSourceProvider.overrideWithValue(source),
        if (repo != null)
          merchantLogoRepositoryProvider.overrideWithValue(repo),
      ],
    );
    branding = FakeBrandingBackend();
    logo = FakeLogoBackend(branding);
    h.adapter.handler = (o, b) => logo.handle(o, b) ?? branding.handle(o, b);
    h.adapter.onGet(_tenants, FakeResponse(200, [tenantJson('acme', 'Acme')]));
  }

  final source = FakeImageSource();
  late final MerchantHarness h;
  late final FakeBrandingBackend branding;
  late final FakeLogoBackend logo;

  MerchantLogoNotifier get n =>
      h.container.read(merchantLogoProvider('acme').notifier);
  MerchantLogoState get s => h.container.read(merchantLogoProvider('acme'));

  int get revision => h.container.read(brandingRevisionProvider('acme'));

  Future<void> open({String tenant = 'acme'}) async {
    h.container.listen(merchantLogoProvider(tenant), (_, _) {});
    await h.settle();
    await h.settle();
    await h.settle();
  }

  void withRecord({String? logoId}) => branding.setRecord(logo: logoId);

  void tenantsAnswer(FakeResponse res) {
    h.adapter.routes.remove(_tenants);
    h.adapter.onGet(_tenants, res);
  }

  void dispose() => h.dispose();
}

void main() {
  late _Rig r;
  setUp(() => r = _Rig());
  tearDown(() => r.dispose());

  group('load and display', () {
    test('no branding record: ready with no logo, no logo request', () async {
      await r.open();
      expect(r.s.status, MerchantLogoStatus.ready);
      expect(r.s.logoId, isNull);
      expect(r.logo.bytesRequests, isEmpty);
    });

    test('record without logo: ready with no logo, no bytes request', () async {
      r.withRecord();
      await r.open();
      expect(r.s.status, MerchantLogoStatus.ready);
      expect(r.s.logoId, isNull);
      expect(r.logo.bytesRequests, isEmpty);
    });

    test(
      'record with logo: bytes fetched through the public tenant path',
      () async {
        r.withRecord(logoId: FakeLogoBackend.logoId(9));
        await r.open();
        expect(r.s.status, MerchantLogoStatus.ready);
        expect(r.s.logoId, FakeLogoBackend.logoId(9));
        expect(r.s.logoBytes, isNotNull);
        expect(r.logo.bytesRequests.single, contains('/t/acme/branding/logo'));
        expect(r.logo.bytesRequests.single, contains('size=display'));
      },
    );

    test(
      'bytes 404 shows a failed logo with retry, not an access loss',
      () async {
        r.withRecord(logoId: FakeLogoBackend.logoId(9));
        r.logo.failNext(
          (m, p) => m == 'GET' && p.endsWith('/branding/logo'),
          FakeLogoBackend.error(404, 'NOT_FOUND'),
        );
        await r.open();
        expect(r.s.status, MerchantLogoStatus.ready);
        expect(r.s.logoFailed, isTrue);
        expect(r.s.logoBytes, isNull);
        await r.n.retryBytes();
        await r.h.settle();
        expect(r.s.logoFailed, isFalse);
        expect(r.s.logoBytes, isNotNull);
      },
    );

    test('no request before the store list confirms the store', () async {
      final gate = Completer<void>();
      r.h.adapter.routes.remove(_tenants);
      r.h.adapter.onGet(
        _tenants,
        FakeResponse(200, const [], gate: gate.future),
      );
      r.withRecord(logoId: FakeLogoBackend.logoId(9));
      await r.open();
      expect(r.s.status, MerchantLogoStatus.idle);
      expect(r.logo.bytesRequests, isEmpty);
      expect(r.logo.seen, isEmpty);
      gate.complete();
    });

    test('a guest session sends no logo request', () async {
      final guest = _Rig(role: null, seed: false);
      addTearDown(guest.dispose);
      await guest.open();
      expect(guest.s.status, MerchantLogoStatus.idle);
      expect(guest.logo.seen, isEmpty);
      expect(guest.logo.bytesRequests, isEmpty);
    });

    test('403 on the bytes fetch is an access loss', () async {
      r.withRecord(logoId: FakeLogoBackend.logoId(9));
      // The initial list still names acme; the re-check after the 403 does
      // not (queued behind it), so the access loss is confirmed.
      r.h.adapter.onGet(
        _tenants,
        FakeResponse(200, [tenantJson('other', 'Other')]),
      );
      r.logo.failNext(
        (m, p) => m == 'GET' && p.endsWith('/branding/logo'),
        FakeLogoBackend.error(403, 'FORBIDDEN'),
      );
      await r.open();
      await r.h.settle();
      expect(r.s.status, MerchantLogoStatus.accessRevoked);
    });
  });

  group('pick and local validation', () {
    setUp(() => r.withRecord());

    test('a valid pick becomes the pending image; nothing is sent', () async {
      await r.open();
      r.source.queue.add(PickOutcome.picked(tinyPng));
      final result = await r.n.pick();
      expect(result.ok, isTrue);
      expect(r.s.pending, isNotNull);
      expect(r.logo.seen, isEmpty);
    });

    test('an unsupported type is refused locally; no request', () async {
      await r.open();
      final result = r.n.select(Uint8List.fromList([1, 2, 3, 4]));
      expect(result.issue, ImageIssue.unsupportedType);
      expect(r.s.pending, isNull);
      expect(r.logo.seen, isEmpty);
    });

    test('an oversized file is refused locally; no request', () async {
      await r.open();
      final big = Uint8List(maxImageBytes + 1);
      big[0] = 0xFF;
      big[1] = 0xD8;
      big[2] = 0xFF;
      final result = r.n.select(big);
      expect(result.issue, ImageIssue.tooLarge);
      expect(r.s.pending, isNull);
      expect(r.logo.seen, isEmpty);
    });

    test('picker unavailable is reported; picker cancel is ignored', () async {
      await r.open();
      r.source.queue.add(const PickOutcome.unavailable());
      final unavailable = await r.n.pick();
      expect(unavailable.pickerUnavailable, isTrue);
      r.source.queue.add(const PickOutcome.cancelled());
      final cancelled = await r.n.pick();
      expect(cancelled.ignored, isTrue);
    });

    test(
      'pick without a branding record is ignored (BRANDING_REQUIRED gate)',
      () async {
        final bare = _Rig();
        addTearDown(bare.dispose);
        await bare.open(); // no record
        bare.source.queue.add(PickOutcome.picked(tinyPng));
        final result = await bare.n.pick();
        expect(result.ignored, isTrue);
        expect(bare.logo.seen, isEmpty);
      },
    );
  });

  group('upload', () {
    setUp(() => r.withRecord());

    Future<void> selectTiny() async {
      await r.open();
      r.source.queue.add(PickOutcome.picked(tinyPng));
      await r.n.pick();
    }

    test('success: 201 confirms, logo shown from its GET, branding and '
        'public revision refreshed', () async {
      await selectTiny();
      final before = r.revision;
      final result = await r.n.submit();
      await r.h.settle();
      await r.h.settle();
      expect(result.ok, isTrue);
      expect(r.s.pending, isNull);
      expect(r.s.operation, isNull);
      expect(r.s.logoId, FakeLogoBackend.logoId(1));
      expect(r.s.logoBytes, isNotNull);
      // The branding record was reloaded and carries the new logoMediaId.
      expect(
        r.h.container
            .read(merchantBrandingProvider('acme'))
            .branding
            ?.logoMediaId,
        FakeLogoBackend.logoId(1),
      );
      // The public store view refetches THIS store (M5 mechanism only).
      expect(r.revision, before + 1);
      expect(r.logo.count('POST'), 1);
    });

    test(
      'no success before the 201: state shows the operation in flight',
      () async {
        await selectTiny();
        final gate = Completer<void>();
        r.logo.failNext(
          (m, p) => m == 'POST',
          FakeResponse(201, {
            'id': FakeLogoBackend.logoId(1),
            'kind': 'STORE_LOGO',
            'status': 'ACTIVE',
            'contentType': 'image/webp',
            'byteSize': 1,
            'widthPx': 1,
            'heightPx': 1,
            'createdAt': '2026-12-04T18:30:00.000Z',
            'logoUrl': '/t/acme/branding/logo',
          }, gate: gate.future),
        );
        final future = r.n.submit();
        await r.h.settle();
        expect(r.s.operation, LogoOperation.upload);
        expect(r.s.logoId, isNull); // nothing claimed yet
        gate.complete();
        final result = await future;
        expect(result.ok, isTrue);
      },
    );

    test(
      'a second submit or pick while busy is ignored (no duplicate op)',
      () async {
        await selectTiny();
        final gate = Completer<void>();
        r.logo.failNext(
          (m, p) => m == 'POST',
          FakeResponse(201, const <String, Object?>{}, gate: gate.future),
        );
        final first = r.n.submit();
        await r.h.settle();
        final second = await r.n.submit();
        expect(second.ignored, isTrue);
        r.source.queue.add(PickOutcome.picked(tinyPng));
        final pickWhileBusy = await r.n.pick();
        expect(pickWhileBusy.ignored, isTrue);
        expect(r.logo.count('POST'), 1);
        gate.complete();
        await first;
      },
    );

    test(
      'a storage failure keeps the pending image; the retry succeeds',
      () async {
        await selectTiny();
        r.logo.failNext(
          (m, p) => m == 'POST',
          FakeLogoBackend.error(500, 'STORAGE_FAILURE'),
        );
        final failed = await r.n.submit();
        expect(failed.failure?.kind, MediaFailureKind.storageFailure);
        expect(r.s.pending, isNotNull);
        expect(r.s.actionFailure?.kind, MediaFailureKind.storageFailure);
        final retried = await r.n.submit();
        await r.h.settle();
        await r.h.settle();
        expect(retried.ok, isTrue);
        expect(r.s.logoId, FakeLogoBackend.logoId(1));
      },
    );

    test('a retry after a lost answer reuses the SAME idempotency key, and '
        'the replay returns the first result (one logo row)', () async {
      await selectTiny();
      r.logo.failNext((m, p) => m == 'POST', const FakeResponse.offline());
      final first = await r.n.submit();
      expect(first.failure?.kind, MediaFailureKind.network);
      expect(first.failure?.outcomeUnknown, isTrue);
      await r.n.submit();
      await r.h.settle();
      await r.h.settle();
      final keys = r.logo.seen
          .where((x) => x.method == 'POST')
          .map((x) => x.key)
          .toList();
      expect(keys, hasLength(2));
      expect(keys.first, isNotNull);
      expect(keys.first, keys.last);
      expect(r.logo.logoMediaId, FakeLogoBackend.logoId(1));
    });

    test('a NEW selection gets a NEW idempotency key', () async {
      await selectTiny();
      await r.n.submit();
      r.source.queue.add(PickOutcome.picked(fakeJpeg()));
      await r.n.pick();
      await r.n.submit();
      final keys = r.logo.seen
          .where((x) => x.method == 'POST')
          .map((x) => x.key)
          .toSet();
      expect(keys, hasLength(2));
    });

    test(
      'a refused file (415) is dropped: sending it again cannot work',
      () async {
        await selectTiny();
        r.logo.failNext(
          (m, p) => m == 'POST',
          FakeLogoBackend.error(415, 'UNSUPPORTED_MEDIA_TYPE'),
        );
        final failed = await r.n.submit();
        expect(failed.failure?.kind, MediaFailureKind.unsupportedType);
        expect(failed.failure?.fileRefused, isTrue);
        expect(r.s.pending, isNull);
      },
    );

    test('BRANDING_REQUIRED maps to its own failure', () async {
      final bare = _Rig();
      addTearDown(bare.dispose);
      await bare.open();
      // Force pending without a record (pick is gated, select is not).
      final selected = bare.n.select(tinyPng);
      expect(selected.ok, isTrue);
      final result = await bare.n.submit();
      expect(result.failure?.kind, MediaFailureKind.brandingRequired);
      // Definitive: the key is not reused.
      expect(result.failure?.definitive, isTrue);
    });

    test('a failed replacement keeps the CURRENT logo', () async {
      final withLogo = _Rig();
      addTearDown(withLogo.dispose);
      withLogo.withRecord(logoId: FakeLogoBackend.logoId(9));
      await withLogo.open();
      expect(withLogo.s.logoBytes, isNotNull);
      withLogo.source.queue.add(PickOutcome.picked(tinyPng));
      await withLogo.n.pick();
      final before = withLogo.revision;
      withLogo.logo.failNext(
        (m, p) => m == 'POST',
        FakeLogoBackend.error(500, 'STORAGE_FAILURE'),
      );
      final failed = await withLogo.n.submit();
      expect(failed.ok, isFalse);
      expect(withLogo.s.logoId, FakeLogoBackend.logoId(9));
      expect(withLogo.s.logoBytes, isNotNull);
      expect(withLogo.s.pending, isNotNull); // retry without picking again
      expect(
        withLogo.revision,
        before,
        reason: 'a failed replace refreshes nothing',
      );
    });

    test(
      'a stale upload result after a session change changes nothing',
      () async {
        await selectTiny();
        final gate = Completer<void>();
        r.logo.failNext(
          (m, p) => m == 'POST',
          FakeResponse(201, {
            'id': FakeLogoBackend.logoId(1),
            'kind': 'STORE_LOGO',
            'status': 'ACTIVE',
            'contentType': 'image/webp',
            'byteSize': 1,
            'widthPx': 1,
            'heightPx': 1,
            'createdAt': '2026-12-04T18:30:00.000Z',
            'logoUrl': '/t/acme/branding/logo',
          }, gate: gate.future),
        );
        final future = r.n.submit();
        await r.h.settle();
        final before = r.revision;
        // The session ends while the upload is in flight: the rebuild bumps
        // the epoch, so the late 201 must apply nothing (no logo state, no
        // branding reload, no public revision bump).
        await r.h.container.read(sessionControllerProvider.notifier).signOut();
        await r.h.settle();
        gate.complete();
        final result = await future;
        await r.h.settle();
        await r.h.settle();
        // The rebuild on session change cancels the in-flight request itself
        // (M4 semantics); its answer can never be applied to the new state.
        expect(result.failure?.kind, MediaFailureKind.cancelled);
        expect(r.s.status, isNot(MerchantLogoStatus.ready));
        expect(r.s.logoId, isNull);
        expect(r.revision, before, reason: 'no refresh from a stale write');
      },
    );

    test(
      'tenant isolation: two stores have independent states and requests',
      () async {
        r.h.adapter.onGet(
          _tenants,
          FakeResponse(200, [
            tenantJson('acme', 'Acme'),
            tenantJson('beta', 'Beta'),
          ]),
          replace: true,
        );
        r.withRecord(logoId: FakeLogoBackend.logoId(9));
        await r.open();
        r.h.adapter.onGet(
          '/t/beta/merchant/branding',
          const FakeResponse(200, ''),
        );
        r.h.container.listen(merchantLogoProvider('beta'), (_, _) {});
        await r.h.settle();
        await r.h.settle();
        final acme = r.h.container.read(merchantLogoProvider('acme'));
        final beta = r.h.container.read(merchantLogoProvider('beta'));
        expect(acme.logoId, FakeLogoBackend.logoId(9));
        expect(beta.logoId, isNull); // the fake record is the acme store only
        expect(acme.logoBytes, isNotNull);
        expect(beta.logoBytes, isNull);
      },
    );
  });

  group('remove', () {
    test(
      'success: 204 clears the logo, refreshes branding and revision',
      () async {
        r.withRecord(logoId: FakeLogoBackend.logoId(9));
        await r.open();
        expect(r.s.logoId, isNotNull);
        final before = r.revision;
        final result = await r.n.remove();
        await r.h.settle();
        await r.h.settle();
        expect(result.ok, isTrue);
        expect(r.s.logoId, isNull);
        expect(r.s.logoBytes, isNull);
        expect(r.s.operation, isNull);
        expect(r.s.actionFailure, isNull);
        expect(r.logo.count('DELETE'), 1);
        expect(
          r.h.container
              .read(merchantBrandingProvider('acme'))
              .branding
              ?.logoMediaId,
          isNull,
        );
        expect(r.revision, before + 1);
      },
    );

    test('remove with no logo is ignored (nothing sent)', () async {
      r.withRecord();
      await r.open();
      final result = await r.n.remove();
      expect(result.ignored, isTrue);
      expect(r.logo.count('DELETE'), 0);
    });

    test(
      'a failed remove keeps the current logo and bumps no revision',
      () async {
        r.withRecord(logoId: FakeLogoBackend.logoId(9));
        await r.open();
        final before = r.revision;
        r.logo.failNext(
          (m, p) => m == 'DELETE',
          FakeLogoBackend.error(500, 'STORAGE_FAILURE'),
        );
        final failed = await r.n.remove();
        expect(failed.ok, isFalse);
        expect(r.s.logoId, FakeLogoBackend.logoId(9));
        expect(r.s.logoBytes, isNotNull);
        expect(r.revision, before, reason: 'a failed remove refreshes nothing');
      },
    );
  });

  group('revision is bumped only after a confirmed write', () {
    test('a failed upload does not bump the public revision', () async {
      r.withRecord();
      await r.open();
      r.source.queue.add(PickOutcome.picked(tinyPng));
      await r.n.pick();
      final before = r.revision;
      r.logo.failNext(
        (m, p) => m == 'POST',
        FakeLogoBackend.error(500, 'STORAGE_FAILURE'),
      );
      await r.n.submit();
      await r.h.settle();
      expect(r.revision, before);
    });
  });

  group('R-04: remove cancellation and stale write results', () {
    test('remove is cancelled at the TRANSPORT when the provider lifecycle '
        'changes (session sign-out)', () async {
      r.withRecord(logoId: FakeLogoBackend.logoId(9));
      await r.open();
      CancelToken? seenToken;
      final previous = r.h.adapter.handler!;
      r.h.adapter.handler = (o, b) {
        if (o.method == 'DELETE' &&
            o.uri.path.endsWith('/merchant/branding/logo')) {
          seenToken = o.cancelToken;
        }
        return previous(o, b);
      };
      final gate = Completer<void>();
      r.logo.failNext(
        (m, p) => m == 'DELETE',
        FakeResponse(204, '', gate: gate.future),
      );
      final future = r.n.remove();
      await r.h.settle();
      expect(r.s.operation, LogoOperation.remove);
      expect(r.h.adapter.methods, contains('DELETE'));
      final before = r.revision;
      // The session ends while the DELETE is in flight: the provider is
      // disposed, which must abort the request itself, not only drop the
      // result.
      await r.h.container.read(sessionControllerProvider.notifier).signOut();
      await r.h.settle();
      // The request's own Dio CancelToken proves the cancellation reached
      // the transport layer.
      expect(seenToken, isNotNull);
      expect(seenToken!.isCancelled, isTrue);
      // The future resolves WITHOUT the gate ever being completed: only a
      // real transport abort can release it (a state guard alone would
      // leave it hanging on the response).
      final result = await future;
      expect(result.ok, isFalse);
      expect(result.failure?.kind, MediaFailureKind.cancelled);
      expect(result.failure?.outcomeUnknown, isTrue);
      expect(r.revision, before);
      gate.complete();
    });

    test(
      'stale remove: a 204 that lands after dispose never reports success',
      () async {
        final repo = _GatedRepo();
        final rig = _Rig(repo: repo);
        addTearDown(rig.dispose);
        rig.withRecord(logoId: FakeLogoBackend.logoId(9));
        await rig.open();
        repo.removeGate = Completer<void>();
        final future = rig.n.remove();
        await rig.h.settle();
        expect(repo.removeCalls, 1);
        final before = rig.revision;
        // The provider is disposed while the DELETE is unanswered. The
        // disposal asks for cancellation, but this fake transport ignores
        // it: the response still arrives (the lost race).
        rig.h.container.invalidate(merchantLogoProvider('acme'));
        await rig.h.settle();
        expect(repo.lastRemoveCancel!.isCancelled, isTrue);
        repo.removeGate!.complete();
        final result = await future;
        await rig.h.settle();
        // The caller never sees a stale success (so the UI never shows the
        // success snackbar for it): the completion is reported cancelled.
        expect(result.ok, isFalse);
        expect(result.failure?.kind, MediaFailureKind.cancelled);
        expect(rig.revision, before, reason: 'no refresh from a stale write');
      },
    );

    test('stale remove: the late 204 mutates nothing — not the rebuilt state, '
        'not the revision, not another store', () async {
      final repo = _GatedRepo();
      final rig = _Rig(repo: repo);
      addTearDown(rig.dispose);
      rig.h.adapter.onGet(
        _tenants,
        FakeResponse(200, [
          tenantJson('acme', 'Acme'),
          tenantJson('beta', 'Beta'),
        ]),
        replace: true,
      );
      // The fake branding record is the acme store only.
      rig.withRecord(logoId: FakeLogoBackend.logoId(9));
      rig.h.adapter.onGet(
        '/t/beta/merchant/branding',
        const FakeResponse(200, ''),
      );
      await rig.open();
      rig.h.container.listen(merchantLogoProvider('beta'), (_, _) {});
      await rig.h.settle();
      await rig.h.settle();
      expect(rig.s.logoId, FakeLogoBackend.logoId(9));
      expect(rig.s.logoBytes, isNotNull);
      final acmeRevision = rig.revision;
      final betaRevision = rig.h.container.read(
        brandingRevisionProvider('beta'),
      );
      repo.removeGate = Completer<void>();
      final future = rig.n.remove();
      await rig.h.settle();
      rig.h.container.invalidate(merchantLogoProvider('acme'));
      await rig.h.settle();
      repo.removeGate!.complete();
      final result = await future;
      await rig.h.settle();
      await rig.h.settle();
      expect(result.ok, isFalse);
      // The rebuilt acme state still shows the logo from the branding
      // record: the stale 204 cleared nothing.
      final acme = rig.h.container.read(merchantLogoProvider('acme'));
      expect(acme.logoId, FakeLogoBackend.logoId(9));
      expect(acme.logoBytes, isNotNull);
      expect(acme.operation, isNull);
      expect(acme.actionFailure, isNull);
      // No revision bump for either store.
      expect(rig.revision, acmeRevision);
      expect(
        rig.h.container.read(brandingRevisionProvider('beta')),
        betaRevision,
      );
      // The other store's state is untouched.
      final beta = rig.h.container.read(merchantLogoProvider('beta'));
      expect(beta.logoId, isNull);
      expect(beta.operation, isNull);
    });

    test('a cancelled remove keeps its idempotency key: the retry of the same '
        'removal intent reuses it', () async {
      r.withRecord(logoId: FakeLogoBackend.logoId(9));
      await r.open();
      final gate = Completer<void>();
      r.logo.failNext(
        (m, p) => m == 'DELETE',
        FakeResponse(204, '', gate: gate.future),
      );
      final first = r.n.remove();
      await r.h.settle();
      expect(r.s.operation, LogoOperation.remove);
      final before = r.revision;
      // The user cancels while the request is in flight: the outcome is
      // unknown (the server may have removed the logo already).
      r.n.cancelOperation();
      final cancelled = await first;
      expect(cancelled.ok, isFalse);
      expect(cancelled.failure?.kind, MediaFailureKind.cancelled);
      expect(cancelled.failure?.outcomeUnknown, isTrue);
      // Nothing is claimed: the current logo is still shown.
      expect(r.s.logoId, FakeLogoBackend.logoId(9));
      expect(r.s.logoBytes, isNotNull);
      expect(r.revision, before);
      gate.complete();
      // The retry of the SAME removal reuses the SAME idempotency key;
      // a cancelled attempt must not mint a new intent.
      final retried = await r.n.remove();
      await r.h.settle();
      await r.h.settle();
      expect(retried.ok, isTrue);
      final keys = r.logo.seen
          .where((x) => x.method == 'DELETE')
          .map((x) => x.key)
          .toList();
      expect(keys, hasLength(2));
      expect(keys.first, isNotNull);
      expect(keys.first, keys.last);
      expect(r.s.logoId, isNull);
      expect(r.revision, before + 1);
    });

    test('stale submit: a 201 that lands after dispose never reports success '
        'and applies nothing', () async {
      final repo = _GatedRepo();
      final rig = _Rig(repo: repo);
      addTearDown(rig.dispose);
      rig.withRecord();
      await rig.open();
      rig.source.queue.add(PickOutcome.picked(tinyPng));
      await rig.n.pick();
      expect(rig.s.pending, isNotNull);
      repo.uploadGate = Completer<StoreLogo>();
      final future = rig.n.submit();
      await rig.h.settle();
      expect(repo.uploadCalls, 1);
      final before = rig.revision;
      // The provider is disposed while the upload is unanswered; the fake
      // transport ignores the cancellation, so the 201 still arrives (the
      // narrow path the epoch guard must close even when Dio cancellation
      // is real).
      rig.h.container.invalidate(merchantLogoProvider('acme'));
      await rig.h.settle();
      expect(repo.lastUploadCancel!.isCancelled, isTrue);
      repo.uploadGate!.complete(
        StoreLogo(id: FakeLogoBackend.logoId(1), contentType: 'image/webp'),
      );
      final result = await future;
      await rig.h.settle();
      expect(result.ok, isFalse);
      expect(result.failure?.kind, MediaFailureKind.cancelled);
      // The stale 201 applied nothing: no logo id, no bytes fetch, no
      // revision bump, no failure banner on the rebuilt provider.
      final acme = rig.h.container.read(merchantLogoProvider('acme'));
      expect(acme.logoId, isNull);
      expect(acme.logoBytes, isNull);
      expect(acme.pending, isNull);
      expect(acme.actionFailure, isNull);
      expect(rig.revision, before);
      expect(repo.bytesCalls, 0);
    });
  });
}
