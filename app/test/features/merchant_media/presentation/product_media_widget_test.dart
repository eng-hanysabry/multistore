import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:multistore_app/features/merchant_media/merchant_media.dart';
import 'package:multistore_app/l10n/generated/app_localizations.dart';

import '../../../helpers/fake_category_backend.dart';
import '../../../helpers/fake_http_adapter.dart';
import '../../../helpers/fake_media_backend.dart';
import '../../../helpers/fake_product_backend.dart';
import '../../../helpers/merchant_harness.dart';

const _tenants = '/me/merchant/tenants';

class _Rig {
  _Rig() {
    app = MerchantApp();
    products = FakeProductBackend();
    cats = FakeCategoryBackend();
    media = FakeMediaBackend(products);
    app.adapter.handler = (o, b) =>
        media.handle(o, b) ?? products.handle(o, b) ?? cats.handle(o, b);
    app.adapter.onGet(
      _tenants,
      FakeResponse(200, [tenantJson('acme', 'Acme')]),
    );
    pid = products.add('Shoe')['id']! as String;
  }

  late final MerchantApp app;
  late final FakeProductBackend products;
  late final FakeCategoryBackend cats;
  late final FakeMediaBackend media;
  late final String pid;
  final source = FakeImageSource();

  Future<void> open(WidgetTester t, {Locale? locale}) async {
    t.view.physicalSize = const Size(800, 2600);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await app.pump(
      t,
      location: '/m/acme/products/$pid',
      locale: locale,
      overrides: [productImageSourceProvider.overrideWithValue(source)],
    );
  }
}

Future<void> _tap(WidgetTester t, String key) async {
  await t.ensureVisible(find.byKey(Key(key)));
  await t.tap(find.byKey(Key(key)));
  await t.pumpAndSettle();
}

AppLocalizations _l10n(WidgetTester t) =>
    AppLocalizations.of(t.element(find.byKey(const Key('mediaSection'))));

