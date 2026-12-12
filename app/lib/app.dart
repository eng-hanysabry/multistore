import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:multistore_app/core/routing/app_router.dart';
import 'package:multistore_app/features/merchant_media/merchant_media.dart'
    show lostPickRecoveryProvider;
import 'package:multistore_app/features/profile/profile.dart';
import 'package:multistore_app/l10n/generated/app_localizations.dart';

/// App shell: gen_l10n wired (spec 4.5), neutral default theme (D1), store
/// routing via go_router (D3).
class App extends ConsumerStatefulWidget {
  const App({super.key, this.locale});

  final Locale? locale;

  @override
  ConsumerState<App> createState() => _AppState();
}

class _AppState extends ConsumerState<App> {
  @override
  void initState() {
    super.initState();
    // IP-7 M4: after Android restarted the app while the gallery was open,
    // recover that pick once. Never blocks startup (errors are swallowed).
    Future<void>.microtask(
      () => ref.read(lostPickRecoveryProvider.notifier).recoverOnce(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final router = ref.watch(routerProvider);
    return MaterialApp.router(
      locale: widget.locale ?? ref.watch(appLocaleProvider),
      onGenerateTitle: (context) => AppLocalizations.of(context).appTitle,
      localizationsDelegates: [
        AppLocalizations.delegate,
        ...GlobalMaterialLocalizations.delegates,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF607D8B)),
      ),
      routerConfig: router,
    );
  }
}
