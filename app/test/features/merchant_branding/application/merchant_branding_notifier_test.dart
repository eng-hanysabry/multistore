import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:multistore_app/core/branding/branding_revision.dart';
import 'package:multistore_app/core/network/providers.dart';
import 'package:multistore_app/features/merchant_access/merchant_access.dart';
import 'package:multistore_app/features/merchant_branding/application/merchant_branding_providers.dart';
import 'package:multistore_app/features/merchant_branding/domain/branding_failure.dart';
import 'package:multistore_app/features/merchant_branding/domain/merchant_branding.dart';

import '../../../helpers/fake_branding_backend.dart';
import '../../../helpers/fake_http_adapter.dart';
import '../../../helpers/merchant_harness.dart';

const _tenants = '/me/merchant/tenants';

class _Rig {
  _Rig({String? role = 'MERCHANT', bool seed = true}) {
    h = MerchantHarness(role: role, seed: seed);
    backend = FakeBrandingBackend();
    h.adapter.handler = backend.handle;
    h.adapter.onGet(_tenants, FakeResponse(200, [tenantJson('acme', 'Acme')]));
  }

  late final MerchantHarness h;
  late final FakeBrandingBackend backend;

  MerchantBrandingNotifier get notifier =>
      h.container.read(merchantBrandingProvider('acme').notifier);
  MerchantBrandingState get state =>
      h.container.read(merchantBrandingProvider('acme'));

  Future<void> open() async {
    h.container.listen(merchantBrandingProvider('acme'), (_, _) {});
    await h.settle();
    await h.settle();
  }

  void dispose() => h.dispose();
}

const _input = BrandingInput(
  displayName: 'New name',
  primaryColor: '#010203',
  secondaryColor: '#0A0B0C',
);

