import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:multistore_app/app.dart';
import 'package:multistore_app/core/config/environment.dart';
import 'package:multistore_app/core/network/providers.dart';
import 'package:multistore_app/core/routing/app_router.dart';
import 'package:multistore_app/features/merchant_access/merchant_access.dart';
import 'package:multistore_app/features/merchant_shell/merchant_shell.dart';
import 'package:multistore_app/features/merchant_media/merchant_media.dart';
import 'package:multistore_app/l10n/generated/app_localizations.dart';

import '../../../helpers/fake_http_adapter.dart';
import '../../../helpers/fake_media_backend.dart';
import '../../../helpers/fake_product_backend.dart';
import '../../../helpers/merchant_harness.dart';

const _tenants = '/me/merchant/tenants';

/// Snackbars last 4-10 s: step frames instead of settling them away.
Future<void> _show(WidgetTester t) async {
  for (var i = 0; i < 6; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

class _Rig {
  _Rig() {
    app = MerchantApp();
    products = FakeProductBackend();
    media = FakeMediaBackend(products);
    app.adapter.handler = (o, b) => media.handle(o, b) ?? products.handle(o, b);
    app.adapter.onGet(
      _tenants,
      FakeResponse(200, [tenantJson('acme', 'Acme')]),
    );
    pid = products.add('Shoe')['id']! as String;
    source.supportsRecovery = true;
  }

  late final MerchantApp app;
  late final FakeProductBackend products;
  late final FakeMediaBackend media;
  late final String pid;
  final source = FakeImageSource();
  final storage = FakeRecordStorage();

  Future<void> open(
    WidgetTester t,
    String location, {
    bool settle = true,
  }) async {
    t.view.physicalSize = const Size(800, 2600);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await app.pump(
      t,
      location: location,
      settle: settle,
      overrides: [
        productImageSourceProvider.overrideWithValue(source),
        recordStorageProvider.overrideWithValue(storage),
      ],
    );
  }

  /// What Android leaves behind: the context record and the plugin's file.
  /// The App's own startup hook then recovers it (that is the real path).
  void arm({String? tenant, PickOutcome? outcome}) {
    storage.values[pickContextKey] = PickContext(
      tenantCode: tenant ?? 'acme',
      productId: pid,
      startedAt: DateTime.now(),
    ).encode();
    source.recoveryQueue.add(outcome ?? PickOutcome.picked(tinyPng));
  }
}

void main() {
  testWidgets('the shell tells the user once and "Open" reaches the product '
      'with the image waiting as pending', (t) async {
    final r = _Rig();
    r.arm();
    await r.open(t, '/m/acme');
    await _show(t);
    expect(find.byKey(const Key('mediaRecoveredSnack')), findsOneWidget);
    expect(r.media.count('POST'), 0, reason: 'nothing is uploaded');
    await t.tap(find.text('Open product'));
    await t.pumpAndSettle();
    expect(r.app.location, '/m/acme/products/${r.pid}');
    expect(find.byKey(const Key('mediaPending')), findsOneWidget);
    expect(find.byKey(const Key('mediaPendingPreview')), findsOneWidget);
    expect(r.media.count('POST'), 0, reason: 'the user still presses Upload');
    await t.tap(find.byKey(const Key('mediaUpload')));
    await t.pumpAndSettle();
    expect(r.media.count('POST'), 1);
  });

  testWidgets('real startup order: start at /, recovery finishes before the '
      'shell exists, then /m/acme shows the notice exactly once', (t) async {
    final r = _Rig();
    r.arm();
    await r.open(t, '/', settle: false);
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 50));
    }
    // Session restored (Merchant) and recovery finished BEFORE any shell.
    expect(r.app.container.read(sessionControllerProvider).isMerchant, isTrue);
    final before = r.app.container.read(lostPickRecoveryProvider);
    expect(before.pick, isNotNull);
    expect(before.noticePending, isTrue, reason: 'nobody has told the user');
    expect(find.byType(MerchantShellScreen), findsNothing);
    expect(find.byKey(const Key('mediaRecoveredSnack')), findsNothing);

    r.app.container.read(routerProvider).go('/m/acme');
    await _show(t);
    expect(find.byType(MerchantShellScreen), findsOneWidget);
    expect(find.byKey(const Key('mediaRecoveredSnack')), findsOneWidget);
    expect(find.byType(SnackBar), findsOneWidget);
    expect(
      r.app.container.read(lostPickRecoveryProvider).noticePending,
      isFalse,
    );
    expect(r.app.location, '/m/acme', reason: 'no automatic navigation');
    expect(r.media.count('POST'), 0);

    // Rebuilds and provider updates do not add a second notice.
    await t.runAsync(
      () => r.app.container.read(merchantTenantsProvider.notifier).refresh(),
    );
    for (var i = 0; i < 5; i++) {
      await t.pump(const Duration(milliseconds: 200));
    }
    expect(find.byType(SnackBar), findsOneWidget);

    await t.tap(find.text('Open product'));
    await t.pumpAndSettle();
    expect(r.app.location, '/m/acme/products/${r.pid}');
    expect(find.byKey(const Key('mediaPending')), findsOneWidget);
    expect(find.byKey(const Key('mediaPendingPreview')), findsOneWidget);
    expect(
      r.media.count('POST'),
      0,
      reason: 'no upload until Upload is pressed',
    );
    await t.tap(find.byKey(const Key('mediaUpload')));
    await t.pumpAndSettle();
    expect(r.media.count('POST'), 1);
  });

  testWidgets('a Guest start at / never holds the recovered image', (t) async {
    final r = _Rig();
    r.app.storage.session = null;
    r.arm();
    await r.open(t, '/', settle: false);
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 50));
    }
    expect(r.app.container.read(sessionControllerProvider).isMerchant, isFalse);
    final s = r.app.container.read(lostPickRecoveryProvider);
    expect(s.pick, isNull);
    expect(s.noticePending, isFalse);
    expect(r.storage.values, isEmpty);
  });

  testWidgets('an unusable recovered file shows the failure notice', (t) async {
    final r = _Rig();
    r.arm(outcome: const PickOutcome.tooLarge());
    await r.open(t, '/m/acme');
    await _show(t);
    expect(find.byKey(const Key('mediaRecoveryFailedSnack')), findsOneWidget);
    expect(find.byKey(const Key('mediaRecoveredSnack')), findsNothing);
  });

  testWidgets(
    'a pick of a store this user does not have is dropped with the generic failure notice',
    (t) async {
      final r = _Rig();
      r.arm(tenant: 'other');
      await r.open(t, '/m/acme');
      await _show(t);
      expect(find.byKey(const Key('mediaRecoveredSnack')), findsNothing);
      expect(find.byKey(const Key('mediaRecoveryFailedSnack')), findsOneWidget);
      expect(r.app.container.read(lostPickRecoveryProvider).pick, isNull);
      expect(r.media.count('POST'), 0);
    },
  );

  testWidgets('App starts the recovery exactly once at startup', (t) async {
    final source = FakeImageSource()..supportsRecovery = true;
    final storage = FakeRecordStorage();
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          environmentProvider.overrideWithValue(
            const Environment(apiBaseUrl: 'https://api.test'),
          ),
          productImageSourceProvider.overrideWithValue(source),
          recordStorageProvider.overrideWithValue(storage),
        ],
        child: const App(locale: Locale('en')),
      ),
    );
    await t.pumpAndSettle();
    expect(source.recoveryCalls, 1);
    await t.pump(const Duration(seconds: 1));
    expect(source.recoveryCalls, 1);
  });

  testWidgets('notice strings exist in both languages', (t) async {
    for (final l in AppLocalizations.supportedLocales) {
      final s = await AppLocalizations.delegate.load(l);
      expect(s.merchantMediaRecoveredNotice, isNotEmpty);
      expect(s.merchantMediaRecoveredOpen, isNotEmpty);
      expect(s.merchantMediaRecoveryFailed, isNotEmpty);
    }
  });
}
