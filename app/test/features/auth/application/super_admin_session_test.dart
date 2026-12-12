import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:multistore_app/core/network/providers.dart';
import 'package:multistore_app/core/storage/token_storage.dart';
import 'package:multistore_app/features/auth/application/session_controller.dart';
import 'package:multistore_app/features/auth/domain/auth_models.dart';

import '../../../helpers/fake_auth_repository.dart';
import '../../../helpers/fake_token_storage.dart';

/// IP-8: a Super Admin session is a session like the others. The role always
/// comes from the API, never from the client's request or from anything
/// cached, and an ordinary session is never treated as an admin one.
void main() {
  late FakeTokenStorage storage;
  late FakeAuthRepository repo;
  late ProviderContainer container;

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

  test('a stored SUPER_ADMIN session restores as a Super Admin', () async {
    storage.session = const StoredSession(
      accessToken: 'stored-a',
      accessTokenExpiresIn: 900,
      refreshToken: '12345678-1234-1234-1234-123456789012',
      role: 'SUPER_ADMIN',
    );
    controller();
    await settle();
    final state = container.read(sessionControllerProvider);
    expect(state.status, SessionStatus.superAdmin);
    expect(state.isSuperAdmin, isTrue);
    expect(state.isCustomer, isFalse);
    expect(state.isMerchant, isFalse);
  });

  test('a stored MERCHANT session is not a Super Admin', () async {
    storage.session = const StoredSession(
      accessToken: 'stored-a',
      accessTokenExpiresIn: 900,
      refreshToken: '12345678-1234-1234-1234-123456789012',
      role: 'MERCHANT',
    );
    controller();
    await settle();
    expect(container.read(sessionControllerProvider).isSuperAdmin, isFalse);
  });

  test('adopting SUPER_ADMIN tokens makes the session a Super Admin', () async {
    controller();
    await settle();
    await container
        .read(sessionControllerProvider.notifier)
        .adoptSession(
          const AuthTokens(
            accessToken: 'a',
            accessTokenExpiresIn: 900,
            refreshToken: '12345678-1234-1234-1234-123456789012',
            role: AuthRole.superAdmin,
          ),
        );
    final state = container.read(sessionControllerProvider);
    expect(state.status, SessionStatus.superAdmin);
    expect(storage.session?.role, 'SUPER_ADMIN');
  });

  test('a rotation that changes the role is refused', () async {
    controller();
    await settle();
    await container
        .read(sessionControllerProvider.notifier)
        .adoptSession(
          const AuthTokens(
            accessToken: 'a',
            accessTokenExpiresIn: 900,
            refreshToken: '12345678-1234-1234-1234-123456789012',
            role: AuthRole.superAdmin,
          ),
        );
    await expectLater(
      container
          .read(sessionControllerProvider.notifier)
          .sessionRotated(
            const AuthTokens(
              accessToken: 'b',
              accessTokenExpiresIn: 900,
              refreshToken: '12345678-1234-1234-1234-123456789012',
            ),
          ),
      throwsA(isA<SessionRoleMismatch>()),
    );
    expect(
      container.read(sessionControllerProvider).status,
      SessionStatus.superAdmin,
    );
  });
}
