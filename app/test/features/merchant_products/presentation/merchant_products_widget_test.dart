import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:multistore_app/core/routing/app_router.dart';
import 'package:multistore_app/design_system/components/state_views.dart';
import 'package:multistore_app/features/merchant_products/domain/product_failure.dart';
import 'package:multistore_app/features/merchant_products/presentation/product_texts.dart';
import 'package:multistore_app/l10n/generated/app_localizations.dart';

import '../../../helpers/fake_category_backend.dart';
import '../../../helpers/fake_http_adapter.dart';
import '../../../helpers/fake_media_backend.dart';
import '../../../helpers/fake_product_backend.dart';
import '../../../helpers/merchant_harness.dart';

const _tenants = '/me/merchant/tenants';

void tall(WidgetTester t) {
  t.view.physicalSize = const Size(800, 2600);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
}

class _Rig {
  _Rig({String? role = 'MERCHANT'}) {
    app = MerchantApp(role: role);
    backend = FakeProductBackend();
    cats = FakeCategoryBackend();
    media = FakeMediaBackend(backend);
    app.adapter.handler = (o, b) =>
        media.handle(o, b) ?? backend.handle(o, b) ?? cats.handle(o, b);
    app.adapter.onGet(
      _tenants,
      FakeResponse(200, [tenantJson('acme', 'Acme')]),
    );
  }

  late final MerchantApp app;
  late final FakeProductBackend backend;
  late final FakeCategoryBackend cats;
  late final FakeMediaBackend media;

  Future<void> open(
    WidgetTester t,
    String location, {
    Locale? locale,
    bool settle = true,
  }) async {
    tall(t);
    await app.pump(t, location: location, locale: locale, settle: settle);
  }
}

Future<void> _tap(WidgetTester t, String key) async {
  await t.tap(find.byKey(Key(key)));
  await t.pumpAndSettle();
}

