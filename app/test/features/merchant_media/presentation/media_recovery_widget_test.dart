import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:multistore_app/app.dart';
import 'package:multistore_app/core/config/environment.dart';
import 'package:multistore_app/core/network/providers.dart';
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

  Future<void> open(WidgetTester t, String location) async {
    t.view.physicalSize = const Size(800, 2600);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await app.pump(
      t,
      location: location,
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
