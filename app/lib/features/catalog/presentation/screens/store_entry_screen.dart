import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:multistore_app/core/network/providers.dart';
import 'package:multistore_app/core/routing/app_router.dart';
import 'package:multistore_app/design_system/layout/directional.dart';
import 'package:multistore_app/design_system/tokens/spacing.dart';
import 'package:multistore_app/l10n/generated/app_localizations.dart';

/// M1A: manual tenant-code entry (D10: manual entry stays available; no
/// custom scheme or platform link configuration in this phase).
class StoreEntryScreen extends ConsumerStatefulWidget {
  const StoreEntryScreen({super.key});

  @override
  ConsumerState<StoreEntryScreen> createState() => _StoreEntryScreenState();
}

class _StoreEntryScreenState extends ConsumerState<StoreEntryScreen> {
  final _controller = TextEditingController();
  bool _showInvalid = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _open() {
    final code = _controller.text.trim();
    if (code.isEmpty) {
      setState(() => _showInvalid = true);
      return;
    }
    context.push(AppRoutes.storePath(code));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    // IP-8: the Admin area entry exists only for a session the API reported
    // as SUPER_ADMIN. It is a convenience, not a security control: the admin
    // routes and every operation are authorized by the backend.
    final isSuperAdmin = ref.watch(sessionControllerProvider).isSuperAdmin;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.appTitle)),
      body: Padding(
        padding: screenPadding(),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              l10n.storeEntryTitle,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: Spacing.md),
            TextField(
              controller: _controller,
              decoration: InputDecoration(
                hintText: l10n.storeEntryHint,
                errorText: _showInvalid ? l10n.storeEntryInvalid : null,
              ),
              textInputAction: TextInputAction.go,
              onSubmitted: (_) => _open(),
              onChanged: (_) {
                if (_showInvalid) setState(() => _showInvalid = false);
              },
            ),
            const SizedBox(height: Spacing.md),
            FilledButton(onPressed: _open, child: Text(l10n.storeEntryButton)),
            if (isSuperAdmin) ...[
              const SizedBox(height: Spacing.md),
              OutlinedButton.icon(
                key: const Key('adminEntryButton'),
                onPressed: () => context.go(AppRoutes.admin),
                icon: const Icon(Icons.admin_panel_settings_outlined),
                label: Text(l10n.adminOpenArea),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