void main() {
  late _Rig r;
  setUp(() => r = _Rig());
  tearDown(() => r.dispose());

  group('loading', () {
    test('loads the confirmed record', () async {
      r.backend.setRecord();
      await r.open();
      expect(r.state.status, MerchantBrandingStatus.ready);
      expect(r.state.branding!.displayName, 'Acme');
    });
    test('no record yet is a ready state with null branding', () async {
      await r.open();
      expect(r.state.status, MerchantBrandingStatus.ready);
      expect(r.state.branding, isNull);
    });
    test('nothing is requested before the store list confirms it', () async {
      final gate = Completer<void>();
      r.h.adapter.routes.remove(_tenants);
      r.h.adapter.onGet(
        _tenants,
        FakeResponse(200, const [], gate: gate.future),
      );
      await r.open();
      expect(r.state.status, MerchantBrandingStatus.idle);
      expect(r.backend.seen, isEmpty);
      gate.complete();
    });
    test('store not listed: idle, no request', () async {
      r.h.adapter.routes.remove(_tenants);
      r.h.adapter.onGet(_tenants, FakeResponse(200, [tenantJson('x', 'X')]));
      await r.open();
      expect(r.state.status, MerchantBrandingStatus.idle);
      expect(r.backend.seen, isEmpty);
    });
    test('customer session: no request', () async {
      final c = _Rig(role: 'CUSTOMER');
      addTearDown(c.dispose);
      await c.open();
      expect(c.state.status, MerchantBrandingStatus.idle);
      expect(c.backend.seen, isEmpty);
    });
    test('guest session: no request', () async {
      final g = _Rig(seed: false);
      addTearDown(g.dispose);
      await g.open();
      expect(g.state.status, MerchantBrandingStatus.idle);
      expect(g.backend.seen, isEmpty);
    });
    test('failure then retry', () async {
      r.backend.failNext('GET', const FakeResponse(500, {'x': 1}));
      await r.open();
      expect(r.state.status, MerchantBrandingStatus.error);
      expect(r.state.failure!.kind, BrandingFailureKind.unexpected);
      await r.notifier.load();
      expect(r.state.status, MerchantBrandingStatus.ready);
    });
    test('network failure', () async {
      r.backend.failNext('GET', const FakeResponse.offline());
      await r.open();
      expect(r.state.failure!.kind, BrandingFailureKind.network);
    });
    test('invalid body is an error, not "no branding"', () async {
      r.backend.failNext('GET', const FakeResponse(200, [1]));
      await r.open();
      expect(r.state.failure!.kind, BrandingFailureKind.invalidData);
    });
    test('429 keeps retry-after', () async {
      r.backend.failNext(
        'GET',
        const FakeResponse(429, {}, headers: {'retry-after': '3'}),
      );
      await r.open();
      expect(r.state.failure!.kind, BrandingFailureKind.rateLimited);
      expect(r.state.failure!.retryAfter, const Duration(seconds: 3));
    });
    test('401 is not an access loss', () async {
      r.backend.failNext(
        'GET',
        FakeBrandingBackend.error(401, 'UNAUTHENTICATED'),
      );
      await r.open();
      expect(r.state.status, isNot(MerchantBrandingStatus.accessRevoked));
    });
    test('a failed reload keeps the shown record', () async {
      r.backend.setRecord();
      await r.open();
      r.backend.failNext('GET', const FakeResponse(500, {'x': 1}));
      await r.notifier.load();
      expect(r.state.status, MerchantBrandingStatus.ready);
      expect(r.state.branding!.displayName, 'Acme');
    });
  });

  group('save', () {
    test(
      'success only after the API confirms; sends the full record',
      () async {
        r.backend.setRecord(logo: 'logo-1');
        await r.open();
        final res = await r.notifier.save(_input);
        expect(res.ok, isTrue);
        expect(r.state.branding!.displayName, 'New name');
        expect(r.state.saving, isFalse);
        expect(r.backend.seen.where((s) => s.method == 'PATCH').single.body, {
          'displayName': 'New name',
          'primaryColor': '#010203',
          'secondaryColor': '#0A0B0C',
          'logoMediaId': 'logo-1',
        });
        expect(r.backend.record!['logoMediaId'], 'logo-1');
      },
    );
    test('first save when no record exists', () async {
      await r.open();
      final res = await r.notifier.save(
        const BrandingInput(displayName: 'N', primaryColor: '#000000'),
      );
      expect(res.ok, isTrue);
      expect(r.backend.seen.last.body, containsPair('logoMediaId', null));
      expect(r.state.branding!.secondaryColor, isNull);
    });
    test('clearing the secondary sends null', () async {
      r.backend.setRecord();
      await r.open();
      await r.notifier.save(
        const BrandingInput(displayName: 'N', primaryColor: '#000000'),
      );
      expect(r.backend.record!['secondaryColor'], isNull);
    });
    test('invalid values never reach the API', () async {
      r.backend.setRecord();
      await r.open();
      for (final i in const [
        BrandingInput(displayName: '', primaryColor: '#000000'),
        BrandingInput(displayName: 'a', primaryColor: 'red'),
        BrandingInput(
          displayName: 'a',
          primaryColor: '#000000',
          secondaryColor: '#12',
        ),
      ]) {
        expect((await r.notifier.save(i)).ignored, isTrue);
      }
      expect(r.backend.count('PATCH'), 0);
    });
    test('double tap sends one request', () async {
      r.backend.setRecord();
      await r.open();
      final gate = Completer<void>();
      r.backend.failNext(
        'PATCH',
        FakeResponse(200, {
          'displayName': 'New name',
          'primaryColor': '#010203',
          'secondaryColor': '#0A0B0C',
          'logoMediaId': null,
          'updatedAt': 'x',
        }, gate: gate.future),
      );
      final first = r.notifier.save(_input);
      await r.h.settle();
      expect(r.state.saving, isTrue);
      final second = await r.notifier.save(_input);
      expect(second.ignored, isTrue);
      gate.complete();
      expect((await first).ok, isTrue);
      expect(r.backend.count('PATCH'), 1);
    });
    test('save while loading or idle is ignored', () async {
      final res = await r.notifier.save(_input);
      expect(res.ignored, isTrue);
    });
    test('400 VALIDATION keeps the record and reports validation', () async {
      r.backend.setRecord();
      await r.open();
      r.backend.failNext('PATCH', FakeBrandingBackend.error(400, 'VALIDATION'));
      final res = await r.notifier.save(_input);
      expect(res.failure!.kind, BrandingFailureKind.validation);
      expect(r.state.branding!.displayName, 'Acme');
      expect(r.state.saveFailure!.kind, BrandingFailureKind.validation);
      expect(r.state.saving, isFalse);
    });
    test('a plain 400 (unknown field) is also validation', () async {
      r.backend.setRecord();
      await r.open();
      r.backend.failNext(
        'PATCH',
        const FakeResponse(400, {'message': 'x', 'statusCode': 400}),
      );
      final res = await r.notifier.save(_input);
      expect(res.failure!.kind, BrandingFailureKind.validation);
    });
    test(
      'network failure: outcome unknown, record kept, retry works',
      () async {
        r.backend.setRecord();
        await r.open();
        r.backend.failNext('PATCH', const FakeResponse.offline());
        final res = await r.notifier.save(_input);
        expect(res.failure!.kind, BrandingFailureKind.network);
        expect(res.failure!.outcomeUnknown, isTrue);
        expect(r.state.branding!.displayName, 'Acme');
        expect((await r.notifier.save(_input)).ok, isTrue);
        expect(r.state.saveFailure, isNull);
      },
    );
    test('429 keeps retry-after', () async {
      r.backend.setRecord();
      await r.open();
      r.backend.failNext(
        'PATCH',
        const FakeResponse(429, {}, headers: {'retry-after': '5'}),
      );
      final res = await r.notifier.save(_input);
      expect(res.failure!.kind, BrandingFailureKind.rateLimited);
      expect(res.failure!.retryAfter, const Duration(seconds: 5));
    });
    test('success body that breaks the contract is invalidData', () async {
      r.backend.setRecord();
      await r.open();
      r.backend.failNext('PATCH', const FakeResponse(200, {'displayName': 1}));
      final res = await r.notifier.save(_input);
      expect(res.failure!.kind, BrandingFailureKind.invalidData);
      expect(r.state.branding!.displayName, 'Acme');
    });
    test('a confirmed save bumps only this store revision', () async {
      r.backend.setRecord();
      await r.open();
      expect(r.h.container.read(brandingRevisionProvider('acme')), 0);
      await r.notifier.save(_input);
      expect(r.h.container.read(brandingRevisionProvider('acme')), 1);
      expect(r.h.container.read(brandingRevisionProvider('other')), 0);
    });
    test('a failed save does not bump the revision', () async {
      r.backend.setRecord();
      await r.open();
      r.backend.failNext('PATCH', FakeBrandingBackend.error(400, 'VALIDATION'));
      await r.notifier.save(_input);
      expect(r.h.container.read(brandingRevisionProvider('acme')), 0);
    });
  });

  group('tenant access loss', () {
    test('403 on save: revoked, data dropped', () async {
      r.backend.setRecord();
      await r.open();
      r.h.adapter.routes.remove(_tenants);
      r.h.adapter.onGet(_tenants, FakeBrandingBackend.error(403, 'FORBIDDEN'));
      r.backend.failNext('PATCH', FakeBrandingBackend.error(403, 'FORBIDDEN'));
      final res = await r.notifier.save(_input);
      expect(res.failure!.kind, BrandingFailureKind.accessRevoked);
      await r.h.settle();
      expect(r.state.status, MerchantBrandingStatus.accessRevoked);
      expect(r.state.branding, isNull);
      expect(r.h.container.read(brandingRevisionProvider('acme')), 0);
    });
    test('403 on load: revoked, no reload loop', () async {
      r.backend.failNext('GET', FakeBrandingBackend.error(403, 'FORBIDDEN'));
      await r.open();
      expect(r.state.status, MerchantBrandingStatus.accessRevoked);
      expect(r.backend.count('GET'), 1);
    });
    test('404 with the store gone from the list: revoked', () async {
      r.backend.setRecord();
      await r.open();
      r.h.adapter.routes.remove(_tenants);
      r.h.adapter.onGet(_tenants, const FakeResponse(200, []));
      r.backend.failNext('PATCH', FakeBrandingBackend.error(404, 'NOT_FOUND'));
      final res = await r.notifier.save(_input);
      expect(res.failure!.kind, BrandingFailureKind.accessRevoked);
    });
    test('404 while the tenant reload fails: not a revocation (F-1)', () async {
      r.backend.setRecord();
      await r.open();
      r.h.adapter.routes.remove(_tenants);
      r.h.adapter.onGet(_tenants, const FakeResponse(500, {'x': 1}));
      r.backend.failNext('PATCH', FakeBrandingBackend.error(404, 'NOT_FOUND'));
      final res = await r.notifier.save(_input);
      expect(res.failure!.kind, isNot(BrandingFailureKind.accessRevoked));
      expect(res.failure!.outcomeUnknown, isTrue);
      await r.h.settle();
      expect(r.state.status, isNot(MerchantBrandingStatus.accessRevoked));
      // Connectivity returns: the record loads again, no stale revocation.
      r.h.adapter.routes.remove(_tenants);
      r.h.adapter.onGet(
        _tenants,
        FakeResponse(200, [tenantJson('acme', 'Acme')]),
      );
      await r.h.container.read(merchantTenantsProvider.notifier).refresh();
      await r.h.settle();
      await r.h.settle();
      expect(r.state.status, MerchantBrandingStatus.ready);
      expect((await r.notifier.save(_input)).ok, isTrue);
    });
  });

  group('session and tenant change', () {
    test('sign-out drops the record', () async {
      r.backend.setRecord();
      await r.open();
      await r.h.container.read(sessionControllerProvider.notifier).signOut();
      await r.h.settle();
      expect(r.state.branding, isNull);
      expect(r.state.status, isNot(MerchantBrandingStatus.ready));
    });
  });
}
