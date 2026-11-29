import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:multistore_app/app.dart';
import 'package:multistore_app/core/config/environment.dart';
import 'package:multistore_app/core/network/providers.dart';
import 'package:multistore_app/core/routing/app_router.dart';
import 'package:multistore_app/features/auth/application/session_controller.dart';
import 'package:multistore_app/features/catalog/presentation/catalog_providers.dart';

import 'fake_auth_repository.dart';
import 'fake_catalog_repository.dart';
import 'fake_token_storage.dart';

const testApiBaseUrl = 'https://api.test';

/// Full app wired for widget tests: in-memory repository, fixed base URL,
/// router at [initialLocation].
Widget buildTestApp({
  FakeCatalogRepository? repo,
  Locale? locale,
  String initialLocation = '/',
  String apiBaseUrl = testApiBaseUrl,
  FakeAuthRepository? authRepo,
  FakeTokenStorage? tokenStorage,
  List<Override> extraOverrides = const [],
}) {
  // Mirrors the production routerProvider: re-runs the guard when the
  // session changes (startup restore, login, logout, revocation).
  final guardRefresh = ValueNotifier<int>(0);
  SessionState Function()? sessionReader;
  return ProviderScope(
    overrides: [
      environmentProvider.overrideWithValue(
        Environment(apiBaseUrl: apiBaseUrl),
      ),
      if (repo != null) catalogRepositoryProvider.overrideWithValue(repo),
      if (authRepo != null) authRepositoryProvider.overrideWithValue(authRepo),
      // Default to the fake: the real SecureTokenStorage's plugin call never
      // completes in widget tests, which hangs any screen with a spinner.
      tokenStorageProvider.overrideWithValue(
        tokenStorage ?? FakeTokenStorage(),
      ),
      routerProvider.overrideWithValue(
        GoRouter(
          initialLocation: initialLocation,
          routes: buildAppRoutes(),
          errorBuilder: appRouteErrorBuilder,
          refreshListenable: guardRefresh,
          redirect: (context, state) => appRouteRedirect(
            sessionReader?.call() ?? const SessionState.restoring(),
            state,
          ),
        ),
      ),
      ...extraOverrides,
    ],
    child: Consumer(
      builder: (context, ref, _) {
        sessionReader = () => ref.read(sessionControllerProvider);
        ref.listen(sessionControllerProvider, (_, _) => guardRefresh.value++);
        return App(locale: locale);
      },
    ),
  );
}
