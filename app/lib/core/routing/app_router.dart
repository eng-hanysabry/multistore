import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:multistore_app/design_system/components/state_views.dart';
import 'package:multistore_app/features/catalog/presentation/screens/categories_screen.dart';
import 'package:multistore_app/features/catalog/presentation/screens/product_details_screen.dart';
import 'package:multistore_app/features/catalog/presentation/screens/products_screen.dart';
import 'package:multistore_app/features/catalog/presentation/screens/search_screen.dart';
import 'package:multistore_app/features/catalog/presentation/screens/store_entry_screen.dart';
import 'package:multistore_app/features/catalog/presentation/screens/store_home_screen.dart';
import 'package:multistore_app/l10n/generated/app_localizations.dart';

/// Store routes (D3). The tenant code only ever comes from the path
/// parameter `:tenantCode`; manual entry lives at `/`.
class AppRoutes {
  static const entry = '/';
  static const store = '/t/:tenantCode';
  static const categories = '/t/:tenantCode/categories';
  static const products = '/t/:tenantCode/products';
  static const search = '/t/:tenantCode/search';
  static const productDetails = '/t/:tenantCode/products/:productId';

  static String storePath(String tenantCode) => '/t/$tenantCode';
  static String categoriesPath(String tenantCode) =>
      '/t/$tenantCode/categories';
  static String productsPath(String tenantCode, {String? categoryId}) =>
      categoryId == null
      ? '/t/$tenantCode/products'
      : '/t/$tenantCode/products?categoryId=$categoryId';
  static String searchPath(String tenantCode) => '/t/$tenantCode/search';
  static String productDetailsPath(String tenantCode, String productId) =>
      '/t/$tenantCode/products/$productId';
}

/// The tenant code of the current route, or null outside a store route.
/// This is the ONLY source of tenant context in the app (M0C): never a body,
/// header or query value.
String? tenantCodeOf(GoRouterState state) => state.pathParameters['tenantCode'];

/// Route table, extracted so tests can build routers at any initial location.
List<RouteBase> buildAppRoutes() {
  return [
    GoRoute(
      path: AppRoutes.entry,
      builder: (context, state) => const StoreEntryScreen(),
    ),
    GoRoute(
      path: AppRoutes.store,
      builder: (context, state) =>
          StoreHomeScreen(tenantCode: tenantCodeOf(state)!),
    ),
    GoRoute(
      path: AppRoutes.categories,
      builder: (context, state) =>
          CategoriesScreen(tenantCode: tenantCodeOf(state)!),
    ),
    GoRoute(
      path: AppRoutes.products,
      builder: (context, state) => ProductsScreen(
        tenantCode: tenantCodeOf(state)!,
        categoryId: state.uri.queryParameters['categoryId'],
      ),
    ),
    GoRoute(
      path: AppRoutes.search,
      builder: (context, state) =>
          SearchScreen(tenantCode: tenantCodeOf(state)!),
    ),
    GoRoute(
      path: AppRoutes.productDetails,
      builder: (context, state) => ProductDetailsScreen(
        tenantCode: tenantCodeOf(state)!,
        productId: state.pathParameters['productId']!,
      ),
    ),
  ];
}

/// Unknown-route fallback.
Widget appRouteErrorBuilder(BuildContext context, GoRouterState state) {
  final l10n = AppLocalizations.of(context);
  return Scaffold(
    body: NotFoundView(
      title: l10n.routeNotFoundTitle,
      backLabel: l10n.back,
      onBack: () => context.go(AppRoutes.entry),
    ),
  );
}

final routerProvider = Provider<GoRouter>((ref) {
  return GoRouter(
    initialLocation: AppRoutes.entry,
    routes: buildAppRoutes(),
    errorBuilder: appRouteErrorBuilder,
  );
});
