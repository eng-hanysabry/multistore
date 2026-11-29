import 'package:flutter_test/flutter_test.dart';
import 'package:multistore_app/core/error/app_error.dart';
import 'package:multistore_app/core/network/providers.dart';
import 'package:multistore_app/features/auth/application/session_controller.dart';
import 'package:multistore_app/features/auth/domain/auth_models.dart';

import '../../helpers/fake_auth_repository.dart';
import '../../helpers/merchant_harness.dart';

const _rt = '12345678-1234-1234-1234-123456789012';

Map<String, dynamic> _json({Object? role = 'MERCHANT'}) => {
  'accessToken': 'a',
  'accessTokenExpiresIn': 900,
  'refreshToken': _rt,
  'role': ?role,
};

AuthTokens _tokens(AuthRole role) => AuthTokens(
  accessToken: 'a2',
  accessTokenExpiresIn: 900,
  refreshToken: _rt,
  role: role,
);

void main() {
  group('AuthRole', () {
    test('wire values', () {
      expect(AuthRole.customer.wire, 'CUSTOMER');
      expect(AuthRole.merchant.wire, 'MERCHANT');
    });
    for (final v in ['CUSTOMER', 'MERCHANT']) {
      test('tryParse accepts $v', () {
        expect(AuthRole.tryParse(v)?.wire, v);
      });
    }
    for (final v in [
      null,
      '',
      'merchant',
      'Merchant',
      'customer',
      'ADMIN',
      'MERCHANT ',
      1,
      true,
    ]) {
      test('tryParse rejects $v', () {
        expect(AuthRole.tryParse(v), isNull);
      });
    }
  });

  group('AuthTokens.tryParse role', () {
    test('merchant role parsed', () {
      expect(AuthTokens.tryParse(_json())?.role, AuthRole.merchant);
    });
    test('customer role parsed', () {
      expect(
        AuthTokens.tryParse(_json(role: 'CUSTOMER'))?.role,
        AuthRole.customer,
      );
    });
    for (final r in [null, 'merchant', 'OWNER', '', 3]) {
      test('missing/unknown role $r rejected', () {
        expect(AuthTokens.tryParse(_json(role: r)), isNull);
      });
    }
    test('toJson carries role and toString hides tokens', () {
      final t = _tokens(AuthRole.merchant);
      expect(t.toJson()['role'], 'MERCHANT');
      expect(t.toString(), isNot(contains('a2')));
      expect(t.toString(), isNot(contains(_rt)));
    });
    test('session toString hides tokens', () {
      expect(
        AuthSession(tokens: _tokens(AuthRole.merchant)).toString(),
        'AuthSession()',
      );
    });
  });

  group('startup restore', () {
    test('MERCHANT record restores as merchant', () async {
      final h = MerchantHarness();
      addTearDown(h.dispose);
      h.start();
      await h.settle();
      expect(h.session.status, SessionStatus.merchant);
      expect(h.session.isMerchant, isTrue);
      expect(h.session.session?.role, AuthRole.merchant);
    });
    test('CUSTOMER record restores as customer', () async {
      final h = MerchantHarness(role: 'CUSTOMER');
      addTearDown(h.dispose);
      h.start();
      await h.settle();
      expect(h.session.status, SessionStatus.customer);
    });
    test('legacy record without role restores as customer', () async {
      final h = MerchantHarness(role: null);
      addTearDown(h.dispose);
      h.start();
      await h.settle();
      expect(h.session.isCustomer, isTrue);
      expect(h.session.isMerchant, isFalse);
    });
    for (final bad in ['ADMIN', 'merchant', '', 'MERCHANT2']) {
      test('unknown stored role "$bad" clears and becomes guest', () async {
        final h = MerchantHarness(role: bad);
        addTearDown(h.dispose);
        h.start();
        await h.settle();
        expect(h.session.status, SessionStatus.guest);
        expect(h.storage.clearCalls, 1);
        expect(h.storage.session, isNull);
      });
    }
    test('no stored session is guest', () async {
      final h = MerchantHarness(seed: false);
      addTearDown(h.dispose);
      h.start();
      await h.settle();
      expect(h.session.status, SessionStatus.guest);
    });
    test('unreadable storage is guest, not a faked session', () async {
      final h = MerchantHarness();
      addTearDown(h.dispose);
      h.storage.failReads = true;
      h.start();
      await h.settle();
      expect(h.session.status, SessionStatus.guest);
    });
    test('restore makes no network request', () async {
      final h = MerchantHarness();
      addTearDown(h.dispose);
      h.start();
      await h.settle();
      expect(h.adapter.requests, isEmpty);
    });
  });

  group('adopt / persist', () {
    test('merchant tokens persist role and become merchant', () async {
      final h = MerchantHarness(seed: false);
      addTearDown(h.dispose);
      h.start();
      await h.settle();
      await h.container
          .read(sessionControllerProvider.notifier)
          .adoptSession(_tokens(AuthRole.merchant));
      expect(h.session.isMerchant, isTrue);
      expect(h.storage.written.single.role, 'MERCHANT');
    });
    test('customer tokens persist role CUSTOMER', () async {
      final h = MerchantHarness(seed: false);
      addTearDown(h.dispose);
      h.start();
      await h.settle();
      await h.container
          .read(sessionControllerProvider.notifier)
          .adoptSession(_tokens(AuthRole.customer));
      expect(h.session.isCustomer, isTrue);
      expect(h.storage.written.single.role, 'CUSTOMER');
    });
    test('persist failure leaves guest and reports logout', () async {
      final h = MerchantHarness(seed: false);
      addTearDown(h.dispose);
      h.start();
      await h.settle();
      h.storage.failWrites = true;
      await expectLater(
        h.container
            .read(sessionControllerProvider.notifier)
            .adoptSession(_tokens(AuthRole.merchant)),
        throwsA(isA<SessionPersistError>()),
      );
      expect(h.session.status, SessionStatus.guest);
      expect(h.auth.calls, contains('logout'));
    });
    test('StoredSession toString hides tokens', () {
      final s = storedSession();
      expect(s.toString(), isNot(contains('m-access')));
      expect(s.toString(), isNot(contains(merchantRefresh)));
    });
  });

  group('refresh role guard', () {
    test('same role rotates and persists', () async {
      final h = MerchantHarness();
      addTearDown(h.dispose);
      h.start();
      await h.settle();
      await h.container
          .read(sessionControllerProvider.notifier)
          .sessionRotated(_tokens(AuthRole.merchant));
      expect(h.session.isMerchant, isTrue);
      expect(h.storage.written.last.accessToken, 'a2');
    });
    test('merchant → customer rotation rejected, nothing written', () async {
      final h = MerchantHarness();
      addTearDown(h.dispose);
      h.start();
      await h.settle();
      await expectLater(
        h.container
            .read(sessionControllerProvider.notifier)
            .sessionRotated(_tokens(AuthRole.customer)),
        throwsA(isA<SessionRoleMismatch>()),
      );
      expect(h.storage.written, isEmpty);
      expect(h.session.isMerchant, isTrue);
    });
    test('customer → merchant rotation rejected', () async {
      final h = MerchantHarness(role: 'CUSTOMER');
      addTearDown(h.dispose);
      h.start();
      await h.settle();
      await expectLater(
        h.container
            .read(sessionControllerProvider.notifier)
            .sessionRotated(_tokens(AuthRole.merchant)),
        throwsA(isA<SessionRoleMismatch>()),
      );
      expect(h.session.isCustomer, isTrue);
    });
    test('rotation without a session rejected', () async {
      final h = MerchantHarness(seed: false);
      addTearDown(h.dispose);
      h.start();
      await h.settle();
      await expectLater(
        h.container
            .read(sessionControllerProvider.notifier)
            .sessionRotated(_tokens(AuthRole.merchant)),
        throwsA(isA<SessionRoleMismatch>()),
      );
    });
    test('SessionRoleMismatch toString has no secrets', () {
      expect(const SessionRoleMismatch().toString(), 'SessionRoleMismatch');
    });
  });

  group('logout / revoke', () {
    test('signOut calls server then clears locally', () async {
      final h = MerchantHarness();
      addTearDown(h.dispose);
      h.start();
      await h.settle();
      await h.container.read(sessionControllerProvider.notifier).signOut();
      expect(h.auth.logoutTokens, [merchantRefresh]);
      expect(h.session.status, SessionStatus.guest);
      expect(h.storage.session, isNull);
    });
    test('signOut clears locally even if server fails', () async {
      final h = MerchantHarness();
      addTearDown(h.dispose);
      h.start();
      await h.settle();
      h.auth.nextError = const ConnectionError();
      await h.container.read(sessionControllerProvider.notifier).signOut();
      expect(h.session.status, SessionStatus.guest);
      expect(h.storage.session, isNull);
    });
    test('sessionRevoked clears without a server call', () async {
      final h = MerchantHarness();
      addTearDown(h.dispose);
      h.start();
      await h.settle();
      await h.container
          .read(sessionControllerProvider.notifier)
          .sessionRevoked();
      expect(h.auth.calls, isNot(contains('logout')));
      expect(h.session.status, SessionStatus.guest);
    });
  });

  test('FakeAuthRepository records login mode', () async {
    final a = FakeAuthRepository();
    await a.login(email: 'e', password: 'p', mode: AuthRole.merchant);
    await a.login(email: 'e', password: 'p');
    expect(a.loginModes, [AuthRole.merchant, AuthRole.customer]);
  });
}
