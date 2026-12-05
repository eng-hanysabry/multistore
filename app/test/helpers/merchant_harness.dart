import 'dart:async';

import 'package:flutter/widgets.dart' show Locale, Navigator;
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:multistore_app/core/config/environment.dart';
import 'package:multistore_app/core/network/providers.dart';
import 'package:multistore_app/core/routing/app_router.dart';
import 'package:multistore_app/core/storage/token_storage.dart';
import 'package:multistore_app/features/auth/application/session_controller.dart';

import 'fake_auth_repository.dart';
import 'fake_http_adapter.dart';
import 'fake_token_storage.dart';
import 'test_app.dart';

const merchantRefresh = '33333333-3333-3333-3333-333333333333';

StoredSession storedSession({String? role = 'MERCHANT'}) => StoredSession(
  accessToken: 'm-access',
  accessTokenExpiresIn: 900,
  refreshToken: merchantRefresh,
  role: role,
);

Map<String, Object?> tenantJson(String code, String name) => {
  'tenantCode': code,
  'name': name,
  'status': 'ACTIVE',
};

/// Unit-level wiring: real ApiClient/Dio + session controller over the fake
/// adapter, fake storage and fake auth repository. No external network.
class MerchantHarness {
  MerchantHarness({
    String? role = 'MERCHANT',
    bool seed = true,
    List<Override> overrides = const [],
  }) {
    if (seed) storage.session = storedSession(role: role);
    container = ProviderContainer(
      overrides: [
        environmentProvider.overrideWithValue(
          const Environment(apiBaseUrl: testApiBaseUrl),
        ),
        tokenStorageProvider.overrideWithValue(storage),
        authRepositoryProvider.overrideWithValue(auth),
        ...overrides,
      ],
    );
    container.read(dioProvider).httpClientAdapter = adapter;
  }

  final adapter = FakeHttpAdapter();
  final storage = FakeTokenStorage();
  final auth = FakeAuthRepository();
  late final ProviderContainer container;

  Future<void> settle() async {
    for (var i = 0; i < 30; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 2));
    }
  }

  void start() => container.read(sessionControllerProvider);

  SessionState get session => container.read(sessionControllerProvider);

  /// Number of requests whose path contains [fragment].
  int hits(String fragment) =>
      adapter.requests.where((u) => u.path.contains(fragment)).length;

  void dispose() => container.dispose();
}

/// Widget-level wiring for the whole app at a Merchant route. The storage
/// read is gated so the adapter is installed before restoration runs.
class MerchantApp {
  MerchantApp({String? role = 'MERCHANT', bool seed = true}) {
    if (seed) storage.session = storedSession(role: role);
  }

  final adapter = FakeHttpAdapter();
  final storage = FakeTokenStorage();
  final auth = FakeAuthRepository();
  late ProviderContainer container;

  Future<void> pump(
    WidgetTester tester, {
    String location = '/m',
    Locale? locale,
    bool settle = true,
    List<Override> overrides = const [],
  }) async {
    final gate = Completer<void>();
    storage.readGate = gate.future;
    await tester.pumpWidget(
      buildTestApp(
        initialLocation: location,
        locale: locale,
        tokenStorage: storage,
        authRepo: auth,
        extraOverrides: overrides,
      ),
    );
    container = ProviderScope.containerOf(
      tester.element(find.byType(Navigator).first),
      listen: false,
    );
    container.read(dioProvider).httpClientAdapter = adapter;
    gate.complete();
    if (settle) {
      await tester.pumpAndSettle();
    } else {
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 20));
      }
    }
  }

  int hits(String fragment) =>
      adapter.requests.where((u) => u.path.contains(fragment)).length;

  String get location => container
      .read(routerProvider)
      .routeInformationProvider
      .value
      .uri
      .toString();

  /// IP-7 M8 (F-6): pumps the app with session restoration blocked on a
  /// gate the caller completes. While the returned gate is incomplete the
  /// session is still restoring; completing it lets restoration resolve.
  /// Deterministic: no sleeps, the test owns the exact resolution moment.
  Future<Completer<void>> pumpGated(
    WidgetTester tester, {
    String location = '/m',
    Locale? locale,
    List<Override> overrides = const [],
  }) async {
    final gate = Completer<void>();
    storage.readGate = gate.future;
    await tester.pumpWidget(
      buildTestApp(
        initialLocation: location,
        locale: locale,
        tokenStorage: storage,
        authRepo: auth,
        extraOverrides: overrides,
      ),
    );
    container = ProviderScope.containerOf(
      tester.element(find.byType(Navigator).first),
      listen: false,
    );
    container.read(dioProvider).httpClientAdapter = adapter;
    return gate;
  }
}
