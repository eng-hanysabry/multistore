import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:multistore_app/core/error/app_error.dart';
import 'package:multistore_app/core/network/providers.dart';
import 'package:multistore_app/core/routing/app_router.dart';
import 'package:multistore_app/design_system/components/state_views.dart';
import 'package:multistore_app/design_system/layout/directional.dart';
import 'package:multistore_app/features/auth/auth.dart';
import 'package:multistore_app/features/merchant_access/merchant_access.dart';
import 'package:multistore_app/features/merchant_categories/application/merchant_categories_providers.dart';
import 'package:multistore_app/features/merchant_categories/domain/category_failure.dart';
import 'package:multistore_app/features/merchant_categories/domain/merchant_category.dart';
import 'package:multistore_app/features/merchant_categories/presentation/category_name_dialog.dart';
import 'package:multistore_app/features/merchant_categories/presentation/category_texts.dart';
import 'package:multistore_app/l10n/generated/app_localizations.dart';

enum _Action { rename, publish, unpublish, delete }

/// `/m/:tenantCode/categories` (IP-7 M2). It never shows a store's
/// categories before the backend-listed tenant list confirms the store, shows
/// Loading (never Access Denied) while the session is restoring, and sends the
/// user to store selection as soon as access to the store is lost.
class MerchantCategoriesScreen extends ConsumerWidget {
  const MerchantCategoriesScreen({super.key, required this.tenantCode});

  final String tenantCode;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final session = ref.watch(sessionControllerProvider);
    if (session.status == SessionStatus.restoring) {
      return _loading(l10n);
    }
    if (!session.isMerchant) {
      return MerchantAccessDeniedView(
        onBack: () => context.go(AppRoutes.entry),
      );
    }
    final store = ref.watch(merchantStoreProvider(tenantCode));
    switch (store.status) {
      case MerchantStoreStatus.denied:
        return MerchantAccessDeniedView(
          onBack: () => context.go(AppRoutes.entry),
        );
      case MerchantStoreStatus.loading:
        return _loading(l10n);
      case MerchantStoreStatus.notFound:
        return MerchantStoreUnavailableView(
          onBackToStores: () => context.go(AppRoutes.merchantStores),
        );
      case MerchantStoreStatus.error:
        final error = store.error ?? const UnexpectedError();
        if (isTenantAccessLoss(error)) {
          _goRevoked(context);
          return _loading(l10n);
        }
        return Scaffold(
          appBar: AppBar(title: Text(l10n.merchantCategoriesTitle)),
          body: ErrorView(
            message: merchantErrorText(l10n, error),
            retryLabel: l10n.retry,
            onRetry: ref.read(merchantTenantsProvider.notifier).refresh,
          ),
        );
      case MerchantStoreStatus.ready:
        return _CategoriesBody(tenantCode: tenantCode);
    }
  }

  Widget _loading(AppLocalizations l10n) => Scaffold(
    appBar: AppBar(title: Text(l10n.merchantCategoriesTitle)),
    body: LoadingView(label: l10n.merchantCategoriesLoading),
  );
}

/// The caller (not the helper) navigates once access loss is confirmed.
void _goRevoked(BuildContext context) {
  WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!context.mounted) return;
    context.go(AppRoutes.merchantStoresRevokedPath);
  });
}

class _CategoriesBody extends ConsumerWidget {
  const _CategoriesBody({required this.tenantCode});

