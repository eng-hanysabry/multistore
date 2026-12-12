import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:multistore_app/core/config/environment.dart';
import 'package:multistore_app/core/network/providers.dart';
import 'package:multistore_app/features/profile/application/app_locale_controller.dart';
import 'package:multistore_app/features/profile/application/profile_providers.dart';
import 'package:multistore_app/features/profile/domain/profile_models.dart';
import 'package:multistore_app/features/profile/presentation/screens/profile_screen.dart';
import 'package:multistore_app/l10n/generated/app_localizations.dart';

import '../../../helpers/fake_profile.dart';
import '../../../helpers/fake_token_storage.dart';

/// The real screen under a MaterialApp whose language comes from
/// [appLocaleProvider], exactly like the app shell does.
Widget harness({
  required FakeProfileRepository repo,
  required FakeRecordStorage storage,
}) {
  return ProviderScope(
    overrides: [
      environmentProvider.overrideWithValue(
        const Environment(apiBaseUrl: 'https://api.test'),
      ),
      tokenStorageProvider.overrideWithValue(FakeTokenStorage()),
      recordStorageProvider.overrideWithValue(storage),
      profileRepositoryProvider.overrideWithValue(repo),
    ],
    child: Consumer(
      builder: (context, ref, _) => MaterialApp(
        locale: ref.watch(appLocaleProvider),
        localizationsDelegates: [
          AppLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        home: const ProfileScreen(),
      ),
    ),
  );
}

TextDirection directionOf(WidgetTester tester) =>
    Directionality.of(tester.element(find.byType(ProfileScreen)));

String textOf(WidgetTester tester, Key key) =>
    tester.widget<Text>(find.byKey(key)).data!;

void main() {
  late FakeProfileRepository repo;
  late FakeRecordStorage storage;

  setUp(() {
    repo = FakeProfileRepository();
    storage = FakeRecordStorage();
  });

  testWidgets('shows the loaded email and display name', (tester) async {
    await tester.pumpWidget(harness(repo: repo, storage: storage));
    await tester.pumpAndSettle();

    expect(
      textOf(tester, const Key('profileEmailText')),
      'customer@example.com',
    );
    expect(
      tester
          .widget<TextField>(find.byKey(const Key('profileNameField')))
          .controller!
          .text,
      'Asmaa',
    );
    expect(repo.loadCalls, 1);
  });

  testWidgets('saves a trimmed display name', (tester) async {
    await tester.pumpWidget(harness(repo: repo, storage: storage));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const Key('profileNameField')),
      '  Asmaa E.  ',
    );
    await tester.tap(find.byKey(const Key('profileSaveButton')));
    await tester.pumpAndSettle();

    expect(repo.savedNames, ['Asmaa E.']);
    expect(find.byKey(const Key('profileSavedText')), findsOneWidget);
    expect(find.byKey(const Key('profileErrorText')), findsNothing);
  });

  testWidgets('clears the display name with the clear action', (tester) async {
    await tester.pumpWidget(harness(repo: repo, storage: storage));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('profileClearButton')));
    await tester.pumpAndSettle();

    expect(repo.savedNames, [null]);
    expect(
      tester
          .widget<TextField>(find.byKey(const Key('profileNameField')))
          .controller!
          .text,
      '',
    );
  });

  testWidgets('an empty field is a validation message, never a silent clear', (
    tester,
  ) async {
    await tester.pumpWidget(harness(repo: repo, storage: storage));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('profileNameField')), '   ');
    await tester.tap(find.byKey(const Key('profileSaveButton')));
    await tester.pumpAndSettle();

    expect(repo.savedNames, isEmpty);
    expect(find.byKey(const Key('profileErrorText')), findsOneWidget);
  });

  testWidgets('shows the validation, auth, rate-limit and network messages', (
    tester,
  ) async {
    final expected = <ProfileFailureKind, String>{
      ProfileFailureKind.validation: 'Enter a name of 80 characters or fewer.',
      ProfileFailureKind.unauthenticated: 'Your session ended. Sign in again.',
      ProfileFailureKind.rateLimited:
          'Too many attempts. Wait a moment and try again.',
      ProfileFailureKind.connection:
          'Could not reach the server. Check your connection and try again.',
      ProfileFailureKind.unexpected: 'Something went wrong. Try again.',
    };
    for (final entry in expected.entries) {
      repo = FakeProfileRepository()..saveFailure = ProfileFailure(entry.key);
      await tester.pumpWidget(harness(repo: repo, storage: storage));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('profileSaveButton')));
      await tester.pumpAndSettle();
      expect(
        textOf(tester, const Key('profileErrorText')),
        entry.value,
        reason: '${entry.key}',
      );
    }
  });

  testWidgets('a failed load shows an error and retry reloads', (tester) async {
    repo = FakeProfileRepository()
      ..loadFailure = const ProfileFailure(ProfileFailureKind.connection);
    await tester.pumpWidget(harness(repo: repo, storage: storage));
    await tester.pumpAndSettle();

    expect(find.text('Retry'), findsOneWidget);

    repo.loadFailure = null;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();

    expect(
      textOf(tester, const Key('profileEmailText')),
      'customer@example.com',
    );
    expect(repo.loadCalls, 2);
  });

  testWidgets(
    'switching to Arabic flips the layout RTL and persists the choice',
    (tester) async {
      await tester.pumpWidget(harness(repo: repo, storage: storage));
      await tester.pumpAndSettle();
      expect(directionOf(tester), TextDirection.ltr);
      expect(storage.values[appLocaleStorageKey], 'en');

      await tester.tap(find.byKey(const Key('profileLanguageAr')));
      await tester.pumpAndSettle();

      expect(repo.savedLocales, [ProfileLocale.ar]);
      expect(storage.values[appLocaleStorageKey], 'ar');
      expect(directionOf(tester), TextDirection.rtl);
      expect(find.text('الملف الشخصي'), findsOneWidget);

      await tester.tap(find.byKey(const Key('profileLanguageEn')));
      await tester.pumpAndSettle();

      expect(repo.savedLocales, [ProfileLocale.ar, ProfileLocale.en]);
      expect(storage.values[appLocaleStorageKey], 'en');
      expect(directionOf(tester), TextDirection.ltr);
    },
  );

  testWidgets('a stored Arabic language is applied at start-up', (
    tester,
  ) async {
    storage.values[appLocaleStorageKey] = 'ar';
    repo = FakeProfileRepository(
      profile: const Profile(
        email: 'customer@example.com',
        displayName: null,
        locale: ProfileLocale.ar,
      ),
    );
    await tester.pumpWidget(harness(repo: repo, storage: storage));
    await tester.pumpAndSettle();

    expect(directionOf(tester), TextDirection.rtl);
    expect(find.text('الملف الشخصي'), findsOneWidget);
  });

  testWidgets('a rejected language change leaves the language unchanged', (
    tester,
  ) async {
    await tester.pumpWidget(harness(repo: repo, storage: storage));
    await tester.pumpAndSettle();

    repo.saveFailure = const ProfileFailure(ProfileFailureKind.unauthenticated);
    await tester.tap(find.byKey(const Key('profileLanguageAr')));
    await tester.pumpAndSettle();

    expect(directionOf(tester), TextDirection.ltr);
    expect(storage.values[appLocaleStorageKey], 'en');
    expect(find.byKey(const Key('profileErrorText')), findsOneWidget);
  });
}
