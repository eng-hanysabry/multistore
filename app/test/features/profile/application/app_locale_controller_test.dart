import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:multistore_app/core/network/providers.dart';
import 'package:multistore_app/features/profile/application/app_locale_controller.dart';
import 'package:multistore_app/features/profile/domain/profile_models.dart';

import '../../../helpers/fake_profile.dart';

void main() {
  ProviderContainer containerWith(FakeRecordStorage storage) {
    final container = ProviderContainer(
      overrides: [recordStorageProvider.overrideWithValue(storage)],
    );
    addTearDown(container.dispose);
    return container;
  }

  test('starts with no override and restores a stored language', () async {
    final storage = FakeRecordStorage()
      ..values[appLocaleStorageKey] = ProfileLocale.ar.wire;
    final container = containerWith(storage);
    expect(container.read(appLocaleProvider), isNull);
    await Future<void>.delayed(Duration.zero);
    expect(container.read(appLocaleProvider), const Locale('ar'));
  });

  test('ignores an unsupported stored value and an unreadable store', () async {
    final bad = FakeRecordStorage()..values[appLocaleStorageKey] = 'fr';
    final badContainer = containerWith(bad);
    badContainer.read(appLocaleProvider);
    await Future<void>.delayed(Duration.zero);
    expect(badContainer.read(appLocaleProvider), isNull);

    final broken = FakeRecordStorage()..failReads = true;
    final brokenContainer = containerWith(broken);
    brokenContainer.read(appLocaleProvider);
    await Future<void>.delayed(Duration.zero);
    expect(brokenContainer.read(appLocaleProvider), isNull);
  });

  test('apply persists the choice and clears it on null', () async {
    final storage = FakeRecordStorage();
    final container = containerWith(storage);
    final notifier = container.read(appLocaleProvider.notifier);

    await notifier.apply(ProfileLocale.ar);
    expect(container.read(appLocaleProvider), const Locale('ar'));
    expect(storage.values[appLocaleStorageKey], 'ar');

    await notifier.apply(null);
    expect(container.read(appLocaleProvider), isNull);
    expect(storage.values.containsKey(appLocaleStorageKey), isFalse);
  });

  test('a failed write leaves the language it was showing', () async {
    final storage = FakeRecordStorage()..failWrites = true;
    final container = containerWith(storage);
    await container.read(appLocaleProvider.notifier).apply(ProfileLocale.ar);
    expect(container.read(appLocaleProvider), isNull);
  });
}
