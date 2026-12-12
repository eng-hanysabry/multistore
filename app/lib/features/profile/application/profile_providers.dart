import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:multistore_app/core/network/providers.dart';
import 'package:multistore_app/features/profile/application/app_locale_controller.dart';
import 'package:multistore_app/features/profile/data/profile_api.dart';
import 'package:multistore_app/features/profile/data/profile_repository_impl.dart';
import 'package:multistore_app/features/profile/domain/profile_models.dart';

final Provider<ProfileRepository> profileRepositoryProvider =
    Provider<ProfileRepository>(
      (ref) => ProfileRepositoryImpl(ProfileApi(ref.watch(apiClientProvider))),
    );

enum ProfileStatus { loading, ready, failed }

/// The profile screen's state. [profile] survives a failed save so the form
/// keeps showing the last known values; [failure] is only set when loading
/// itself failed.
class ProfileState {
  const ProfileState._({
    required this.status,
    required this.profile,
    required this.failure,
    required this.saving,
  });

  const ProfileState.loading()
    : this._(
        status: ProfileStatus.loading,
        profile: null,
        failure: null,
        saving: false,
      );

  const ProfileState.ready(Profile profile)
    : this._(
        status: ProfileStatus.ready,
        profile: profile,
        failure: null,
        saving: false,
      );

  const ProfileState.failed(ProfileFailure failure)
    : this._(
        status: ProfileStatus.failed,
        profile: null,
        failure: failure,
        saving: false,
      );

  final ProfileStatus status;
  final Profile? profile;
  final ProfileFailure? failure;
  final bool saving;

  ProfileState savingChanged(bool saving) => ProfileState._(
    status: status,
    profile: profile,
    failure: failure,
    saving: saving,
  );
}

/// Loads the signed-in user's own profile and saves the two supported fields.
/// The session is watched, so a different session (login, logout, revocation)
/// rebuilds the state and never shows the previous account's profile.
class ProfileNotifier extends Notifier<ProfileState> {
  @override
  ProfileState build() {
    // Rebuild on a real session change (login, logout, revocation, account
    // switch), not on the startup restoring -> guest transition, which would
    // load the profile twice.
    ref.watch(sessionControllerProvider.select((s) => s.session?.accessToken));
    Future<void>.microtask(load);
    return const ProfileState.loading();
  }

  Future<void> load() async {
    state = const ProfileState.loading();
    try {
      final profile = await ref.read(profileRepositoryProvider).load();
      if (!ref.mounted) return;
      state = ProfileState.ready(profile);
      await ref.read(appLocaleProvider.notifier).apply(profile.locale);
    } on ProfileFailure catch (failure) {
      if (!ref.mounted) return;
      state = ProfileState.failed(failure);
    }
  }

  /// Saves [displayName] (null clears it). Returns null on success, or the
  /// failure for the screen to show.
  Future<ProfileFailure?> saveDisplayName(String? displayName) async {
    state = state.savingChanged(true);
    try {
      final profile = await ref
          .read(profileRepositoryProvider)
          .saveDisplayName(displayName);
      if (ref.mounted) state = ProfileState.ready(profile);
      return null;
    } on ProfileFailure catch (failure) {
      if (ref.mounted) state = state.savingChanged(false);
      return failure;
    }
  }

  /// Saves [locale] and, only once the server accepted it, applies and
  /// persists it locally so the whole app switches language and direction.
  Future<ProfileFailure?> saveLocale(ProfileLocale locale) async {
    state = state.savingChanged(true);
    try {
      final profile = await ref
          .read(profileRepositoryProvider)
          .saveLocale(locale);
      if (ref.mounted) state = ProfileState.ready(profile);
      await ref.read(appLocaleProvider.notifier).apply(profile.locale);
      return null;
    } on ProfileFailure catch (failure) {
      if (ref.mounted) state = state.savingChanged(false);
      return failure;
    }
  }
}

final NotifierProvider<ProfileNotifier, ProfileState> profileProvider =
    NotifierProvider<ProfileNotifier, ProfileState>(ProfileNotifier.new);