void main() {
  for (final lang in ['en', 'ar']) {
    final locale = Locale(lang);
    final rtl = lang == 'ar';
    testWidgets('direction follows the locale ($lang)', (t) async {
      final r = _Rig();
      r.backend.add('Shoe');
      await r.open(t, '/m/acme/products', locale: locale);
      final dir = Directionality.of(t.element(find.byType(Scaffold).first));
      expect(dir, rtl ? TextDirection.rtl : TextDirection.ltr);
      expect(find.byKey(const Key('productsList')), findsOneWidget);
    });
  }

  group('shell and routes', () {
    testWidgets('Products tile opens the list for the right tenant', (t) async {
      final r = _Rig();
      await r.open(t, '/m/acme');
      await _tap(t, 'merchantTile_products');
      expect(r.app.location, '/m/acme/products');
      expect(find.byKey(const Key('productsEmpty')), findsOneWidget);
      expect(r.backend.seen.single.path, '/t/acme/merchant/products');
    });
    testWidgets('/new is the create form, never a product id', (t) async {
      final r = _Rig();
      await r.open(t, '/m/acme/products/new');
      expect(find.byKey(const Key('productNameField')), findsOneWidget);
      expect(
        r.backend.seen.where((s) => s.method == 'GET'),
        isEmpty,
        reason: '"new" is not fetched as a product id',
      );
    });
    testWidgets('/:id opens details', (t) async {
      final r = _Rig();
      final row = r.backend.add('Shoe');
      await r.open(t, '/m/acme/products/${row['id']}');
      expect(find.byKey(const Key('productDetailName')), findsOneWidget);
    });
  });

  group('list', () {
    testWidgets('loading then cards with status badges', (t) async {
      final r = _Rig();
      final gate = Completer<void>();
      r.backend.failNextMethod(
        'GET',
        FakeResponse(200, const [], gate: gate.future),
      );
      await r.open(t, '/m/acme/products', settle: false);
      expect(find.byType(CircularProgressIndicator), findsWidgets);
      gate.complete();
      await t.pumpAndSettle();
      expect(find.byKey(const Key('productsEmpty')), findsOneWidget);
    });
    testWidgets('cards show name, price and status', (t) async {
      final r = _Rig();
      final a = r.backend.add(
        'Shoe',
        priceAmount: '10.500',
        priceCurrency: 'EGP',
      );
      final b = r.backend.add('Hat', status: 'PUBLISHED');
      await r.open(t, '/m/acme/products');
      expect(find.textContaining('Shoe'), findsOneWidget);
      expect(find.textContaining('10.500 EGP'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(Key('productStatus_${a['id']}')),
          matching: find.text('Draft'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(Key('productStatus_${b['id']}')),
          matching: find.text('Published'),
        ),
        findsOneWidget,
      );
    });
    testWidgets('error then retry', (t) async {
      final r = _Rig();
      r.backend.add('Shoe');
      r.backend.failNextMethod('GET', const FakeResponse(500, {'x': 1}));
      await r.open(t, '/m/acme/products');
      expect(find.byKey(const Key('productsError')), findsOneWidget);
      await t.tap(find.text('Retry'));
      await t.pumpAndSettle();
      expect(find.byKey(const Key('productsList')), findsOneWidget);
    });
    testWidgets('local search and status filter, no extra request', (t) async {
      final r = _Rig();
      r.backend.add('Red Shoe');
      r.backend.add('Blue Hat', status: 'PUBLISHED');
      await r.open(t, '/m/acme/products');
      await t.enterText(find.byKey(const Key('productsSearchField')), 'shoe');
      await t.pumpAndSettle();
      expect(find.textContaining('Red Shoe'), findsOneWidget);
      expect(find.textContaining('Blue Hat'), findsNothing);
      await t.enterText(find.byKey(const Key('productsSearchField')), 'zzz');
      await t.pumpAndSettle();
      expect(find.byKey(const Key('productsNoMatches')), findsOneWidget);
      await t.enterText(find.byKey(const Key('productsSearchField')), '');
      await _tap(t, 'productsFilter_published');
      expect(find.textContaining('Blue Hat'), findsOneWidget);
      expect(find.textContaining('Red Shoe'), findsNothing);
      await _tap(t, 'productsFilter_draft');
      expect(find.textContaining('Red Shoe'), findsOneWidget);
      expect(r.backend.count('GET'), 1);
    });
    testWidgets('pull to refresh reloads', (t) async {
      final r = _Rig();
      r.backend.add('Shoe');
      await r.open(t, '/m/acme/products');
      expect(find.textContaining('Shoe'), findsOneWidget);
      // The tall test surface needs a long pull: RefreshIndicator arms only
      // after a drag of ~1/6 of the viewport height.
      await t.drag(find.byKey(const Key('productsList')), const Offset(0, 800));
      await t.pump();
      await t.pumpAndSettle();
      expect(r.backend.count('GET'), 2);
    });
    testWidgets('switching store shows only the other store data', (t) async {
      final r = _Rig();
      final beta = FakeProductBackend(tenantCode: 'beta');
      beta.add('Beta item');
      r.backend.add('Acme item');
      r.app.adapter.handler = (o, b) =>
          r.backend.handle(o, b) ?? beta.handle(o, b);
      r.app.adapter.routes.remove(_tenants);
      r.app.adapter.onGet(
        _tenants,
        FakeResponse(200, [
          tenantJson('acme', 'Acme'),
          tenantJson('beta', 'Beta'),
        ]),
      );
      await r.open(t, '/m/acme/products');
      expect(find.textContaining('Acme item'), findsOneWidget);
      r.app.container.read(routerProvider).go('/m/beta/products');
      await t.pumpAndSettle();
      expect(find.textContaining('Beta item'), findsOneWidget);
      expect(find.textContaining('Acme item'), findsNothing);
    });
  });

  group('details and lifecycle actions', () {
    testWidgets('DRAFT offers edit, delete, publish; not unpublish', (t) async {
      final r = _Rig();
      final row = r.backend.add('Shoe', description: 'Nice');
      await r.open(t, '/m/acme/products/${row['id']}');
      expect(find.byKey(const Key('productActionEdit')), findsOneWidget);
      expect(find.byKey(const Key('productActionDelete')), findsOneWidget);
      expect(find.byKey(const Key('productActionPublish')), findsOneWidget);
      expect(find.byKey(const Key('productActionUnpublish')), findsNothing);
      expect(find.textContaining('Nice'), findsOneWidget);
    });
    testWidgets('PUBLISHED offers unpublish only', (t) async {
      final r = _Rig();
      final row = r.backend.add('Shoe', status: 'PUBLISHED');
      await r.open(t, '/m/acme/products/${row['id']}');
      expect(find.byKey(const Key('productActionUnpublish')), findsOneWidget);
      for (final k in ['Edit', 'Delete', 'Publish']) {
        expect(find.byKey(Key('productAction$k')), findsNothing);
      }
    });
    testWidgets('category name is shown from the categories list', (t) async {
      final r = _Rig();
      final c = r.cats.add('Footwear', status: 'PUBLISHED');
      r.backend.categoryStatuses[c['id']! as String] = 'PUBLISHED';
      final row = r.backend.add('Shoe', categoryId: c['id']! as String);
      await r.open(t, '/m/acme/products/${row['id']}');
      expect(find.textContaining('Footwear'), findsOneWidget);
    });
    testWidgets('publish success updates status from the response', (t) async {
      final r = _Rig();
      final row = r.backend.add('Shoe');
      r.backend.images[row['id']! as String] = 1;
      await r.open(t, '/m/acme/products/${row['id']}');
      await _tap(t, 'productActionPublish');
      expect(find.text('Product published.'), findsOneWidget);
      expect(find.byKey(const Key('productActionUnpublish')), findsOneWidget);
    });
    for (final lang in ['en', 'ar']) {
      testWidgets(
        'IMAGE_REQUIRED shows the exact message and stays DRAFT ($lang)',
        (t) async {
          final r = _Rig();
          final row = r.backend.add('Shoe');
          await r.open(
            t,
            '/m/acme/products/${row['id']}',
            locale: Locale(lang),
          );
          await _tap(t, 'productActionPublish');
          final expected = lang == 'en'
              ? 'Add at least one active image to this product before publishing.'
              : 'أضف صورة واحدة نشطة على الأقل للمنتج قبل النشر.';
          expect(find.text(expected), findsOneWidget);
          expect(find.byKey(const Key('productActionPublish')), findsOneWidget);
          expect(find.byKey(const Key('productActionUnpublish')), findsNothing);
        },
      );
    }
    testWidgets('CATEGORY_NOT_PUBLISHED has its own message', (t) async {
      final r = _Rig();
      final c = r.cats.add('Footwear');
      r.backend.categoryStatuses[c['id']! as String] = 'DRAFT';
      final row = r.backend.add('Shoe', categoryId: c['id']! as String);
      r.backend.images[row['id']! as String] = 1;
      await r.open(t, '/m/acme/products/${row['id']}');
      await _tap(t, 'productActionPublish');
      expect(find.textContaining("category is not published"), findsOneWidget);
      expect(
        find.textContaining('Add at least one active image'),
        findsNothing,
      );
    });
    testWidgets('unpublish asks for confirmation, cancel sends nothing', (
      t,
    ) async {
      final r = _Rig();
      final row = r.backend.add('Shoe', status: 'PUBLISHED');
      await r.open(t, '/m/acme/products/${row['id']}');
      await _tap(t, 'productActionUnpublish');
      await _tap(t, 'productConfirmCancel');
      expect(r.backend.count('POST'), 0);
      await _tap(t, 'productActionUnpublish');
      await _tap(t, 'productConfirmUnpublish');
      expect(find.text('Product unpublished.'), findsOneWidget);
      expect(find.byKey(const Key('productActionPublish')), findsOneWidget);
    });
    testWidgets('delete asks for confirmation then returns to the list', (
      t,
    ) async {
      final r = _Rig();
      final row = r.backend.add('Shoe');
      await r.open(t, '/m/acme/products/${row['id']}');
      await _tap(t, 'productActionDelete');
      await _tap(t, 'productConfirmCancel');
      expect(r.backend.count('DELETE'), 0);
      await _tap(t, 'productActionDelete');
      await _tap(t, 'productConfirmDelete');
      expect(r.app.location, '/m/acme/products');
      expect(r.backend.rows, isEmpty);
    });
    testWidgets('delete blocked by media: message, no success, stays', (
      t,
    ) async {
      final r = _Rig();
      final row = r.backend.add('Shoe');
      r.backend.withMedia.add(row['id']! as String);
      await r.open(t, '/m/acme/products/${row['id']}');
      await _tap(t, 'productActionDelete');
      await _tap(t, 'productConfirmDelete');
      expect(
        find.text('This product has media and cannot be deleted.'),
        findsOneWidget,
      );
      expect(find.text('Product deleted.'), findsNothing);
      expect(find.byKey(const Key('productDetailName')), findsOneWidget);
    });
    testWidgets(
      'product not found shows an error with retry, not a revocation',
      (t) async {
        final r = _Rig();
        await r.open(t, '/m/acme/products/${FakeProductBackend.uuid(77)}');
        expect(find.byKey(const Key('productDetailsError')), findsOneWidget);
        expect(r.app.location, isNot(contains('/m/stores')));
      },
    );
  });

  group('create form', () {
    testWidgets('validation shows every localized issue before any request', (
      t,
    ) async {
      final r = _Rig();
      await r.open(t, '/m/acme/products/new');
      await t.enterText(find.byKey(const Key('productPriceField')), '1.2345');
      await _tap(t, 'productSubmitButton');
      expect(find.text('Enter a product name.'), findsOneWidget);
      expect(
        find.text('The price can have at most 3 decimal places.'),
        findsOneWidget,
      );
      expect(r.backend.count('POST'), 0);
    });
    testWidgets('price without currency and currency without price', (t) async {
      final r = _Rig();
      await r.open(t, '/m/acme/products/new');
      await t.enterText(find.byKey(const Key('productNameField')), 'Shoe');
      await t.enterText(find.byKey(const Key('productPriceField')), '10');
      await _tap(t, 'productSubmitButton');
      expect(find.text('Enter a currency for this price.'), findsOneWidget);
      await t.enterText(find.byKey(const Key('productPriceField')), '');
      await _tap(t, 'productCurrencyChip_USD');
      await _tap(t, 'productSubmitButton');
      expect(
        find.textContaining('Enter a price for this currency'),
        findsOneWidget,
      );
      expect(r.backend.count('POST'), 0);
    });
    testWidgets(
      'currency input is uppercased and limited to 3; chips fill it',
      (t) async {
        final r = _Rig();
        await r.open(t, '/m/acme/products/new');
        await t.enterText(
          find.byKey(const Key('productCurrencyField')),
          'egpx',
        );
        await t.pump();
        expect(find.text('EGP'), findsWidgets);
        for (final c in ['EGP', 'SAR', 'AED', 'USD']) {
          expect(find.byKey(Key('productCurrencyChip_$c')), findsOneWidget);
        }
        await _tap(t, 'productCurrencyChip_SAR');
        expect(find.text('SAR'), findsWidgets);
      },
    );
    testWidgets('create success sends a number price, opens details', (
      t,
    ) async {
      final r = _Rig();
      await r.open(t, '/m/acme/products/new');
      await t.enterText(find.byKey(const Key('productNameField')), 'Shoe');
      await t.enterText(find.byKey(const Key('productPriceField')), '10.125');
      await t.enterText(find.byKey(const Key('productCurrencyField')), 'egp');
      await _tap(t, 'productSubmitButton');
      final post = r.backend.seen.firstWhere((s) => s.method == 'POST');
      expect(post.body, {
        'name': 'Shoe',
        'priceAmount': 10.125,
        'priceCurrency': 'EGP',
      });
      expect(post.key, isNotNull);
      expect(r.app.location, startsWith('/m/acme/products/'));
      expect(r.app.location, isNot(endsWith('/new')));
      expect(find.byKey(const Key('productDetailName')), findsOneWidget);
    });
    testWidgets('failure keeps every entered value and shows the reason', (
      t,
    ) async {
      final r = _Rig();
      await r.open(t, '/m/acme/products/new');
      await t.enterText(find.byKey(const Key('productNameField')), 'Shoe');
      await t.enterText(
        find.byKey(const Key('productDescriptionField')),
        'Nice shoe',
      );
      await t.enterText(find.byKey(const Key('productPriceField')), '5');
      await _tap(t, 'productCurrencyChip_EGP');
      r.backend.failNextMethod('POST', const FakeResponse.offline());
      await _tap(t, 'productSubmitButton');
      expect(find.byKey(const Key('productFormFailure')), findsOneWidget);
      expect(find.text('Shoe'), findsOneWidget);
      expect(find.text('Nice shoe'), findsOneWidget);
      expect(find.text('5'), findsOneWidget);
      expect(find.text('Product created as a draft.'), findsNothing);
      expect(r.app.location, '/m/acme/products/new');
      // Retry with the same key.
      await _tap(t, 'productSubmitButton');
      final keys = r.backend.seen
          .where((s) => s.method == 'POST')
          .map((s) => s.key)
          .toList();
      expect(keys[0], keys[1]);
    });
    testWidgets('duplicate tap while submitting sends one request', (t) async {
      final r = _Rig();
      await r.open(t, '/m/acme/products/new');
      await t.enterText(find.byKey(const Key('productNameField')), 'Shoe');
      final gate = Completer<void>();
      r.backend.failNextMethod(
        'POST',
        FakeResponse(500, const {'x': 1}, gate: gate.future),
      );
      await t.tap(find.byKey(const Key('productSubmitButton')));
      await t.pump(const Duration(milliseconds: 20));
      await t.tap(
        find.byKey(const Key('productSubmitButton')),
        warnIfMissed: false,
      );
      await t.pump(const Duration(milliseconds: 20));
      gate.complete();
      await t.pumpAndSettle();
      expect(r.backend.count('POST'), 1);
    });
    testWidgets('categories: list the store categories, none by default', (
      t,
    ) async {
      final r = _Rig();
      final pub = r.cats.add('Footwear', status: 'PUBLISHED');
      r.cats.add('Hats');
      r.backend.categoryStatuses[pub['id']! as String] = 'PUBLISHED';
      await r.open(t, '/m/acme/products/new');
      await t.tap(find.byKey(const Key('productCategoryField')));
      await t.pumpAndSettle();
      expect(find.text('No category'), findsWidgets);
      expect(find.textContaining('Footwear'), findsWidgets);
      expect(find.textContaining('(draft)'), findsWidgets);
    });
  });

  group('edit form', () {
    testWidgets('edit sends only the changed field', (t) async {
      final r = _Rig();
      final row = r.backend.add('Shoe', description: 'Nice');
      await r.open(t, '/m/acme/products/${row['id']}');
      await _tap(t, 'productActionEdit');
      await t.enterText(find.byKey(const Key('productNameField')), 'Boot');
      await _tap(t, 'productSubmitButton');
      final patch = r.backend.seen.firstWhere((s) => s.method == 'PATCH');
      expect(patch.body, {'name': 'Boot'});
      expect(find.text('Product updated.'), findsOneWidget);
      expect(find.byKey(const Key('productDetailName')), findsOneWidget);
      expect(find.textContaining('Boot'), findsOneWidget);
    });
    testWidgets('emptying a value is blocked with an explanation', (t) async {
      final r = _Rig();
      final row = r.backend.add('Shoe', description: 'Nice');
      await r.open(t, '/m/acme/products/${row['id']}');
      await _tap(t, 'productActionEdit');
      await t.enterText(find.byKey(const Key('productDescriptionField')), '');
      await _tap(t, 'productSubmitButton');
      expect(
        find.textContaining('Clearing this field is not available yet'),
        findsOneWidget,
      );
      expect(r.backend.count('PATCH'), 0);
    });
    testWidgets('no change shows a notice and sends nothing', (t) async {
      final r = _Rig();
      final row = r.backend.add('Shoe');
      await r.open(t, '/m/acme/products/${row['id']}');
      await _tap(t, 'productActionEdit');
      await _tap(t, 'productSubmitButton');
      expect(find.byKey(const Key('productFormNoChanges')), findsOneWidget);
      expect(r.backend.count('PATCH'), 0);
    });
  });

  group('source has no hardcoded UI strings', () {
    test('presentation widgets use only localized text', () {
      final dir = Directory('lib/features/merchant_products/presentation');
      final literal = RegExp(
        r'''(Text\(\s*|labelText:\s*|hintText:\s*|tooltip:\s*|title:\s*|label:\s*)(['"])(?!\2)''',
      );
      for (final f in dir.listSync().whereType<File>()) {
        expect(literal.hasMatch(f.readAsStringSync()), isFalse, reason: f.path);
      }
    });
    test('ARB files have the same product keys', () {
      final en = File('lib/l10n/app_en.arb').readAsStringSync();
      final ar = File('lib/l10n/app_ar.arb').readAsStringSync();
      final key = RegExp(r'"(@?merchantProduct[A-Za-z]+)":');
      final enKeys = key.allMatches(en).map((m) => m.group(1)).toSet();
      final arKeys = key.allMatches(ar).map((m) => m.group(1)).toSet();
      expect(enKeys.length, greaterThan(60));
      expect(arKeys, enKeys);
    });
  });

  group('guards and navigation', () {
    testWidgets('customer session: access denied, no products call', (t) async {
      final r = _Rig(role: 'CUSTOMER');
      await r.open(t, '/m/acme/products');
      expect(find.byKey(const Key('merchantAccessDenied')), findsOneWidget);
      expect(r.backend.seen, isEmpty);
    });
    testWidgets('store not listed: unavailable, no products call', (t) async {
      final r = _Rig();
      r.app.adapter.routes.remove(_tenants);
      r.app.adapter.onGet(
        _tenants,
        FakeResponse(200, [tenantJson('other', 'Other')]),
      );
      await r.open(t, '/m/acme/products');
      expect(find.byKey(const Key('merchantStoreNotFound')), findsOneWidget);
      expect(r.backend.seen, isEmpty);
    });
    testWidgets('store list error shows the error view', (t) async {
      final r = _Rig();
      r.app.adapter.routes.remove(_tenants);
      r.app.adapter.onGet(_tenants, const FakeResponse(500, {'x': 1}));
      await r.open(t, '/m/acme/products');
      expect(find.byType(ErrorView), findsOneWidget);
      expect(r.backend.seen, isEmpty);
    });
    testWidgets('products 403 with the store gone revokes and navigates', (
      t,
    ) async {
      final r = _Rig();
      r.backend.add('Shoe');
      await r.open(t, '/m/acme/products');
      expect(find.textContaining('Shoe'), findsOneWidget);
      // A direct 403 revokes even while the tenant list still shows the
      // store (F-1): the reload confirms nothing, the 403 decides.
      r.app.adapter.onGet(
        _tenants,
        FakeResponse(200, [tenantJson('acme', 'Acme')]),
      );
      r.backend.failNextMethod(
        'GET',
        FakeProductBackend.error(403, 'FORBIDDEN'),
      );
      await t.drag(find.byKey(const Key('productsList')), const Offset(0, 800));
      await t.pump();
      await t.pumpAndSettle();
      expect(r.app.location, '/m/stores?access=revoked');
      expect(find.textContaining('Shoe'), findsNothing);
    });
    testWidgets('create button opens the form', (t) async {
      final r = _Rig();
      r.backend.add('Shoe');
      await r.open(t, '/m/acme/products');
      await _tap(t, 'productCreateButton');
      expect(r.app.location, '/m/acme/products/new');
    });
    testWidgets('card opens details and back returns to the list', (t) async {
      final r = _Rig();
      final row = r.backend.add('Shoe');
      await r.open(t, '/m/acme/products');
      await _tap(t, 'productTile_${row['id']}');
      expect(r.app.location, '/m/acme/products/${row['id']}');
      await t.tap(find.byType(BackButton));
      await t.pumpAndSettle();
      expect(r.app.location, '/m/acme/products');
    });
    testWidgets('create back returns to the list', (t) async {
      final r = _Rig();
      await r.open(t, '/m/acme/products/new');
      await t.tap(find.byType(BackButton));
      await t.pumpAndSettle();
      expect(r.app.location, '/m/acme/products');
    });
    testWidgets('create 403 with the store gone revokes', (t) async {
      final r = _Rig();
      await r.open(t, '/m/acme/products/new');
      await t.enterText(find.byKey(const Key('productNameField')), 'Shoe');
      r.app.adapter.onGet(
        _tenants,
        FakeResponse(200, [tenantJson('acme', 'Acme')]),
      );
      r.backend.failNextMethod(
        'POST',
        FakeProductBackend.error(403, 'FORBIDDEN'),
      );
      await _tap(t, 'productSubmitButton');
      expect(r.app.location, '/m/stores?access=revoked');
    });
    testWidgets('edit 403 with the store gone pops the form', (t) async {
      final r = _Rig();
      final row = r.backend.add('Shoe');
      await r.open(t, '/m/acme/products/${row['id']}');
      await _tap(t, 'productActionEdit');
      expect(find.byKey(const Key('productNameField')), findsOneWidget);
      await t.enterText(find.byKey(const Key('productNameField')), 'Shoe v2');
      r.app.adapter.onGet(
        _tenants,
        FakeResponse(200, [tenantJson('acme', 'Acme')]),
      );
      r.backend.failNextMethod(
        'PATCH',
        FakeProductBackend.error(403, 'FORBIDDEN'),
      );
      await _tap(t, 'productSubmitButton');
      expect(find.byKey(const Key('productNameField')), findsNothing);
    });
    testWidgets('publish shows progress while the request runs', (t) async {
      final r = _Rig();
      final row = r.backend.add('Shoe');
      r.backend.images[row['id']! as String] = 1;
      await r.open(t, '/m/acme/products/${row['id']}');
      final gate = Completer<void>();
      final published = Map<String, Object?>.of(row)
        ..['status'] = 'PUBLISHED'
        ..['publishedAt'] = '2026-12-01T00:00:00.000Z';
      r.backend.failNextMethod(
        'POST',
        FakeResponse(200, published, gate: gate.future),
      );
      await t.tap(find.byKey(const Key('productActionPublish')));
      await t.pump();
      await t.pump();
      expect(find.byType(LinearProgressIndicator), findsOneWidget);
      gate.complete();
      await t.pumpAndSettle();
      expect(find.byKey(const Key('productActionUnpublish')), findsOneWidget);
    });
    test('idempotency conflict has its own localized text', () {
      final en = lookupAppLocalizations(const Locale('en'));
      final ar = lookupAppLocalizations(const Locale('ar'));
      const f = ProductFailure(ProductFailureKind.idempotencyConflict);
      expect(
        productFailureText(en, f),
        en.merchantProductErrorIdempotencyConflict,
      );
      expect(
        productFailureText(ar, f),
        ar.merchantProductErrorIdempotencyConflict,
      );
    });
  });
}
