import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:multistore_app/core/branding/branding_revision.dart';
import 'package:multistore_app/core/network/providers.dart';
import 'package:multistore_app/features/merchant_access/merchant_access.dart';
import 'package:multistore_app/features/merchant_contact/application/merchant_contact_providers.dart';
import 'package:multistore_app/features/merchant_contact/domain/contact_failure.dart';
import 'package:multistore_app/features/merchant_contact/domain/merchant_contact.dart';

import '../../../helpers/fake_contact_backend.dart';
import '../../../helpers/fake_http_adapter.dart';
import '../../../helpers/merchant_harness.dart';

const _tenants = '/me/merchant/tenants';

class _Rig {
  _Rig({String? role = 'MERCHANT', bool seed = true}) {
    h = MerchantHarness(role: role, seed: seed);
    backend = FakeContactBackend();
    h.adapter.handler = backend.handle;
    h.adapter.onGet(_tenants, FakeResponse(200, [tenantJson('acme', 'Acme')]));
  }

  late final MerchantHarness h;
  late final FakeContactBackend backend;

  MerchantContactNotifier get notifier =>
      h.container.read(merchantContactProvider('acme').notifier);
  MerchantContactState get state =>
      h.container.read(merchantContactProvider('acme'));

  Future<void> open() async {
    h.container.listen(merchantContactProvider('acme'), (_, _) {});
    await h.settle();
    await h.settle();
  }

  void dispose() => h.dispose();
}

const _all = MerchantContact(
  phone: '0123456789',
  whatsapp: '0123456780',
  email: 'a@b.co',
);

