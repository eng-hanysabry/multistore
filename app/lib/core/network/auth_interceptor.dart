import 'package:dio/dio.dart';
import 'package:multistore_app/core/network/refresh_coordinator.dart';
import 'package:multistore_app/features/auth/application/session_controller.dart';

/// Dio auth interceptor (B6) on the EXISTING shared Dio; no second HTTP
/// client architecture.
///
/// - Guest requests (no session) send no Authorization header.
/// - With a session, the access token is attached to same-host API calls.
/// - Auth endpoints that must not enter the refresh cycle are excluded
///   (login, register, verify, resend, refresh, logout, password reset).
/// - 401 with a session: one single-flight refresh, then the original
///   request is retried ONCE with the newest token. A late 401 whose request
///   used an already-rotated token retries with the newest token WITHOUT a
///   new refresh. Refresh failure clears the session and surfaces the 401;
///   there is no silent guest downgrade and no retry loop.
/// - Tokens are never logged and never sent to a different host.
class AuthInterceptor extends Interceptor {
  AuthInterceptor({
    required this.dio,
    required String apiBaseUrl,
    required this.sessionReader,
    required this.coordinator,
  }) : apiHost = Uri.parse(apiBaseUrl).host;

  final Dio dio;
  final String apiHost;
  final AuthSession? Function() sessionReader;
  final RefreshCoordinator coordinator;

  /// Auth endpoints excluded from token attach and from the refresh cycle.
  /// `/auth/password/change` is NOT excluded: it is the one authenticated
  /// auth route and gets the normal attach + refresh-once behavior.
  static const excludedPaths = <String>{
    '/auth/register',
    '/auth/verify-email',
    '/auth/resend-verification',
    '/auth/login',
    '/auth/refresh',
    '/auth/logout',
    '/auth/password/reset-request',
    '/auth/password/reset-confirm',
  };

  static const _retriedKey = 'multistore.auth_retried';

  bool _isExcluded(RequestOptions options) {
    final path = options.uri.path;
    final base = dio.options.baseUrl;
    final prefix = Uri.parse(base).path;
    final relative = prefix.isNotEmpty && path.startsWith(prefix)
        ? path.substring(prefix.length)
        : path;
    return excludedPaths.contains(relative);
  }

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    final session = sessionReader();
    if (session != null &&
        !_isExcluded(options) &&
        options.uri.host == apiHost) {
      options.headers['Authorization'] = 'Bearer ${session.accessToken}';
    }
    handler.next(options);
  }

  @override
  Future<void> onError(
    DioException err,
    ErrorInterceptorHandler handler,
  ) async {
    final response = err.response;
    final options = err.requestOptions;
    final session = sessionReader();
    if (response?.statusCode != 401 ||
        session == null ||
        _isExcluded(options) ||
        options.extra[_retriedKey] == true ||
        options.uri.host != apiHost) {
      handler.next(err);
      return;
    }

    options.extra[_retriedKey] = true;

    // Late-401 rule (B7): if the session's access token already moved past
    // the one this request used, a refresh finished while it was in flight.
    // Retry with the newest token; do NOT refresh again.
    final used = options.headers['Authorization'];
    final usedToken = used is String && used.startsWith('Bearer ')
        ? used.substring(7)
        : null;
    final latest = sessionReader();
    if (latest != null &&
        usedToken != null &&
        latest.accessToken != usedToken) {
      return _retry(options, latest.accessToken, handler, err);
    }

    final ok = await coordinator.refresh(session.refreshToken);
    if (!ok) {
      // Session cleared by the coordinator's failure handler; surface the
      // original 401. The router sends the user to login (no silent guest
      // downgrade of the request itself).
      handler.next(err);
      return;
    }
    final refreshed = sessionReader();
    if (refreshed == null) {
      handler.next(err);
      return;
    }
    return _retry(options, refreshed.accessToken, handler, err);
  }

  Future<void> _retry(
    RequestOptions options,
    String accessToken,
    ErrorInterceptorHandler handler,
    DioException original,
  ) async {
    try {
      options.headers['Authorization'] = 'Bearer $accessToken';
      // A multipart body can be sent only once: the retry needs a fresh
      // clone, otherwise Dio refuses the finalized FormData.
      final body = options.data;
      if (body is FormData && body.isFinalized) options.data = body.clone();
      final response = await dio.fetch<Object?>(options);
      handler.resolve(response);
    } on DioException catch (e) {
      handler.next(e);
    }
  }
}
