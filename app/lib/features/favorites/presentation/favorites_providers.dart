import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:multistore_app/core/error/app_error.dart';
import 'package:multistore_app/core/network/providers.dart';
import 'package:multistore_app/features/catalog/catalog.dart';
import 'package:multistore_app/features/favorites/data/favorites_api.dart';
import 'package:multistore_app/features/favorites/data/favorites_repository_impl.dart';
import 'package:multistore_app/features/favorites/domain/favorites_models.dart';

final favoritesRepositoryProvider = Provider<FavoritesRepository>(
  (ref) => FavoritesRepositoryImpl(FavoritesApi(ref.watch(apiClientProvider))),
);

/// Page-size cap from the server DTO (limit max 50); the server default is 20.
const favoritesPageSize = 20;

/// Favorites state for one tenant and the CURRENT session (M3). It is never
/// persisted and is rebuilt from scratch whenever the session changes
/// (login, logout, revocation, account switch), so no favorite of a previous
/// customer can leak into another session.
class FavoritesState {
  const FavoritesState({
    required this.isCustomer,
    required this.list,
    required this.favoriteIds,
    required this.pendingToggles,
  });

  const FavoritesState.guest()
    : this(
        isCustomer: false,
        list: const PagedState(items: []),
        favoriteIds: const {},
        pendingToggles: const {},
      );

  const FavoritesState.customerInitial()
    : this(
        isCustomer: true,
        list: const PagedState(items: [], initialLoading: true),
        favoriteIds: const {},
        pendingToggles: const {},
      );

  /// Whether the current session is a customer session. Guests never load
  /// or mutate favorites.
  final bool isCustomer;

  /// The loaded favorites pages.
  final PagedState<FavoriteEntry> list;

  /// Product ids known to be favorites (loaded pages plus successful
  /// toggles). Product ids known to NOT be favorites are simply absent.
  final Set<String> favoriteIds;

  /// Product ids with an in-flight add/remove request (double-tap guard).
  final Set<String> pendingToggles;

  FavoritesState copyWith({
    PagedState<FavoriteEntry>? list,
    Set<String>? favoriteIds,
    Set<String>? pendingToggles,
  }) {
    return FavoritesState(
      isCustomer: isCustomer,
      list: list ?? this.list,
      favoriteIds: favoriteIds ?? this.favoriteIds,
      pendingToggles: pendingToggles ?? this.pendingToggles,
    );
  }
}

/// Cursor-paged favorites controller with stale-result, duplicate-request
/// and double-toggle guards (M3), keyed by tenant so a tenant switch can
/// never show another tenant's favorites (M0C). The session is watched: any
/// session change rebuilds the whole state, so favorites are never shared
/// between accounts and a revoked session drops every favorite immediately.
class FavoritesNotifier extends Notifier<FavoritesState> {
  FavoritesNotifier(this.tenantCode);

  final String tenantCode;

  bool _disposed = false;
  int _epoch = 0;

  @override
  FavoritesState build() {
    // A rebuild (session change) is not a disposal: reset the flag and bump
    // the epoch so in-flight work from the previous build goes stale. The
    // onDispose callback ALSO fires on rebuilds, which is why the flag must
    // be re-armed here rather than only set there.
    _disposed = false;
    _epoch++;
    ref.onDispose(() {
      _disposed = true;
      _epoch++;
    });
    final session = ref.watch(sessionControllerProvider);
    if (!session.isCustomer) {
      // Guests (and a still-restoring session) never call the favorites API.
      return const FavoritesState.guest();
    }
    unawaited(Future<void>.microtask(refresh));
    return const FavoritesState.customerInitial();
  }

  List<FavoriteEntry> _dedupe(Iterable<FavoriteEntry> items) {
    final seen = <String>{};
    return [
      for (final item in items)
        if (seen.add(item.productId)) item,
    ];
  }

