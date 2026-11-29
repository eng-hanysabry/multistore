import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:multistore_app/core/network/providers.dart';
import 'package:multistore_app/features/branding/branding.dart';

import '../../helpers/fake_http_adapter.dart';
import '../../helpers/fake_token_storage.dart';
import '../../helpers/test_app.dart';

/// M4 integration journeys (C, D) over a Fake Dio adapter with the REAL api
/// client, repository and router. No external network.
void main() {
  const profileBody = {
    'displayName': 'Tea Shop',
    'primaryColor': '#112233',
    'secondaryColor': '#AABBCC',
    'logoUrl': '/t/s1/branding/logo',
    'contactDetails': {
      'phone': '+201012345678',
      'whatsapp': '+201098765432',
      'email': 'shop@example.com',
    },
  };

  late FakeHttpAdapter adapter;
  late FakeTokenStorage storage;

  setUp(() {
    adapter = FakeHttpAdapter();
    storage = FakeTokenStorage();
  });

  testWidgets('Journey C: branding applies; 404 keeps default; tenant switch '
      'shows no previous branding', (tester) async {
    adapter.onGet('/t/s1/store-profile', const FakeResponse(200, profileBody));
    adapter.onGet(
      '/t/s2/store-profile',
      const FakeResponse(404, {'code': 'NOT_FOUND', 'message': 'x'}),
    );

    await tester.pumpWidget(buildTestApp(tokenStorage: storage));
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(
      tester.element(find.byType(Navigator).first),
      listen: false,
    );
    container.read(dioProvider).httpClientAdapter = adapter;

    // 1-3. Tenant with branding: name, theme and logo applied.
    await tester.enterText(find.byType(TextField), 's1');
    await tester.tap(find.byType(FilledButton));
    await tester.pumpAndSettle();
    expect(find.text('Tea Shop'), findsOneWidget);
    expect(find.byKey(const Key('storeLogo')), findsOneWidget);

    // 6-7. Switch to a tenant without branding: default UI, no leak.
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 's2');
    await tester.tap(find.byType(FilledButton));
    await tester.pumpAndSettle();
    expect(find.text('Store s2'), findsOneWidget);
    expect(find.text('Tea Shop'), findsNothing);
    expect(find.byKey(const Key('storeLogo')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Journey C (failure path): a profile network error keeps the '
      'default theme without crashing', (tester) async {
    adapter.onGet('/t/s1/store-profile', const FakeResponse(500, {}));

    await tester.pumpWidget(buildTestApp(tokenStorage: storage));
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(
      tester.element(find.byType(Navigator).first),
      listen: false,
    );
    container.read(dioProvider).httpClientAdapter = adapter;

    await tester.enterText(find.byType(TextField), 's1');
    await tester.tap(find.byType(FilledButton));
    await tester.pumpAndSettle();
    expect(find.text('Store s1'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Journey D: contact store opens channels on the device; the '
      'backend never sends anything', (tester) async {
    adapter.onGet('/t/s1/store-profile', const FakeResponse(200, profileBody));
    final opened = <Uri>[];

    await tester.pumpWidget(
      buildTestApp(
        tokenStorage: storage,
        extraOverrides: [
          contactLauncherProvider.overrideWithValue(_RecordingLauncher(opened)),
        ],
      ),
    );
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(
      tester.element(find.byType(Navigator).first),
      listen: false,
    );
    container.read(dioProvider).httpClientAdapter = adapter;

    // 1-2. Open the store, then Contact Store: only published channels show.
    await tester.enterText(find.byType(TextField), 's1');
    await tester.tap(find.byType(FilledButton));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('contactStoreNavTile')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('contactChannel_phone')), findsOneWidget);
    expect(find.byKey(const Key('contactChannel_whatsapp')), findsOneWidget);
    expect(find.byKey(const Key('contactChannel_email')), findsOneWidget);

    // 3. Each channel opens on the device with the validated link.
    await tester.tap(find.byKey(const Key('contactChannel_phone')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('contactChannel_whatsapp')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('contactChannel_email')));
    await tester.pumpAndSettle();
    expect(opened.map((u) => u.toString()).toList(), [
      'tel:+201012345678',
      'https://wa.me/201098765432',
      'mailto:shop@example.com',
    ]);

    // 4. The backend never sent a message or call: every request was a GET.
    expect(adapter.methods.toSet(), {'GET'});
  });
}

class _RecordingLauncher implements ContactLauncher {
  _RecordingLauncher(this.opened);

  final List<Uri> opened;

  @override
  Future<bool> open(Uri uri) async {
    opened.add(uri);
    return true;
  }
}