  final String tenantCode;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(merchantCategoriesProvider(tenantCode));
    final notifier = ref.read(merchantCategoriesProvider(tenantCode).notifier);
    if (state.status == MerchantCategoriesStatus.accessRevoked) {
      _goRevoked(context);
      return Scaffold(
        appBar: AppBar(title: Text(l10n.merchantCategoriesTitle)),
        body: LoadingView(label: l10n.merchantCategoriesLoading),
      );
    }
    final ready = state.status == MerchantCategoriesStatus.ready;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.merchantCategoriesTitle)),
      floatingActionButton: ready
          ? FloatingActionButton.extended(
              key: const Key('categoryCreateButton'),
              onPressed: state.creating
                  ? null
                  : () => _create(context, notifier, l10n),
              icon: const Icon(Icons.add),
              label: Text(l10n.merchantCategoryCreate),
            )
          : null,
      body: switch (state.status) {
        MerchantCategoriesStatus.idle || MerchantCategoriesStatus.loading =>
          LoadingView(label: l10n.merchantCategoriesLoading),
        MerchantCategoriesStatus.error => ErrorView(
          key: const Key('categoriesError'),
          message: categoryFailureText(
            l10n,
            state.failure ??
                const CategoryFailure(CategoryFailureKind.unexpected),
          ),
          retryLabel: l10n.retry,
          onRetry: notifier.load,
        ),
        MerchantCategoriesStatus.accessRevoked => const SizedBox.shrink(),
        MerchantCategoriesStatus.ready => _list(context, l10n, state, notifier),
      },
    );
  }

  Widget _list(
    BuildContext context,
    AppLocalizations l10n,
    MerchantCategoriesState state,
    MerchantCategoriesNotifier notifier,
  ) {
    if (state.categories.isEmpty) {
      return Column(
        children: [
          if (state.stale) _StaleBanner(onRefresh: notifier.load),
          Expanded(
            child: EmptyView(
              key: const Key('categoriesEmpty'),
              title: l10n.merchantCategoriesEmptyTitle,
              message: l10n.merchantCategoriesEmptyMessage,
            ),
          ),
        ],
      );
    }
    final published = state.published;
    final drafts = state.drafts;
    return RefreshIndicator(
      onRefresh: notifier.load,
      child: ListView(
        key: const Key('categoriesList'),
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsetsDirectional.only(bottom: 88),
        children: [
          if (state.stale) _StaleBanner(onRefresh: notifier.load),
          if (published.isNotEmpty) ...[
            _SectionHeader(
              key: const Key('categoriesPublishedHeader'),
              label: l10n.merchantCategoriesPublishedSection,
            ),
            for (final c in published) _tile(context, l10n, state, notifier, c),
          ],
          if (drafts.isNotEmpty) ...[
            _SectionHeader(
              key: const Key('categoriesDraftsHeader'),
              label: l10n.merchantCategoriesDraftsSection,
            ),
            for (final c in drafts) _tile(context, l10n, state, notifier, c),
          ],
        ],
      ),
    );
  }

  Widget _tile(
    BuildContext context,
    AppLocalizations l10n,
    MerchantCategoriesState state,
    MerchantCategoriesNotifier notifier,
    MerchantCategory category,
  ) {
    final busy = state.busyIds.contains(category.id);
    return ListTile(
      key: Key('categoryTile_${category.id}'),
      title: Text(isolateBidi(category.name)),
      subtitle: Text(
        category.isPublished
            ? l10n.merchantCategoryStatusPublished
            : l10n.merchantCategoryStatusDraft,
        key: Key('categoryStatus_${category.id}'),
      ),
      trailing: busy
          ? const SizedBox(
              width: 24,
              height: 24,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : PopupMenuButton<_Action>(
              key: Key('categoryMenu_${category.id}'),
              tooltip: l10n.merchantCategoryActions,
              onSelected: (a) => _run(context, notifier, l10n, category, a),
              itemBuilder: (_) => [
                if (category.canRename)
                  PopupMenuItem(
                    key: Key('categoryAction_rename_${category.id}'),
                    value: _Action.rename,
                    child: Text(l10n.merchantCategoryRename),
                  ),
                if (category.canPublish)
                  PopupMenuItem(
                    key: Key('categoryAction_publish_${category.id}'),
                    value: _Action.publish,
                    child: Text(l10n.merchantCategoryPublish),
                  ),
                if (category.canUnpublish)
                  PopupMenuItem(
                    key: Key('categoryAction_unpublish_${category.id}'),
                    value: _Action.unpublish,
                    child: Text(l10n.merchantCategoryUnpublish),
                  ),
                if (category.canDelete)
                  PopupMenuItem(
                    key: Key('categoryAction_delete_${category.id}'),
                    value: _Action.delete,
                    child: Text(l10n.merchantCategoryDelete),
                  ),
              ],
            ),
    );
  }

  Future<void> _create(
    BuildContext context,
    MerchantCategoriesNotifier notifier,
    AppLocalizations l10n,
  ) async {
    final done = await showDialog<bool>(
      context: context,
      builder: (_) => CategoryNameDialog(
        title: l10n.merchantCategoryCreateTitle,
        submitLabel: l10n.merchantCategoryCreateSubmit,
        onSubmit: notifier.create,
      ),
    );
    if (done == true && context.mounted) {
      _snack(context, l10n.merchantCategoryCreated);
    }
  }

  Future<void> _run(
    BuildContext context,
    MerchantCategoriesNotifier notifier,
    AppLocalizations l10n,
    MerchantCategory category,
    _Action action,
  ) async {
    switch (action) {
      case _Action.rename:
        final done = await showDialog<bool>(
          context: context,
          builder: (_) => CategoryNameDialog(
            title: l10n.merchantCategoryRenameTitle,
            submitLabel: l10n.merchantCategoryRenameSubmit,
            initialName: category.name,
            onSubmit: (name) => notifier.rename(category.id, name),
          ),
        );
        if (done == true && context.mounted) {
          _snack(context, l10n.merchantCategoryRenamed);
        }
      case _Action.publish:
        final result = await notifier.publish(category.id);
        if (!context.mounted) return;
        _report(context, l10n, result, l10n.merchantCategoryPublished);
      case _Action.unpublish:
        final ok = await _confirm(
          context,
          title: l10n.merchantCategoryUnpublishConfirmTitle,
          message: l10n.merchantCategoryUnpublishConfirmMessage(
            isolateBidi(category.name),
          ),
          confirmLabel: l10n.merchantCategoryUnpublish,
          confirmKey: const Key('categoryConfirmUnpublish'),
          l10n: l10n,
        );
        if (!ok || !context.mounted) return;
        final result = await notifier.unpublish(category.id);
        if (!context.mounted) return;
        _report(context, l10n, result, l10n.merchantCategoryUnpublished);
      case _Action.delete:
        final ok = await _confirm(
          context,
          title: l10n.merchantCategoryDeleteConfirmTitle,
          message: l10n.merchantCategoryDeleteConfirmMessage(
            isolateBidi(category.name),
          ),
          confirmLabel: l10n.merchantCategoryDelete,
          confirmKey: const Key('categoryConfirmDelete'),
          l10n: l10n,
        );
        if (!ok || !context.mounted) return;
        final result = await notifier.delete(category.id);
        if (!context.mounted) return;
        _report(context, l10n, result, l10n.merchantCategoryDeleted);
    }
  }

  /// Success text only after the API confirmed it; failures show their own
  /// localized reason. A duplicate tap that was ignored says nothing.
  void _report(
    BuildContext context,
    AppLocalizations l10n,
    CategoryActionResult result,
    String successText,
  ) {
    if (!context.mounted || result.ignored) return;
    if (result.ok) {
      _snack(context, successText);
    } else if (result.failure != null &&
        result.failure!.kind != CategoryFailureKind.accessRevoked) {
      _snack(
        context,
        categoryFailureText(l10n, result.failure!),
        key: const Key('categoryFailureSnack'),
      );
    }
  }

  Future<bool> _confirm(
    BuildContext context, {
    required String title,
    required String message,
    required String confirmLabel,
    required Key confirmKey,
    required AppLocalizations l10n,
  }) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            key: const Key('categoryConfirmCancel'),
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(l10n.merchantCategoryCancel),
          ),
          FilledButton(
            key: confirmKey,
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(confirmLabel),
          ),
        ],
      ),
    );
    return result == true;
  }

  void _snack(BuildContext context, String text, {Key? key}) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(key: key, content: Text(text)));
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({super.key, required this.label});

  final String label;

  @override
  Widget build(BuildContext context) => Padding(
    padding: screenPadding(),
    child: Align(
      alignment: AlignmentDirectional.centerStart,
      child: Text(label, style: Theme.of(context).textTheme.titleMedium),
    ),
  );
}

class _StaleBanner extends StatelessWidget {
  const _StaleBanner({required this.onRefresh});

  final Future<void> Function() onRefresh;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return MaterialBanner(
      key: const Key('categoriesStaleBanner'),
      content: Text(l10n.merchantCategoriesStale),
      actions: [
        TextButton(
          onPressed: onRefresh,
          child: Text(l10n.merchantCategoriesRefresh),
        ),
      ],
    );
  }
}