  /// First page / pull-to-refresh: resets the cursor.
  Future<void> refresh() async {
    if (_disposed || !state.isCustomer) return;
    final epoch = ++_epoch;
    state = state.copyWith(
      list: const PagedState(items: [], initialLoading: true),
    );
    try {
      final page = await ref
          .read(favoritesRepositoryProvider)
          .listFavorites(tenantCode, limit: favoritesPageSize);
      if (_disposed || epoch != _epoch) return; // stale
      final items = _dedupe(page.items);
      state = state.copyWith(
        list: PagedState(items: items, nextCursor: page.nextCursor),
        favoriteIds: {
          ...state.favoriteIds,
          for (final item in items) item.productId,
        },
      );
    } catch (e) {
      if (_disposed || epoch != _epoch) return;
      state = state.copyWith(
        list: PagedState(
          items: const [],
          error: e is AppError ? e : const UnexpectedError(),
        ),
      );
    }
  }

  /// Next page. Guarded against duplicate concurrent loads and duplicate
  /// items across pages.
  Future<void> loadMore() async {
    if (_disposed || !state.isCustomer) return;
    final current = state.list;
    if (current.initialLoading || current.loadingMore) return;
    final cursor = current.nextCursor;
    if (cursor == null) return;
    final epoch = _epoch;
    state = state.copyWith(
      list: current.copyWith(loadingMore: true, loadMoreError: () => null),
    );
    try {
      final page = await ref
          .read(favoritesRepositoryProvider)
          .listFavorites(tenantCode, limit: favoritesPageSize, cursor: cursor);
      if (_disposed || epoch != _epoch) return; // stale
      final items = _dedupe([...state.list.items, ...page.items]);
      state = state.copyWith(
        list: state.list.copyWith(
          items: items,
          nextCursor: () => page.nextCursor,
          loadingMore: false,
        ),
        favoriteIds: {
          ...state.favoriteIds,
          for (final item in page.items) item.productId,
        },
      );
    } catch (e) {
      if (_disposed || epoch != _epoch) return;
      state = state.copyWith(
        list: state.list.copyWith(
          loadingMore: false,
          loadMoreError: () => e is AppError ? e : const UnexpectedError(),
        ),
      );
    }
  }

  /// Add or remove [productId]. Confirmed by the server BEFORE the state
  /// changes (no fake success): a failure rethrows the [AppError] for the
  /// caller to surface and leaves the previous state untouched. A second
  /// tap while the same product is in flight is ignored, so conflicting
  /// concurrent operations are impossible. Guests are rejected without any
  /// request.
  Future<void> toggleFavorite(String productId) async {
    final current = state;
    if (_disposed || !current.isCustomer) return;
    if (current.pendingToggles.contains(productId)) return;
    state = current.copyWith(
      pendingToggles: {...current.pendingToggles, productId},
    );
    final wasFavorite = current.favoriteIds.contains(productId);
    try {
      if (wasFavorite) {
        await ref
            .read(favoritesRepositoryProvider)
            .removeFavorite(tenantCode, productId);
      } else {
        await ref
            .read(favoritesRepositoryProvider)
            .addFavorite(tenantCode, productId);
      }
    } catch (_) {
      if (!_disposed) {
        state = state.copyWith(
          pendingToggles: {...state.pendingToggles}..remove(productId),
        );
      }
      rethrow;
    }
    if (_disposed) return;
    final ids = {...state.favoriteIds};
    final pending = {...state.pendingToggles}..remove(productId);
    if (wasFavorite) {
      ids.remove(productId);
      state = state.copyWith(
        favoriteIds: ids,
        pendingToggles: pending,
        list: state.list.copyWith(
          items: [
            for (final item in state.list.items)
              if (item.productId != productId) item,
          ],
        ),
      );
    } else {
      ids.add(productId);
      state = state.copyWith(favoriteIds: ids, pendingToggles: pending);
      // The PUT answer carries only {productId}; refresh the list so the new
      // entry appears with its full server-side fields.
      unawaited(refresh());
    }
  }
}

final favoritesProvider = NotifierProvider.autoDispose
    .family<FavoritesNotifier, FavoritesState, String>(FavoritesNotifier.new);
