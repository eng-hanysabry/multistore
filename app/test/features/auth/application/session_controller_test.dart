import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:multistore_app/core/error/app_error.dart';
import 'package:multistore_app/core/network/providers.dart';
import 'package:multistore_app/core/storage/token_storage.dart';
import 'package:multistore_app/features/auth/application/session_controller.dart';

import '../../../helpers/fake_auth_repository.dart';
import '../../../helpers/fake_token_storage.dart';

void main() {
  late FakeTokenStorage storage;
  late FakeAuthRepository repo;
  late ProviderContainer container;

  const stored = StoredSession(
    accessToken: 'stored-a',
    accessTokenExpiresIn: 900,
    refreshToken: '12345678-1234-1234-1234-123456789012',
  );

  SessionController controller() {
    final c = container.read(sessionControllerProvider.notifier);
    container.listen(sessionControllerProvider, (_, _) {});
    return c;
  }

  Future<void> settle() => Future<void>.delayed(Duration.zero);

  setUp(() {
    storage = FakeTokenStorage();
    repo = FakeAuthRepository();
    container = ProviderContainer(
      overrides: [
        tokenStorageProvider.overrideWithValue(storage),
        authRepositoryProvider.overrideWithValue(repo),
      ],
    );
  });

  tearDown(() => container.dispose());

  group('startup restoration (B12)', () {
    test('empty storage restores to guest', () async {
      controller();
      await settle();
      expect(
        container.read(sessionControllerProvider).status,
        SessionStatus.guest,
      );
    });

    test('stored session restores to customer without any refresh', () async {
      storage.session = stored;
      controller();
      await settle();
      final state = container.read(sessionControllerProvider);
      expect(state.status, SessionStatus.customer);
      expect(state.session?.accessToken, 'stored-a');
      expect(state.session?.tokens.accessTokenExpiresIn, 900);
      expect(repo.calls, isEmpty); // no refresh/login call at startup
    });

    test(
      'unreadable storage restores to guest, never fakes a session',
      () async {
        storage.failReads = true;
        controller();
        await settle();
        expect(
          container.read(sessionControllerProvider).status,
          SessionStatus.guest,
        );
      },
    );
  });

  group('adoptSession (login + verify auto-login)', () {
    test('persists one record and becomes customer', () async {
      final c = controller();
      await settle();
      await c.adoptSession(FakeAuthRepository.sampleTokens);
      final state = container.read(sessionControllerProvider);
      expect(state.status, SessionStatus.customer);
      expect(storage.session?.accessToken, 'access-1');
      expect(
        storage.session?.refreshToken,
        '12345678-1234-1234-1234-123456789012',
      );
      expect(storage.session?.accessTokenExpiresIn, 900);
      expect(storage.written.length, 1);
    });

    test(
      'storage failure: no session, best-effort server logout, safe error',
      () async {
        storage.failWrites = true;
        final c = controller();
        await settle();
        await expectLater(
          c.adoptSession(FakeAuthRepository.sampleTokens),
          throwsA(
            isA<SessionPersistError>().having(
              (e) => e.serverLogoutCompleted,
              'serverLogoutCompleted',
              true,
            ),
          ),
        );
        final state = container.read(sessionControllerProvider);
        expect(state.status, SessionStatus.guest);
        expect(storage.session, isNull); // no partial session
        // exactly one best-effort logout with the orphaned refresh token
        expect(repo.logoutTokens, ['12345678-1234-1234-1234-123456789012']);
      },
    );

    test(
      'storage failure with network-cut logout reports incomplete logout',
      () async {
        storage.failWrites = true;
        repo.nextError = const ConnectionError();
        final c = controller();
        await settle();
        await expectLater(
          c.adoptSession(FakeAuthRepository.sampleTokens),
          throwsA(
            isA<SessionPersistError>().having(
              (e) => e.serverLogoutCompleted,
              'serverLogoutCompleted',
              false,
            ),
          ),
        );
        expect(
          container.read(sessionControllerProvider).status,
          SessionStatus.guest,
        );
      },
    );
  });

  group('signOut and revocation (B8)', () {
    test('signOut calls server logout then clears local session', () async {
      storage.session = stored;
      final c = controller();
      await settle();
      expect(container.read(sessionControllerProvider).isCustomer, isTrue);
      await c.signOut();
      expect(repo.logoutTokens, ['12345678-1234-1234-1234-123456789012']);
      expect(storage.session, isNull);
      expect(storage.clearCalls, 1);
      expect(
        container.read(sessionControllerProvider).status,
        SessionStatus.guest,
      );
    });

    test('signOut with network failure still clears local session', () async {
      storage.session = stored;
      repo.nextError = const ConnectionError();
      final c = controller();
      await settle();
      await c.signOut();
      expect(storage.session, isNull);
      expect(
        container.read(sessionControllerProvider).status,
        SessionStatus.guest,
      );
    });

    test('sessionRevoked clears without any server call', () async {
      storage.session = stored;
      final c = controller();
      await settle();
      await c.sessionRevoked();
      expect(repo.calls, isEmpty);
      expect(storage.session, isNull);
      expect(
        container.read(sessionControllerProvider).status,
        SessionStatus.guest,
      );
    });
  });
}
