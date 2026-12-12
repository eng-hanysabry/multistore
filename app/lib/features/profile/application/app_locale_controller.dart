import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:multistore_app/core/network/providers.dart';
import 'package:multistore_app/features/profile/domain/profile_models.dart';

/// Storage key of the chosen app language (non-secret, survives a restart;
/// the same [RecordStorage] mechanism the app already uses for small records).
const appLocaleStorageKey = 'app.locale';

/// The app language the shell is built with (C8). Restored from storage at
/// startup; null means "follow the device", which is the pre-C8 behaviour.
/// A change is applied in memory first and persisted second, so a storage
/// failure never leaves the UI on a language it is not really using.
class AppLocaleController extends Notifier<Locale?> {
  /// Set once the user picks a language, so the startup restore can never
  /// overwrite a choice made while it was still reading storage.
  bool _chosen = false;

  @override
  Locale? build() {
    Future<void>.microtask(_restore);
    return null;
  }

  Future<void> _restore() async {
    String? stored;
    try {
      stored = await ref.read(recordStorageProvider).read(appLocaleStorageKey);
    } catch (_) {
      // Unreadable storage must not stop the app from starting: the device
      // language is used, exactly as when nothing was ever stored.
      stored = null;
    }
    if (!ref.mounted || _chosen) return;
    final locale = ProfileLocale.tryParse(stored);
    if (locale != null) state = Locale(locale.wire);
  }

  /// Applies [locale] to the running app and persists it. A null [locale]
  /// goes back to the device language.
  Future<void> apply(ProfileLocale? locale) async {
    _chosen = true;
    final previous = state;
    state = locale == null ? null : Locale(locale.wire);
    try {
      final storage = ref.read(recordStorageProvider);
      if (locale == null) {
        await storage.delete(appLocaleStorageKey);
      } else {
        await storage.write(appLocaleStorageKey, locale.wire);
      }
    } catch (_) {
      // The choice is not persisted: put the UI back on the language it was
      // really showing before, so screen and storage never disagree.
      if (ref.mounted) state = previous;
    }
  }
}

final NotifierProvider<AppLocaleController, Locale?> appLocaleProvider =
    NotifierProvider<AppLocaleController, Locale?>(AppLocaleController.new);
