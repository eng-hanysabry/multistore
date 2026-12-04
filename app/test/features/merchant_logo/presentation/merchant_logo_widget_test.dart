import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:multistore_app/features/merchant_media/merchant_media.dart';

import '../../../helpers/fake_branding_backend.dart';
import '../../../helpers/fake_http_adapter.dart';
import '../../../helpers/fake_logo_backend.dart';
import '../../../helpers/fake_media_backend.dart';
import '../../../helpers/merchant_harness.dart';

const _tenants = '/me/merchant/tenants';
const _route = '/m/acme/branding';

class _Rig {
  _Rig() {
    app = MerchantApp();
    branding = FakeBrandingBackend();
    logo = FakeLogoBackend(branding);
    app.adapter.handler = (o, b) => logo.handle(o, b) ?? branding.handle(o, b);
    app.adapter.onGet(
      _tenants,
      FakeResponse(200, [tenantJson('acme', 'Acme')]),
    );
  }

  late final MerchantApp app;
  late final FakeBrandingBackend branding;
  late final FakeLogoBackend logo;
  final source = FakeImageSource();

  Future<void> open(WidgetTester t, {Locale? locale}) async {
    t.view.physicalSize = const Size(800, 3200);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await app.pump(
      t,
      location: _route,
      locale: locale,
      overrides: [productImageSourceProvider.overrideWithValue(source)],
    );
  }

  Future<void> taps(WidgetTester t, Key key) async {
    await t.ensureVisible(find.byKey(key));
    await t.tap(find.byKey(key));
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 20));
    }
  }
}

void main() {
  for (final lang in ['en', 'ar']) {
    final locale = Locale(lang);
    final isAr = lang == 'ar';

    testWidgets('[$lang] no record: the logo section asks to save branding '
        'first and offers no pick', (t) async {
      final r = _Rig();
      await r.open(t, locale: locale);
      expect(find.byKey(const Key('logoNeedsBranding')), findsOneWidget);
      expect(find.byKey(const Key('logoPick')), findsNothing);
      expect(find.text(isAr ? 'شعار المتجر' : 'Store logo'), findsOneWidget);
    });

    testWidgets('[$lang] record without logo: empty state with an Add button', (
      t,
    ) async {
      final r = _Rig();
      r.branding.setRecord();
      await r.open(t, locale: locale);
      expect(find.byKey(const Key('logoEmpty')), findsOneWidget);
      expect(find.byKey(const Key('logoPick')), findsOneWidget);
      expect(find.text(isAr ? 'إضافة شعار' : 'Add logo'), findsOneWidget);
    });

    testWidgets('[$lang] record with logo: the current logo is shown with a '
        'Remove action', (t) async {
      final r = _Rig();
      r.branding.setRecord(logo: FakeLogoBackend.logoId(9));
      await r.open(t, locale: locale);
      expect(find.byKey(const Key('logoImage')), findsOneWidget);
      expect(find.byKey(const Key('logoRemove')), findsOneWidget);
      expect(r.logo.bytesRequests, isNotEmpty);
    });
  }

  testWidgets('pick, preview, upload: success only after the 201', (t) async {
    final r = _Rig();
    r.branding.setRecord();
    await r.open(t);
    r.source.queue.add(PickOutcome.picked(tinyPng));
    await r.taps(t, const Key('logoPick'));
    expect(find.byKey(const Key('logoPendingPreview')), findsOneWidget);
    expect(r.logo.count('POST'), 0, reason: 'picking never uploads');
    await r.taps(t, const Key('logoUpload'));
    expect(r.logo.count('POST'), 1);
    expect(find.byKey(const Key('logoSuccessSnack')), findsOneWidget);
    expect(find.text('Logo uploaded.'), findsOneWidget);
    // The branding record now carries the logo and the section shows it.
    expect(r.branding.record?['logoMediaId'], FakeLogoBackend.logoId(1));
    expect(find.byKey(const Key('logoImage')), findsOneWidget);
  });

  testWidgets('a refused file type is reported and nothing is sent', (t) async {
    final r = _Rig();
    r.branding.setRecord();
    await r.open(t);
    r.source.queue.add(PickOutcome.picked(_badType));
    await r.taps(t, const Key('logoPick'));
    expect(find.byKey(const Key('logoIssueSnack')), findsOneWidget);
    expect(find.byKey(const Key('logoPending')), findsNothing);
    expect(r.logo.count('POST'), 0);
  });

  testWidgets('upload failure: error shown, selection kept, retry works', (
    t,
  ) async {
    final r = _Rig();
    r.branding.setRecord();
    await r.open(t);
    r.source.queue.add(PickOutcome.picked(tinyPng));
    await r.taps(t, const Key('logoPick'));
    r.logo.failNext(
      (m, p) => m == 'POST',
      FakeLogoBackend.error(500, 'STORAGE_FAILURE'),
    );
    await r.taps(t, const Key('logoUpload'));
    expect(find.byKey(const Key('logoActionError')), findsOneWidget);
    expect(find.byKey(const Key('logoSuccessSnack')), findsNothing);
    expect(find.byKey(const Key('logoPending')), findsOneWidget);
    // The retry button is the same Upload button (label: Retry).
    await r.taps(t, const Key('logoUpload'));
    expect(find.byKey(const Key('logoSuccessSnack')), findsOneWidget);
  });

  testWidgets('remove: confirm dialog, then the empty state returns', (
    t,
  ) async {
    final r = _Rig();
    r.branding.setRecord(logo: FakeLogoBackend.logoId(9));
    await r.open(t);
    expect(find.byKey(const Key('logoImage')), findsOneWidget);
    await r.taps(t, const Key('logoRemove'));
    expect(find.byKey(const Key('logoRemoveConfirm')), findsOneWidget);
    await r.taps(t, const Key('logoRemoveConfirm'));
    expect(r.logo.count('DELETE'), 1);
    expect(find.byKey(const Key('logoSuccessSnack')), findsOneWidget);
    expect(find.byKey(const Key('logoEmpty')), findsOneWidget);
    expect(r.branding.record?['logoMediaId'], isNull);
  });

  testWidgets('remove can be cancelled in the dialog (nothing sent)', (
    t,
  ) async {
    final r = _Rig();
    r.branding.setRecord(logo: FakeLogoBackend.logoId(9));
    await r.open(t);
    await r.taps(t, const Key('logoRemove'));
    await r.taps(t, const Key('logoRemoveCancel'));
    expect(r.logo.count('DELETE'), 0);
    expect(find.byKey(const Key('logoImage')), findsOneWidget);
  });
}

/// Bytes that sniff to no supported image type.
final _badType = Uint8List.fromList(const [1, 2, 3, 4, 5, 6, 7, 8]);
