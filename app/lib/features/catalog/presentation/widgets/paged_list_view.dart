import 'package:material_ui/material_ui.dart';
import 'package:multistore_app/design_system/tokens/spacing.dart';
import 'package:multistore_app/features/catalog/presentation/catalog_providers.dart';

/// Shared paged list: pull-to-refresh, end-of-scroll "load more" trigger,
/// footer progress and a footer retry row for load-more failures (M1C).
class PagedListView<T> extends StatefulWidget {
  const PagedListView({
    super.key,
    required this.state,
    required this.itemBuilder,
    required this.onRefresh,
    required this.onLoadMore,
    required this.retryLabel,
    required this.errorText,
  });

  final PagedState<T> state;
  final Widget Function(BuildContext context, T item) itemBuilder;
  final Future<void> Function() onRefresh;
  final VoidCallback onLoadMore;
  final String retryLabel;
  final String Function(Object error) errorText;

  @override
  State<PagedListView<T>> createState() => _PagedListViewState<T>();
}

class _PagedListViewState<T> extends State<PagedListView<T>> {
  final _controller = ScrollController();

  @override
  void initState() {
    super.initState();
    _controller.addListener(_maybeLoadMore);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _maybeLoadMore() {
    if (!_controller.hasClients) return;
    final position = _controller.position;
    if (position.pixels >= position.maxScrollExtent - 200) {
      widget.onLoadMore();
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    return RefreshIndicator(
      onRefresh: widget.onRefresh,
      child: ListView.builder(
        controller: _controller,
        physics: const AlwaysScrollableScrollPhysics(),
        itemCount: state.items.length + 1,
        itemBuilder: (context, index) {
          if (index < state.items.length) {
            return widget.itemBuilder(context, state.items[index]);
          }
          return _Footer(
            state: state,
            retryLabel: widget.retryLabel,
            errorText: widget.errorText,
            onRetryLoadMore: widget.onLoadMore,
          );
        },
      ),
    );
  }
}

class _Footer extends StatelessWidget {
  const _Footer({
    required this.state,
    required this.retryLabel,
    required this.errorText,
    required this.onRetryLoadMore,
  });

  final PagedState<Object?> state;
  final String retryLabel;
  final String Function(Object error) errorText;
  final VoidCallback onRetryLoadMore;

  @override
  Widget build(BuildContext context) {
    if (state.loadingMore) {
      return const Padding(
        padding: EdgeInsetsDirectional.all(Spacing.md),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    final loadMoreError = state.loadMoreError;
    if (loadMoreError != null) {
      return Padding(
        padding: const EdgeInsetsDirectional.all(Spacing.md),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Flexible(child: Text(errorText(loadMoreError))),
            const SizedBox(width: Spacing.sm),
            TextButton(onPressed: onRetryLoadMore, child: Text(retryLabel)),
          ],
        ),
      );
    }
    return const SizedBox.shrink();
  }
}
