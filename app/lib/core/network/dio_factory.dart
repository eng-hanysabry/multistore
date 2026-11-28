import 'package:dio/dio.dart';
import 'package:multistore_app/core/config/environment.dart';

/// Builds the shared Dio instance (M0A). The base URL comes from
/// `API_BASE_URL` exactly as configured, including any path prefix it carries:
/// request paths are joined onto it, so a base of `https://host/api` plus
/// `/t/x/categories` calls `https://host/api/t/x/categories`.
///
/// No URLs or domains are hardcoded. No interceptors are installed: there is
/// nothing to log safely at this layer, guest requests need no Bearer token,
/// and the auth interceptor is M2 work.
Dio buildDio(Environment environment) {
  return Dio(
    BaseOptions(
      baseUrl: environment.apiBaseUrl,
      connectTimeout: const Duration(seconds: 10),
      sendTimeout: const Duration(seconds: 10),
      receiveTimeout: const Duration(seconds: 15),
      responseType: ResponseType.json,
      headers: const {'Accept': 'application/json'},
    ),
  );
}

/// Resolves an `imageUrl` from a Public Product response against the API base
/// URL (M1F). The server sends a relative D3 path such as
/// `/t/{tenantCode}/products/{id}/media/{mediaId}/image` that is relative to
/// the API root *including* any path prefix in `API_BASE_URL`, so resolution
/// must keep the base path (plain `Uri.resolve` would drop it for
/// leading-slash paths). String concatenation is not used; everything goes
/// through [Uri] parsing.
///
/// An absolute URL is accepted only when its scheme and host match the API
/// origin (no credentials are ever attached to a different host). Returns null
/// when the value cannot be resolved into an allowed absolute URL.
Uri? resolveImageUrl(Uri base, String imageUrl) {
  final image = Uri.tryParse(imageUrl);
  if (image == null || imageUrl.isEmpty) return null;
  if (image.hasScheme) {
    final sameOrigin = image.scheme == base.scheme && image.host == base.host;
    return sameOrigin ? image : null;
  }
  final basePath = base.path.endsWith('/')
      ? base.path.substring(0, base.path.length - 1)
      : base.path;
  final imagePath = image.path.startsWith('/') ? image.path : '/${image.path}';
  return base.replace(
    path: '$basePath$imagePath',
    query: image.hasQuery ? image.query : null,
  );
}
