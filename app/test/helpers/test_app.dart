import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:multistore_app/app.dart';
import 'package:multistore_app/core/config/environment.dart';
import 'package:multistore_app/core/network/providers.dart';
import 'package:multistore_app/core/routing/app_router.dart';
import 'package:multistore_app/features/catalog/presentation/catalog_providers.dart';

import 'fake_catalog_repository.dart';

const testApiBaseUrl = 'https://api.test';

/// Full app wired for widget tests: in-memory repository, fixed base URL,
/// router at [initialLocation].
Widget buildTestApp({
  FakeCatalogRepository? repo,
  Locale? locale,
  String initialLocation = '/',
  String apiBaseUrl = testApiBaseUrl,
  List<Override> extraOverrides = const [],
}) {
  return ProviderScope(
    overrides: [
      environmentProvider.overrideWithValue(
        Environment(apiBaseUrl: apiBaseUrl),
      ),
      if (repo != null) catalogRepositoryProvider.overrideWithValue(repo),
      routerProvider.overrideWithValue(
        GoRouter(
          initialLocation: initialLocation,
          routes: buildAppRoutes(),
          errorBuilder: appRouteErrorBuilder,
        ),
      ),
      ...extraOverrides,
    ],
    child: App(locale: locale),
  );
}
