import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:multistore_app/core/storage/secure_token_storage.dart';
import 'package:multistore_app/core/storage/token_storage.dart';

/// Fake used by M0 tests (M0E: testable abstraction, no platform channels).
class FakeTokenStorage implements TokenStorage {
  String? accessToken;
  String? refreshToken;
  var clearCalls = 0;

  @override
  Future<String?> readAccessToken() async => accessToken;

  @override
  Future<String?> readRefreshToken() async => refreshToken;

  @override
  Future<void> writeTokens({
    required String accessToken,
    required String refreshToken,
  }) async {
    this.accessToken = accessToken;
    this.refreshToken = refreshToken;
  }

  @override
  Future<void> clear() async {
    clearCalls++;
    accessToken = null;
    refreshToken = null;
  }
}

class MockSecureStorage extends Mock implements FlutterSecureStorage {}

void main() {
  group('FakeTokenStorage contract', () {
    test('read/write/delete round trip', () async {
      final storage = FakeTokenStorage();
      expect(await storage.readAccessToken(), isNull);
      await storage.writeTokens(accessToken: 'a', refreshToken: 'r');
      expect(await storage.readAccessToken(), 'a');
      expect(await storage.readRefreshToken(), 'r');
      await storage.clear();
      expect(await storage.readAccessToken(), isNull);
      expect(storage.clearCalls, 1);
    });
  });

  group('SecureTokenStorage', () {
    late MockSecureStorage mock;
    late SecureTokenStorage storage;

    setUp(() {
      mock = MockSecureStorage();
      storage = SecureTokenStorage(storage: mock);
    });

    test('writes both tokens under app keys', () async {
      when(
        () => mock.write(
          key: any(named: 'key'),
          value: any(named: 'value'),
        ),
      ).thenAnswer((_) async {});
      await storage.writeTokens(accessToken: 'a', refreshToken: 'r');
      verify(() => mock.write(key: 'multistore.access_token', value: 'a'))
          .called(1);
      verify(() => mock.write(key: 'multistore.refresh_token', value: 'r'))
          .called(1);
    });

    test('reads both tokens', () async {
      when(() => mock.read(key: any(named: 'key'))).thenAnswer(
        (i) async =>
            i.namedArguments[#key] == 'multistore.access_token' ? 'a' : 'r',
      );
      expect(await storage.readAccessToken(), 'a');
      expect(await storage.readRefreshToken(), 'r');
    });

    test('clear deletes both keys', () async {
      when(() => mock.delete(key: any(named: 'key'))).thenAnswer((_) async {});
      await storage.clear();
      verify(() => mock.delete(key: 'multistore.access_token')).called(1);
      verify(() => mock.delete(key: 'multistore.refresh_token')).called(1);
    });

    test('plugin failures map to TokenStorageError with no detail', () async {
      when(() => mock.read(key: any(named: 'key')))
          .thenThrow(Exception('platform says secret stuff'));
      await expectLater(
        storage.readAccessToken,
        throwsA(
          isA<TokenStorageError>().having(
            (e) => e.toString(),
            'toString',
            isNot(contains('secret')),
          ),
        ),
      );
    });
  });
}
