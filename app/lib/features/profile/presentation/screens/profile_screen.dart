import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:multistore_app/design_system/components/state_views.dart';
import 'package:multistore_app/design_system/layout/directional.dart';
import 'package:multistore_app/design_system/tokens/spacing.dart';
import 'package:multistore_app/features/profile/application/profile_providers.dart';
import 'package:multistore_app/features/profile/domain/profile_models.dart';
import 'package:multistore_app/l10n/generated/app_localizations.dart';

/// C8 (baseline 18.2 C8, 20.1 "profile, settings"): the Customer's own
/// profile and app settings. Two editable fields only, matching the backend
/// contract: the display name (nullable, so it can be cleared) and the app
/// language (ar/en). Everything on screen is localized, and the whole layout
/// follows the direction of the active language.
class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  final TextEditingController _name = TextEditingController();
  ProfileFailure? _failure;
  bool _saved = false;
  bool _initialised = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(profileProvider);
    final profile = state.profile;
    if (profile != null && !_initialised) {
      _name.text = profile.displayName ?? '';
      _initialised = true;
    }
    return Scaffold(
      appBar: AppBar(title: Text(l10n.profileTitle)),
      body: switch (state.status) {
        ProfileStatus.loading => LoadingView(label: l10n.profileLoading),
        ProfileStatus.failed => ErrorView(
          message: _failureText(
            l10n,
            state.failure ??
                const ProfileFailure(ProfileFailureKind.unexpected),
          ),
          retryLabel: l10n.profileRetry,
          onRetry: () => ref.read(profileProvider.notifier).load(),
        ),
        ProfileStatus.ready => _form(context, l10n, state),
      },
    );
  }

  Widget _form(
    BuildContext context,
    AppLocalizations l10n,
    ProfileState state,
  ) {
    final profile = state.profile!;
    final busy = state.saving;
    return SingleChildScrollView(
      padding: screenPadding(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l10n.profileEmailLabel),
          const SizedBox(height: Spacing.sm),
          Text(profile.email, key: const Key('profileEmailText')),
          const SizedBox(height: Spacing.md),
          TextField(
            key: const Key('profileNameField'),
            controller: _name,
            enabled: !busy,
            maxLength: 80,
            decoration: InputDecoration(labelText: l10n.profileNameLabel),
          ),
          const SizedBox(height: Spacing.sm),
          Wrap(
            spacing: Spacing.sm,
            runSpacing: Spacing.sm,
            children: [
              FilledButton(
                key: const Key('profileSaveButton'),
                onPressed: busy ? null : _save,
                child: Text(l10n.profileSave),
              ),
              TextButton(
                key: const Key('profileClearButton'),
                onPressed: busy ? null : _clear,
                child: Text(l10n.profileClearName),
              ),
            ],
          ),
          if (_saved) ...[
            const SizedBox(height: Spacing.sm),
            Text(l10n.profileSaved, key: const Key('profileSavedText')),
          ],
          if (_failure != null) ...[
            const SizedBox(height: Spacing.sm),
            Text(
              _failureText(l10n, _failure!),
              key: const Key('profileErrorText'),
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ],
          const SizedBox(height: Spacing.md),
          Text(
            l10n.profileLanguageLabel,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          _languageTile(
            profile: profile,
            locale: ProfileLocale.en,
            label: l10n.profileLanguageEnglish,
            tileKey: const Key('profileLanguageEn'),
            busy: busy,
          ),
          _languageTile(
            profile: profile,
            locale: ProfileLocale.ar,
            label: l10n.profileLanguageArabic,
            tileKey: const Key('profileLanguageAr'),
            busy: busy,
          ),
        ],
      ),
    );
  }

  Widget _languageTile({
    required Profile profile,
    required ProfileLocale locale,
    required String label,
    required Key tileKey,
    required bool busy,
  }) {
    final selected = profile.locale == locale;
    return ListTile(
      key: tileKey,
      contentPadding: EdgeInsetsDirectional.zero,
      title: Text(label),
      trailing: selected ? const Icon(Icons.check) : null,
      onTap: busy || selected ? null : () => _selectLocale(locale),
    );
  }

  Future<void> _save() async {
    final text = _name.text.trim();
    if (text.isEmpty) {
      // An empty field is not a clear: clearing is its own button, so a
      // stray empty save can never wipe the name.
      setState(() {
        _saved = false;
        _failure = const ProfileFailure(ProfileFailureKind.validation);
      });
      return;
    }
    await _write(
      () => ref.read(profileProvider.notifier).saveDisplayName(text),
    );
  }

  Future<void> _clear() async {
    final failure = await _write(
      () => ref.read(profileProvider.notifier).saveDisplayName(null),
    );
    if (!mounted || failure != null) return;
    setState(() => _name.clear());
  }

  Future<void> _selectLocale(ProfileLocale locale) async {
    final failure = await _write(
      () => ref.read(profileProvider.notifier).saveLocale(locale),
    );
    if (!mounted) return;
    setState(() => _failure = failure);
  }

  Future<ProfileFailure?> _write(Future<ProfileFailure?> Function() run) async {
    setState(() {
      _saved = false;
      _failure = null;
    });
    final failure = await run();
    if (!mounted) return failure;
    setState(() {
      _failure = failure;
      _saved = failure == null;
    });
    return failure;
  }

  String _failureText(AppLocalizations l10n, ProfileFailure failure) {
    return switch (failure.kind) {
      ProfileFailureKind.unauthenticated => l10n.profileErrorAuth,
      ProfileFailureKind.validation => l10n.profileErrorValidation,
      ProfileFailureKind.connection => l10n.profileErrorNetwork,
      ProfileFailureKind.rateLimited => l10n.profileErrorRateLimited,
      ProfileFailureKind.unexpected => l10n.profileErrorUnexpected,
    };
  }
}
