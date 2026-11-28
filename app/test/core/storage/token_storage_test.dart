import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:multistore_app/core/storage/secure_token_storage.dart';
import 'package:multistore_app/core/storage/token_storage.dart';

import '../../helpers/fake_token_storage.dart';

class MockSecureStorage extends Mock implements FlutterSecureStorage {}

void main() {
  group('FakeTokenStorage contract', () {
    test('read/write/delete round trip', () async {
      final storage = FakeTokenStorage();
      expect(await storage.readSession(), isNull);
      await storage.writeSession(
        const StoredSession(
          accessToken: 'a',
          accessTokenExpiresIn: 900,
          refreshToken: 'r',
        ),
      );
      final session = await storage.readSession();
      expect(session?.accessToken, 'a');
      expect(session?.accessTokenExpiresIn, 900);
      expect(session?.refreshToken, 'r');
      await storage.clear();
      expect(await storage.readSession(), isNull);
      expect(storage.clearCalls, 1);
    });
  });

  group('SecureTokenStorage (single session record, M2 B5)', () {
    late MockSecureStorage mock;
    late SecureTokenStorage storage;

    setUp(() {
      mock = MockSecureStorage();
      storage = SecureTokenStorage(storage: mock);
    });

    test('writes the whole pair as ONE JSON record under one key', () async {
      String? writtenKey;
      String? writtenValue;
      when(
        () => mock.write(
          key: any(named: 'key'),
          value: any(named: 'value'),
        ),
      ).thenAnswer((i) async {
        writtenKey = i.namedArguments[#key] as String;
        writtenValue = i.namedArguments[#value] as String;
      });
      await storage.writeSession(
        const StoredSession(
          accessToken: 'a',
          accessTokenExpiresIn: 900,
          refreshToken: 'r',
        ),
      );
      // Exactly one write: no half-pair can be persisted (B5).
      verify(
        () => mock.write(
          key: any(named: 'key'),
          value: any(named: 'value'),
        ),
      ).called(1);
      expect(writtenKey, 'multistore.session.v1');
      expect(writtenValue, contains('"accessToken":"a"'));
      expect(writtenValue, contains('"refreshToken":"r"'));
      expect(writtenValue, contains('"accessTokenExpiresIn":900'));
    });

    test('reads a stored session record', () async {
      when(() => mock.read(key: any(named: 'key'))).thenAnswer(
        (_) async =>
            '{"accessToken":"a","accessTokenExpiresIn":900,"refreshToken":"r"}',
      );
      final session = await storage.readSession();
      expect(session?.accessToken, 'a');
      expect(session?.accessTokenExpiresIn, 900);
      expect(session?.refreshToken, 'r');
    });

    test('absent, malformed or partial records read as null', () async {
      when(() => mock.read(key: any(named: 'key')))
          .thenAnswer((_) async => null);
      expect(await storage.readSession(), isNull);
      when(() => mock.read(key: any(named: 'key')))
          .thenAnswer((_) async => 'not json');
      expect(await storage.readSession(), isNull);
      // Half a pair is not a session.
      when(() => mock.read(key: any(named: 'key')))
          .thenAnswer((_) async => '{"accessToken":"a"}');
      expect(await storage.readSession(), isNull);
    });

    test('clear deletes the session key', () async {
      when(() => mock.delete(key: any(named: 'key'))).thenAnswer((_) async {});
      await storage.clear();
      verify(() => mock.delete(key: 'multistore.session.v1')).called(1);
    });

    test('plugin failures map to TokenStorageError with no detail', () async {
      when(() => mock.read(key: any(named: 'key')))
          .thenThrow(Exception('platform says secret stuff'));
      await expectLater(
        storage.readSession,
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