void main() {
  late _Rig r;
  setUp(() => r = _Rig());
  tearDown(() => r.dispose());

  group('loading', () {
    test('loads the confirmed contact', () async {
      r.backend.setStored(phone: '0123456789', email: 'a@b.co');
      await r.open();
      expect(r.state.status, MerchantContactStatus.ready);
      expect(r.state.contact!.phone, '0123456789');
      expect(r.state.contact!.whatsapp, isNull);
    });
    test('empty store: ready with an empty contact', () async {
      await r.open();
      expect(r.state.status, MerchantContactStatus.ready);
      expect(r.state.contact!.isEmpty, isTrue);
    });
    test('nothing is requested before the store list confirms it', () async {
      final gate = Completer<void>();
      r.h.adapter.routes.remove(_tenants);
      r.h.adapter.onGet(
        _tenants,
        FakeResponse(200, const [], gate: gate.future),
      );
      await r.open();
      expect(r.state.status, MerchantContactStatus.idle);
      expect(r.backend.seen, isEmpty);
      gate.complete();
    });
    test('store not listed: idle, no request', () async {
      r.h.adapter.routes.remove(_tenants);
      r.h.adapter.onGet(_tenants, FakeResponse(200, [tenantJson('x', 'X')]));
      await r.open();
      expect(r.state.status, MerchantContactStatus.idle);
      expect(r.backend.seen, isEmpty);
    });
    test('customer session: no request', () async {
      final c = _Rig(role: 'CUSTOMER');
      addTearDown(c.dispose);
      await c.open();
      expect(c.state.status, MerchantContactStatus.idle);
      expect(c.backend.seen, isEmpty);
    });
    test('guest session: no request', () async {
      final g = _Rig(seed: false);
      addTearDown(g.dispose);
      await g.open();
      expect(g.state.status, MerchantContactStatus.idle);
      expect(g.backend.seen, isEmpty);
    });
    test('failure then retry', () async {
      r.backend.failNext('GET', const FakeResponse(500, {'x': 1}));
      await r.open();
      expect(r.state.status, MerchantContactStatus.error);
      expect(r.state.failure!.kind, ContactFailureKind.unexpected);
      await r.notifier.load();
      expect(r.state.status, MerchantContactStatus.ready);
    });
    test('network failure', () async {
      r.backend.failNext('GET', const FakeResponse.offline());
      await r.open();
      expect(r.state.failure!.kind, ContactFailureKind.network);
    });
    test('invalid body is an error, not "no contact"', () async {
      r.backend.failNext('GET', const FakeResponse(200, [1]));
      await r.open();
      expect(r.state.failure!.kind, ContactFailureKind.invalidData);
    });
    test('429 keeps retry-after', () async {
      r.backend.failNext(
        'GET',
        const FakeResponse(429, {}, headers: {'retry-after': '3'}),
      );
      await r.open();
      expect(r.state.failure!.kind, ContactFailureKind.rateLimited);
      expect(r.state.failure!.retryAfter, const Duration(seconds: 3));
    });
    test('401 is not an access loss', () async {
      r.backend.failNext(
        'GET',
        FakeContactBackend.error(401, 'UNAUTHENTICATED'),
      );
      await r.open();
      expect(r.state.status, isNot(MerchantContactStatus.accessRevoked));
    });
    test('a failed reload keeps the shown contact', () async {
      r.backend.setStored(phone: '0123456789');
      await r.open();
      r.backend.failNext('GET', const FakeResponse(500, {'x': 1}));
      await r.notifier.load();
      expect(r.state.status, MerchantContactStatus.ready);
      expect(r.state.contact!.phone, '0123456789');
    });
    test('a stale load never overwrites a newer one', () async {
      r.backend.setStored(phone: '0123456789');
      await r.open();
      final gate = Completer<void>();
      r.backend.failNext(
        'GET',
        FakeResponse(200, {'phone': '0000000000'}, gate: gate.future),
      );
      final stale = r.notifier.load();
      await r.h.settle();
      await r.notifier.load();
      gate.complete();
      await stale;
      expect(r.state.contact!.phone, '0123456789');
    });
  });

  group('save: full final state', () {
    test('sends all three kept channels; success after the API', () async {
      await r.open();
      final res = await r.notifier.save(_all);
      expect(res.ok, isTrue);
      expect(r.state.contact, _all);
      expect(r.state.saving, isFalse);
      expect(r.backend.seen.where((s) => s.method == 'PATCH').single.body, {
        'phone': '0123456789',
        'whatsapp': '0123456780',
        'email': 'a@b.co',
      });
    });
    test(
      'edit phone only: whatsapp and email are sent back unchanged',
      () async {
        r.backend.setStored(
          phone: '0123456789',
          whatsapp: '0123456780',
          email: 'a@b.co',
        );
        await r.open();
        await r.notifier.save(
          const MerchantContact(
            phone: '0999999999',
            whatsapp: '0123456780',
            email: 'a@b.co',
          ),
        );
        expect(r.backend.stored, {
          'phone': '0999999999',
          'whatsapp': '0123456780',
          'email': 'a@b.co',
        });
      },
    );
    test('clear phone only: only phone disappears', () async {
      r.backend.setStored(
        phone: '0123456789',
        whatsapp: '0123456780',
        email: 'a@b.co',
      );
      await r.open();
      await r.notifier.save(
        const MerchantContact(whatsapp: '0123456780', email: 'a@b.co'),
      );
      expect(r.backend.stored, {'whatsapp': '0123456780', 'email': 'a@b.co'});
      expect(r.state.contact!.phone, isNull);
      expect(r.backend.seen.last.body, isNot(contains('phone')));
    });
    test('clear everything sends {} and stores nothing', () async {
      r.backend.setStored(phone: '0123456789');
      await r.open();
      final res = await r.notifier.save(const MerchantContact());
      expect(res.ok, isTrue);
      expect(r.backend.seen.last.body, <String, dynamic>{});
      expect(r.backend.stored, isEmpty);
      expect(r.state.contact!.isEmpty, isTrue);
    });
    test('invalid values never reach the API', () async {
      r.backend.setStored(phone: '0123456789');
      await r.open();
      for (final c in const [
        MerchantContact(phone: '123'),
        MerchantContact(whatsapp: '1234567890123456'),
        MerchantContact(email: 'nope'),
      ]) {
        expect((await r.notifier.save(c)).ignored, isTrue);
      }
      expect(r.backend.count('PATCH'), 0);
    });
    test('double tap sends one request', () async {
      await r.open();
      final gate = Completer<void>();
      r.backend.failNext(
        'PATCH',
        FakeResponse(200, {'phone': '0123456789'}, gate: gate.future),
      );
      final first = r.notifier.save(const MerchantContact(phone: '0123456789'));
      await r.h.settle();
      expect(r.state.saving, isTrue);
      final second = await r.notifier.save(
        const MerchantContact(phone: '0123456789'),
      );
      expect(second.ignored, isTrue);
      gate.complete();
      expect((await first).ok, isTrue);
      expect(r.backend.count('PATCH'), 1);
    });
    test('save while loading or idle is ignored', () async {
      expect((await r.notifier.save(_all)).ignored, isTrue);
    });
    test('400 VALIDATION keeps the contact and reports validation', () async {
      r.backend.setStored(phone: '0123456789');
      await r.open();
      r.backend.failNext('PATCH', FakeContactBackend.error(400, 'VALIDATION'));
      final res = await r.notifier.save(_all);
      expect(res.failure!.kind, ContactFailureKind.validation);
      expect(r.state.contact!.phone, '0123456789');
      expect(r.state.contact!.whatsapp, isNull);
      expect(r.state.saveFailure!.kind, ContactFailureKind.validation);
      expect(r.state.saving, isFalse);
    });
    test('network failure: outcome unknown, kept, retry works', () async {
      r.backend.setStored(phone: '0123456789');
      await r.open();
      r.backend.failNext('PATCH', const FakeResponse.offline());
      final res = await r.notifier.save(_all);
      expect(res.failure!.kind, ContactFailureKind.network);
      expect(res.failure!.outcomeUnknown, isTrue);
      expect(r.state.contact!.whatsapp, isNull);
      expect((await r.notifier.save(_all)).ok, isTrue);
      expect(r.state.saveFailure, isNull);
    });
    test('429 keeps retry-after', () async {
      await r.open();
      r.backend.failNext(
        'PATCH',
        const FakeResponse(429, {}, headers: {'retry-after': '5'}),
      );
      final res = await r.notifier.save(_all);
      expect(res.failure!.kind, ContactFailureKind.rateLimited);
      expect(res.failure!.retryAfter, const Duration(seconds: 5));
    });
    test('success body that breaks the contract is invalidData', () async {
      await r.open();
      r.backend.failNext('PATCH', const FakeResponse(200, {'phone': 1}));
      final res = await r.notifier.save(_all);
      expect(res.failure!.kind, ContactFailureKind.invalidData);
      expect(r.state.contact!.isEmpty, isTrue);
    });
    test('a confirmed save bumps only this store revision', () async {
      await r.open();
      expect(r.h.container.read(brandingRevisionProvider('acme')), 0);
      await r.notifier.save(_all);
      expect(r.h.container.read(brandingRevisionProvider('acme')), 1);
      expect(r.h.container.read(brandingRevisionProvider('other')), 0);
    });
    test('a failed save does not bump the revision', () async {
      await r.open();
      r.backend.failNext('PATCH', FakeContactBackend.error(400, 'VALIDATION'));
      await r.notifier.save(_all);
      expect(r.h.container.read(brandingRevisionProvider('acme')), 0);
    });
  });

  group('tenant access loss', () {
    test('403 on save: revoked, data dropped, no bump', () async {
      r.backend.setStored(phone: '0123456789');
      await r.open();
      r.h.adapter.routes.remove(_tenants);
      r.h.adapter.onGet(_tenants, FakeContactBackend.error(403, 'FORBIDDEN'));
      r.backend.failNext('PATCH', FakeContactBackend.error(403, 'FORBIDDEN'));
      final res = await r.notifier.save(_all);
      expect(res.failure!.kind, ContactFailureKind.accessRevoked);
      await r.h.settle();
      expect(r.state.status, MerchantContactStatus.accessRevoked);
      expect(r.state.contact, isNull);
      expect(r.h.container.read(brandingRevisionProvider('acme')), 0);
    });
    test('403 on load: revoked, no reload loop', () async {
      r.backend.failNext('GET', FakeContactBackend.error(403, 'FORBIDDEN'));
      await r.open();
      expect(r.state.status, MerchantContactStatus.accessRevoked);
      expect(r.backend.count('GET'), 1);
    });
    test('404 with the store gone from the list: revoked', () async {
      await r.open();
      r.h.adapter.routes.remove(_tenants);
      r.h.adapter.onGet(_tenants, const FakeResponse(200, []));
      r.backend.failNext('PATCH', FakeContactBackend.error(404, 'NOT_FOUND'));
      final res = await r.notifier.save(_all);
      expect(res.failure!.kind, ContactFailureKind.accessRevoked);
    });
    test('404 while the tenant reload fails: not a revocation (F-1)', () async {
      await r.open();
      r.h.adapter.routes.remove(_tenants);
      r.h.adapter.onGet(_tenants, const FakeResponse(500, {'x': 1}));
      r.backend.failNext('PATCH', FakeContactBackend.error(404, 'NOT_FOUND'));
      final res = await r.notifier.save(_all);
      expect(res.failure!.kind, isNot(ContactFailureKind.accessRevoked));
      expect(res.failure!.outcomeUnknown, isTrue);
      await r.h.settle();
      expect(r.state.status, isNot(MerchantContactStatus.accessRevoked));
      r.h.adapter.routes.remove(_tenants);
      r.h.adapter.onGet(
        _tenants,
        FakeResponse(200, [tenantJson('acme', 'Acme')]),
      );
      await r.h.container.read(merchantTenantsProvider.notifier).refresh();
      await r.h.settle();
      await r.h.settle();
      expect(r.state.status, MerchantContactStatus.ready);
      expect((await r.notifier.save(_all)).ok, isTrue);
    });
  });

  group('session and tenant change', () {
    test('sign-out drops the contact', () async {
      r.backend.setStored(phone: '0123456789');
      await r.open();
      await r.h.container.read(sessionControllerProvider.notifier).signOut();
      await r.h.settle();
      expect(r.state.contact, isNull);
      expect(r.state.status, isNot(MerchantContactStatus.ready));
    });
    test(
      'a save that finishes after sign-out is cancelled, not applied',
      () async {
        await r.open();
        final gate = Completer<void>();
        r.backend.failNext(
          'PATCH',
          FakeResponse(200, {'phone': '0123456789'}, gate: gate.future),
        );
        final pending = r.notifier.save(
          const MerchantContact(phone: '0123456789'),
        );
        await r.h.settle();
        await r.h.container.read(sessionControllerProvider.notifier).signOut();
        await r.h.settle();
        gate.complete();
        final res = await pending;
        expect(res.ok, isFalse);
        expect(r.state.contact, isNull);
        expect(r.h.container.read(brandingRevisionProvider('acme')), 0);
      },
    );
  });
}