void main() {
  testWidgets('a draft with no image shows the empty state and the hint', (
    t,
  ) async {
    final r = _Rig();
    await r.open(t);
    expect(find.byKey(const Key('mediaSection')), findsOneWidget);
    expect(find.byKey(const Key('mediaEmpty')), findsOneWidget);
    expect(find.byKey(const Key('mediaAdd')), findsOneWidget);
    expect(find.byKey(const Key('productPublishNeedsImage')), findsOneWidget);
  });

  testWidgets('add: pick, preview, upload, then the image is listed', (
    t,
  ) async {
    final r = _Rig();
    r.source.queue.add(PickOutcome.picked(tinyPng));
    await r.open(t);
    await _tap(t, 'mediaAdd');
    expect(find.byKey(const Key('mediaPending')), findsOneWidget);
    expect(find.byKey(const Key('mediaPendingPreview')), findsOneWidget);
    expect(r.media.count('POST'), 0, reason: 'a preview sends nothing');
    await _tap(t, 'mediaUpload');
    expect(r.media.count('POST'), 1);
    expect(find.byKey(const Key('mediaPending')), findsNothing);
    expect(
      find.byKey(Key('mediaItem_${FakeMediaBackend.mediaId(1)}')),
      findsOneWidget,
    );
    expect(find.byKey(const Key('mediaSuccessSnack')), findsOneWidget);
    expect(find.byKey(const Key('productPublishNeedsImage')), findsNothing);
  });

  testWidgets('discard drops the selection without a request', (t) async {
    final r = _Rig();
    r.source.queue.add(PickOutcome.picked(tinyPng));
    await r.open(t);
    await _tap(t, 'mediaAdd');
    await _tap(t, 'mediaDiscard');
    expect(find.byKey(const Key('mediaPending')), findsNothing);
    expect(r.media.count('POST'), 0);
  });

  testWidgets('a too-large file is refused before any request', (t) async {
    final r = _Rig();
    r.source.queue.add(const PickOutcome.tooLarge());
    await r.open(t);
    await _tap(t, 'mediaAdd');
    expect(find.byKey(const Key('mediaIssueSnack')), findsOneWidget);
    expect(find.text(_l10n(t).merchantMediaIssueTooLarge), findsOneWidget);
    expect(find.byKey(const Key('mediaPending')), findsNothing);
  });

  testWidgets('a picker that is unavailable says so', (t) async {
    final r = _Rig();
    r.source.queue.add(const PickOutcome.unavailable());
    await r.open(t);
    await _tap(t, 'mediaAdd');
    expect(find.text(_l10n(t).merchantMediaPickerUnavailable), findsOneWidget);
  });

  testWidgets('a wrong file type (bad bytes) is refused locally', (t) async {
    final r = _Rig();
    r.source.queue.add(PickOutcome.picked(Uint8List.fromList([1, 2, 3, 4])));
    await r.open(t);
    await _tap(t, 'mediaAdd');
    expect(find.text(_l10n(t).merchantMediaIssueUnsupported), findsOneWidget);
    expect(r.media.count('POST'), 0);
  });

  testWidgets('a failed upload keeps the picture and shows the error', (
    t,
  ) async {
    final r = _Rig();
    r.source.queue.add(PickOutcome.picked(tinyPng));
    await r.open(t);
    await _tap(t, 'mediaAdd');
    r.media.failNext((m, p) => m == 'POST', const FakeResponse.offline());
    await _tap(t, 'mediaUpload');
    expect(find.byKey(const Key('mediaActionError')), findsOneWidget);
    expect(find.byKey(const Key('mediaPending')), findsOneWidget);
    expect(find.byKey(const Key('mediaSuccessSnack')), findsNothing);
    // Retrying the same selection works.
    await _tap(t, 'mediaUpload');
    expect(find.byKey(const Key('mediaPending')), findsNothing);
    expect(r.media.rows[r.pid], hasLength(1));
  });

  testWidgets('progress and cancel while the upload runs', (t) async {
    final r = _Rig();
    r.source.queue.add(PickOutcome.picked(tinyPng));
    await r.open(t);
    await _tap(t, 'mediaAdd');
    final gate = Completer<void>();
    r.media.failNext(
      (m, p) => m == 'POST',
      FakeResponse(201, const {}, gate: gate.future),
    );
    await t.ensureVisible(find.byKey(const Key('mediaUpload')));
    await t.tap(find.byKey(const Key('mediaUpload')));
    await t.pump(const Duration(milliseconds: 50));
    expect(find.byKey(const Key('mediaBusyLabel')), findsOneWidget);
    expect(find.byKey(const Key('mediaProgress')), findsOneWidget);
    await t.ensureVisible(find.byKey(const Key('mediaCancel')));
    await t.tap(find.byKey(const Key('mediaCancel')));
    await t.pump(const Duration(milliseconds: 50));
    gate.complete();
    await t.pumpAndSettle();
    expect(find.byKey(const Key('mediaProgress')), findsNothing);
    expect(find.byKey(const Key('mediaSuccessSnack')), findsNothing);
  });

  testWidgets('replace and delete (with confirmation) on a draft', (t) async {
    final r = _Rig();
    final row = r.media.add(r.pid);
    final id = row['id']! as String;
    r.source.queue.add(PickOutcome.picked(fakeJpeg()));
    await r.open(t);
    expect(find.byKey(Key('mediaImage_$id')), findsOneWidget);
    await _tap(t, 'mediaReplace_$id');
    expect(find.byKey(const Key('mediaPending')), findsOneWidget);
    await _tap(t, 'mediaUpload');
    expect(r.media.count('POST', suffix: '/replace'), 1);
    expect(find.byKey(const Key('mediaSuccessSnack')), findsOneWidget);

    await _tap(t, 'mediaDelete_$id');
    expect(find.byKey(const Key('mediaConfirmDelete')), findsOneWidget);
    await _tap(t, 'mediaConfirmCancel');
    expect(r.media.count('DELETE'), 0);
    await _tap(t, 'mediaDelete_$id');
    await _tap(t, 'mediaConfirmDelete');
    expect(r.media.count('DELETE'), 1);
    expect(find.byKey(const Key('mediaEmpty')), findsOneWidget);
  });

  testWidgets('a published product shows the images read-only', (t) async {
    final r = _Rig();
    r.media.add(r.pid);
    r.products.rows.single['status'] = 'PUBLISHED';
    await r.open(t);
    expect(find.byKey(const Key('mediaReadOnly')), findsOneWidget);
    expect(find.byKey(const Key('mediaAdd')), findsNothing);
    expect(
      find.byKey(Key('mediaDelete_${FakeMediaBackend.mediaId(1)}')),
      findsNothing,
    );
  });

  testWidgets('the backend 409 on a published product changes nothing', (
    t,
  ) async {
    final r = _Rig();
    r.source.queue.add(PickOutcome.picked(tinyPng));
    await r.open(t);
    await _tap(t, 'mediaAdd');
    r.products.rows.single['status'] = 'PUBLISHED';
    await _tap(t, 'mediaUpload');
    expect(r.media.rows[r.pid] ?? const [], isEmpty);
    expect(find.byKey(const Key('mediaSuccessSnack')), findsNothing);
    expect(find.text(_l10n(t).merchantMediaErrorPublished), findsWidgets);
  });

  testWidgets('a failed media list can be retried', (t) async {
    final r = _Rig();
    r.media.failNext((m, p) => m == 'GET', const FakeResponse.offline());
    await r.open(t);
    expect(find.byKey(const Key('mediaListError')), findsOneWidget);
    await _tap(t, 'mediaListRetry');
    expect(find.byKey(const Key('mediaEmpty')), findsOneWidget);
  });

  testWidgets('Publish works only after an image exists; backend decides', (
    t,
  ) async {
    final r = _Rig();
    r.source.queue.add(PickOutcome.picked(tinyPng));
    await r.open(t);
    await _tap(t, 'productActionPublish');
    expect(r.products.rows.single['status'], 'DRAFT');
    await _tap(t, 'mediaAdd');
    await _tap(t, 'mediaUpload');
    await _tap(t, 'productActionPublish');
    expect(r.products.rows.single['status'], 'PUBLISHED');
  });

  for (final lang in ['en', 'ar']) {
    testWidgets('renders in $lang with the right direction', (t) async {
      final r = _Rig();
      r.media.add(r.pid);
      await r.open(t, locale: Locale(lang));
      final dir = Directionality.of(
        t.element(find.byKey(const Key('mediaSection'))),
      );
      expect(dir, lang == 'ar' ? TextDirection.rtl : TextDirection.ltr);
      expect(find.text(_l10n(t).merchantMediaTitle), findsOneWidget);
    });
  }
}
