import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:multistore_app/core/config/environment.dart';
import 'package:multistore_app/core/error/app_error.dart';
import 'package:multistore_app/core/network/api_client.dart';
import 'package:multistore_app/core/network/auth_interceptor.dart';
import 'package:multistore_app/core/network/dio_factory.dart';
import 'package:multistore_app/core/network/refresh_coordinator.dart';
import 'package:multistore_app/core/storage/record_storage.dart';
import 'package:multistore_app/core/storage/secure_record_storage.dart';
import 'package:multistore_app/core/storage/secure_token_storage.dart';
import 'package:multistore_app/core/storage/token_storage.dart';
import 'package:multistore_app/features/auth/application/session_controller.dart';
import 'package:multistore_app/features/auth/domain/auth_models.dart';
import 'package:multistore_app/features/auth/data/auth_api.dart';
import 'package:multistore_app/features/auth/data/auth_repository_impl.dart';
import 'package:multistore_app/features/auth/domain/auth_repository.dart';

/// Build-time configuration. Overridden in tests; validated in `main`.
final Provider<Environment> environmentProvider = Provider<Environment>(
  (ref) => Environment.fromDefines(),
);

/// Secure token storage (M0E abstraction; M2 single-record implementation).
final Provider<TokenStorage> tokenStorageProvider = Provider<TokenStorage>(
  (ref) => SecureTokenStorage(),
);

/// Small non-secret records that must survive a restart (IP-7 M4). Tests
/// override it with an in-memory fake.
final Provider<RecordStorage> recordStorageProvider = Provider<RecordStorage>(
  (ref) => SecureRecordStorage(),
);

/// Single shared Dio, closed when the provider scope dies. The auth
/// interceptor (M2, B6) attaches tokens only when a session exists and only
/// to the configured API host; its provider reads are lazy closures so there
/// is no dio → interceptor → session → api → dio construction cycle.
final Provider<Dio> dioProvider = Provider<Dio>((ref) {
  final environment = ref.watch(environmentProvider);
  final dio = buildDio(environment);
  // The coordinator is built here, not as its own provider: its refresh
  // call goes through THIS dio (one HTTP client architecture, B6) and the
  // session callbacks only ever run at request time, never during provider
  // initialization, so the provider graph stays acyclic.
  final coordinator = RefreshCoordinator(
    refreshCall: (refreshToken) async {
      final response = await dio.post<Map<String, dynamic>>(
        '/auth/refresh',
        data: {'refreshToken': refreshToken},
      );
      final data = response.data;
      final tokens = data == null ? null : AuthTokens.tryParse(data);
      if (tokens == null) throw const InvalidDataError();
      return tokens;
    },
    onSuccess: (tokens) =>
        ref.read(sessionControllerProvider.notifier).sessionRotated(tokens),
    onFailure: () =>
        ref.read(sessionControllerProvider.notifier).sessionRevoked(),
  );
  dio.interceptors.add(
    AuthInterceptor(
      dio: dio,
      apiBaseUrl: environment.apiBaseUrl,
      sessionReader: () => ref.read(sessionControllerProvider).session,
      coordinator: coordinator,
    ),
  );
  ref.onDispose(dio.close);
  return dio;
});

final Provider<ApiClient> apiClientProvider = Provider<ApiClient>(
  (ref) => ApiClient(ref.watch(dioProvider)),
);

final Provider<AuthApi> authApiProvider = Provider<AuthApi>(
  (ref) => AuthApi(ref.watch(apiClientProvider)),
);

final Provider<AuthRepository> authRepositoryProvider =
    Provider<AuthRepository>(
      (ref) => AuthRepositoryImpl(ref.watch(authApiProvider)),
    );

/// Session lifecycle (B5/B12). Restore runs once at startup without any
/// refresh; rotation and revocation are driven by the refresh coordinator.
/// Dependencies are read from providers at call time (runtime-only edges).
final NotifierProvider<SessionController, SessionState>
sessionControllerProvider = NotifierProvider<SessionController, SessionState>(
  SessionController.new,
);
