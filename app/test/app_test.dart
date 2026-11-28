import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:multistore_app/app.dart';
import 'package:multistore_app/core/config/environment.dart';
import 'package:multistore_app/core/network/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

Widget _app(Locale locale) => ProviderScope(
  overrides: [
    environmentProvider.overrideWithValue(
      const Environment(apiBaseUrl: 'https://api.test'),
    ),
  ],
  child: App(locale: locale),
);

void main() {
  testWidgets('English LTR shell renders the store entry', (tester) async {
    await tester.pumpWidget(_app(const Locale('en')));
    await tester.pumpAndSettle();
    expect(find.text('Enter a store'), findsOneWidget);
    expect(
      Directionality.of(tester.element(find.text('Enter a store'))),
      TextDirection.ltr,
    );
  });

  testWidgets('Arabic RTL shell renders the store entry', (tester) async {
    await tester.pumpWidget(_app(const Locale('ar')));
    await tester.pumpAndSettle();
    expect(find.text('ادخل متجرًا'), findsOneWidget);
    expect(
      Directionality.of(tester.element(find.text('ادخل متجرًا'))),
      TextDirection.rtl,
    );
  });
}
