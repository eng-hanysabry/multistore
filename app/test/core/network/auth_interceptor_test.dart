import 'dart:async';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:multistore_app/core/config/environment.dart';
import 'package:multistore_app/core/network/api_client.dart';
import 'package:multistore_app/core/network/auth_interceptor.dart';
import 'package:multistore_app/core/network/dio_factory.dart';
import 'package:multistore_app/core/network/refresh_coordinator.dart';
import 'package:multistore_app/features/auth/application/session_controller.dart';
import 'package:multistore_app/features/auth/data/auth_api.dart';
import 'package:multistore_app/features/auth/domain/auth_models.dart';

import '../../helpers/fake_http_adapter.dart';

/// C2: refresh concurrency + interceptor behavior over a fake adapter.
/// Counts real refresh API calls; proves single-flight, one retry, no
/// recursion, late-401 handling and failure semantics.
void main() {
  const t1 = AuthTokens(
    accessToken: 'access-1',
    accessTokenExpiresIn: 900,
    refreshToken: '11111111-1111-1111-1111-111111111111',
  );
  const t2 = AuthTokens(
    accessToken: 'access-2',
    accessTokenExpiresIn: 900,
    refreshToken: '22222222-2222-2222-2222-222222222222',
  );
  Map<String, dynamic> body(AuthTokens t) => {
    'accessToken': t.accessToken,
    'accessTokenExpiresIn': t.accessTokenExpiresIn,
    'refreshToken': t.refreshToken,
    'role': t.role.wire,
  };

  late FakeHttpAdapter adapter;
  late Dio dio;
  late AuthSession? session;
  late int refreshApiCalls;
  late List<String> refreshTokensSent;
  late List<AuthTokens> persisted;
  late int cleared;

  String? authOf(int i) {
    final headers = adapter.headersSeen[i];
    for (final e in headers.entries) {
      if (e.key.toLowerCase() == 'authorization') return e.value as String?;
    }
    return null;
  }

  List<Uri> hits(String path) =>
      adapter.requests.where((u) => u.path == path).toList();

  setUp(() {
    adapter = FakeHttpAdapter();
    session = null;
    refreshApiCalls = 0;
    refreshTokensSent = [];
    persisted = [];
    cleared = 0;
    dio = buildDio(const Environment(apiBaseUrl: 'https://api.test'));
    dio.httpClientAdapter = adapter;
    final api = AuthApi(ApiClient(dio));
    final coordinator = RefreshCoordinator(
      refreshCall: (refreshToken) async {
        refreshApiCalls++;
        refreshTokensSent.add(refreshToken);
        return api.refresh(refreshToken: refreshToken);
      },
      onSuccess: (tokens) async {
        persisted.add(tokens);
        session = AuthSession(tokens: tokens);
      },
      onFailure: () async {
        cleared++;
        session = null;
      },
    );
    dio.interceptors.add(
      AuthInterceptor(
        dio: dio,
        apiBaseUrl: 'https://api.test',
        sessionReader: () => session,
        coordinator: coordinator,
      ),
    );
  });

  test('guest request sends no Authorization header', () async {
    adapter.onGet('/data', const FakeResponse(200, {'ok': true}));
    await dio.get<Object?>('/data');
    expect(authOf(0), isNull);
  });

  test('session attaches the Bearer token to same-host requests', () async {
    session = const AuthSession(tokens: t1);
    adapter.onGet('/data', const FakeResponse(200, {'ok': true}));
    await dio.get<Object?>('/data');
    expect(authOf(0), 'Bearer access-1');
  });

  test('excluded auth endpoints never carry Authorization', () async {
    session = const AuthSession(tokens: t1);
    adapter.onPost('/auth/login', const FakeResponse(200, {}));
    await dio.post<Object?>('/auth/login');
    expect(authOf(0), isNull);
  });

  test(
    'single 401: one refresh call, persist before retry, one retry',
    () async {
      session = const AuthSession(tokens: t1);
      adapter.onGet(
        '/data',
        const FakeResponse(401, {'code': 'TOKEN_INVALID'}),
      );
      adapter.onGet('/data', const FakeResponse(200, {'ok': true}));
      adapter.onPost('/auth/refresh', FakeResponse(200, body(t2)));

      final res = await dio.get<Object?>('/data');
      expect(res.statusCode, 200);
      expect(refreshApiCalls, 1);
      expect(refreshTokensSent, [t1.refreshToken]);
      // rotation persisted BEFORE the original request was retried
      expect(persisted.single.accessToken, 'access-2');
      expect(hits('/data').length, 2);
      expect(authOf(2), 'Bearer access-2');
    },
  );

  test('concurrent 401s share exactly one refresh (single-flight)', () async {
    session = const AuthSession(tokens: t1);
    adapter.onGet('/a', const FakeResponse(401, {'code': 'TOKEN_INVALID'}));
    adapter.onGet('/a', const FakeResponse(200, {'ok': 'a'}));
    adapter.onGet('/b', const FakeResponse(401, {'code': 'TOKEN_INVALID'}));
    adapter.onGet('/b', const FakeResponse(200, {'ok': 'b'}));
    adapter.onPost('/auth/refresh', FakeResponse(200, body(t2)));

    final results = await Future.wait([
      dio.get<Object?>('/a'),
      dio.get<Object?>('/b'),
    ]);
    expect(results.map((r) => r.statusCode), [200, 200]);
    expect(refreshApiCalls, 1); // the proof: one refresh API call
    expect(hits('/a').length, 2);
    expect(hits('/b').length, 2);
  });

  test('late 401 after a completed refresh reuses the newest token, no new '
      'refresh', () async {
    session = const AuthSession(tokens: t1);
    final gateA = Completer<void>();
    final gateC = Completer<void>();
    // /a drives a refresh; /c left earlier with the OLD token and its 401
    // lands only after the refresh finished.
    adapter.onGet(
      '/a',
      FakeResponse(401, {'code': 'TOKEN_INVALID'}, gate: gateA.future),
    );
    adapter.onGet('/a', const FakeResponse(200, {'ok': 'a'}));
    adapter.onGet(
      '/c',
      FakeResponse(401, {'code': 'TOKEN_INVALID'}, gate: gateC.future),
    );
    adapter.onGet('/c', const FakeResponse(200, {'ok': 'c'}));
    adapter.onPost('/auth/refresh', FakeResponse(200, body(t2)));

    final cFuture = dio.get<Object?>('/c'); // leaves with access-1
    await pumpEventQueue();
    final aFuture = dio.get<Object?>('/a'); // leaves with access-1
    await pumpEventQueue();
    gateA.complete(); // /a 401s → refresh runs and completes
    await pumpEventQueue();
    await pumpEventQueue();
    expect(refreshApiCalls, 1);
    gateC.complete(); // late 401 for the old-token request
    final resC = await cFuture;
    final resA = await aFuture;
    expect(resA.statusCode, 200);
    expect(resC.statusCode, 200);
    // No second refresh; /c retried with the newest token.
    expect(refreshApiCalls, 1);
    expect(hits('/c').length, 2);
    final cAuthHeaders = [
      for (var i = 0; i < adapter.requests.length; i++)
        if (adapter.requests[i].path == '/c') authOf(i),
    ];
    expect(cAuthHeaders, ['Bearer access-1', 'Bearer access-2']);
  });

  test('refresh failure: session cleared, original 401 surfaces, no retry, '
      'old refresh token never re-sent', () async {
    session = const AuthSession(tokens: t1);
    adapter.onGet('/data', const FakeResponse(401, {'code': 'TOKEN_INVALID'}));
    adapter.onPost(
      '/auth/refresh',
      const FakeResponse(401, {'code': 'TOKEN_INVALID'}),
    );

    await expectLater(
      dio.get<Object?>('/data'),
      throwsA(
        isA<DioException>().having(
          (e) => e.response?.statusCode,
          'status',
          401,
        ),
      ),
    );
    expect(refreshApiCalls, 1);
    expect(cleared, 1);
    expect(session, isNull);
    expect(hits('/data').length, 1); // no retry after failed refresh

    // A later 401 (now as guest) must not attempt another refresh.
    await expectLater(dio.get<Object?>('/data'), throwsA(isA<DioException>()));
    expect(refreshApiCalls, 1);
  });

  test('original request is retried at most once', () async {
    session = const AuthSession(tokens: t1);
    adapter.onGet('/data', const FakeResponse(401, {'code': 'TOKEN_INVALID'}));
    adapter.onGet('/data', const FakeResponse(401, {'code': 'TOKEN_INVALID'}));
    adapter.onPost('/auth/refresh', FakeResponse(200, body(t2)));

    await expectLater(
      dio.get<Object?>('/data'),
      throwsA(
        isA<DioException>().having(
          (e) => e.response?.statusCode,
          'status',
          401,
        ),
      ),
    );
    expect(refreshApiCalls, 1);
    expect(hits('/data').length, 2); // initial + exactly one retry
  });

  test('a multipart upload is retried after a refresh (IP-7 M4)', () async {
    session = const AuthSession(tokens: t1);
    adapter.onPost('/up', const FakeResponse(401, {'code': 'TOKEN_INVALID'}));
    adapter.onPost('/up', const FakeResponse(201, {'id': 'm1'}));
    adapter.onPost('/auth/refresh', FakeResponse(200, body(t2)));

    final out = await ApiClient(dio).postMultipart(
      '/up',
      field: 'file',
      bytes: Uint8List.fromList(List<int>.filled(64, 7)),
      filename: 'product-image.png',
      mimeType: 'image/png',
    );
    expect(out['id'], 'm1');
    expect(refreshApiCalls, 1);
    expect(hits('/up').length, 2);
    expect(authOf(2), 'Bearer access-2');
    // The resent body is a full multipart body, not an empty or reused one.
    expect(adapter.rawBodiesSeen[0].length, adapter.rawBodiesSeen[2].length);
    expect(adapter.rawBodiesSeen[2].length, greaterThan(64));
  });
}
