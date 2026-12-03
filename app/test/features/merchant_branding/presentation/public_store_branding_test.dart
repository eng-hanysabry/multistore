import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:multistore_app/core/branding/branding_revision.dart';
import 'package:multistore_app/core/network/providers.dart';
import 'package:multistore_app/features/branding/branding.dart';

import '../../../helpers/fake_branding_backend.dart';
import '../../../helpers/fake_http_adapter.dart';
import '../../../helpers/fake_token_storage.dart';
import '../../../helpers/merchant_harness.dart';
import '../../../helpers/test_app.dart';

void main() {
  testWidgets('public store view shows the saved name and colors after a '
      'confirmed save; fallback when no profile; other store untouched', (
    t,
  ) async {
    t.view.physicalSize = const Size(800, 2600);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final backend = FakeBrandingBackend();
    final adapter = FakeHttpAdapter()
      ..handler = backend.handle
      ..onGet(
        '/t/other/store-profile',
        FakeBrandingBackend.error(404, 'NOT_FOUND'),
      );
    await t.pumpWidget(buildTestApp(tokenStorage: FakeTokenStorage()));
    await t.pumpAndSettle();
    final container = ProviderScope.containerOf(
      t.element(find.byType(Navigator).first),
      listen: false,
    );
    container.read(dioProvider).httpClientAdapter = adapter;

    // No profile yet: default title (fallback).
    await t.enterText(find.byType(TextField), 'acme');
    await t.tap(find.byType(FilledButton));
    await t.pumpAndSettle();
    expect(find.text('Store acme'), findsOneWidget);

    // Seed saved branding and bump this store only (what a confirmed
    // Merchant save does).
    backend.setRecord(
      name: 'Saved Tea',
      primary: '#112233',
      secondary: '#AABBCC',
    );
    container.read(brandingRevisionProvider('acme').notifier).bump();
    await t.pumpAndSettle();
    expect(find.text('Saved Tea'), findsOneWidget);
    final profile = await container.read(storeProfileProvider('acme').future);
    expect(profile!.primaryColor, '#112233');
    expect(profile.secondaryColor, '#AABBCC');
    final scheme = Theme.of(t.element(find.text('Saved Tea'))).colorScheme;
    expect(scheme.secondary, const Color(0xFFAABBCC));

    // A bump for another store does not refetch this one.
    final before = adapter.requests
        .where((u) => u.path == '/t/acme/store-profile')
        .length;
    container.read(brandingRevisionProvider('other').notifier).bump();
    await t.pumpAndSettle();
    expect(
      adapter.requests.where((u) => u.path == '/t/acme/store-profile').length,
      before,
    );
  });

  test('each confirmed bump refetches the public profile', () async {
    final backend = FakeBrandingBackend()..setRecord(name: 'Old');
    final h = MerchantHarness(seed: false);
    addTearDown(h.dispose);
    h.adapter.handler = backend.handle;
    final c = h.container;
    final sub = c.listen(storeProfileProvider('acme'), (_, _) {});
    addTearDown(sub.close);
    Future<String> name() async =>
        (await c.read(storeProfileProvider('acme').future))!.displayName;
    expect(await name(), 'Old');
    backend.setRecord(name: 'New');
    expect(await name(), 'Old', reason: 'cached until a save bumps it');
    c.read(brandingRevisionProvider('acme').notifier).bump();
    await h.settle();
    expect(await name(), 'New');
  });
}
