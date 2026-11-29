import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:multistore_app/design_system/components/state_views.dart';
import 'package:multistore_app/core/network/providers.dart';
import 'package:multistore_app/features/auth/application/session_controller.dart';
import 'package:multistore_app/features/auth/presentation/screens/login_screen.dart';
import 'package:multistore_app/features/auth/presentation/screens/register_screen.dart';
import 'package:multistore_app/features/auth/presentation/screens/reset_confirm_screen.dart';
import 'package:multistore_app/features/auth/presentation/screens/reset_request_screen.dart';
import 'package:multistore_app/features/auth/presentation/screens/verify_email_screen.dart';
import 'package:multistore_app/features/catalog/presentation/screens/categories_screen.dart';
import 'package:multistore_app/features/catalog/presentation/screens/product_details_screen.dart';
import 'package:multistore_app/features/catalog/presentation/screens/products_screen.dart';
import 'package:multistore_app/features/catalog/presentation/screens/search_screen.dart';
import 'package:multistore_app/features/catalog/presentation/screens/store_entry_screen.dart';
import 'package:multistore_app/features/branding/presentation/screens/contact_store_screen.dart';
import 'package:multistore_app/features/catalog/presentation/screens/store_home_screen.dart';
import 'package:multistore_app/features/favorites/presentation/screens/favorites_screen.dart';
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
  static const favorites = '/t/:tenantCode/favorites';
  static const contactStore = '/t/:tenantCode/contact';
  static const login = '/t/:tenantCode/auth/login';
  static const register = '/t/:tenantCode/auth/register';
  static const verifyEmail = '/t/:tenantCode/auth/verify';
  static const resetRequest = '/t/:tenantCode/auth/reset';
  static const resetConfirm = '/t/:tenantCode/auth/reset/confirm';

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
  static String favoritesPath(String tenantCode) => '/t/$tenantCode/favorites';
  static String contactStorePath(String tenantCode) => '/t/$tenantCode/contact';
  static String loginPath(String tenantCode, {String? from}) => from == null
      ? '/t/$tenantCode/auth/login'
      : '/t/$tenantCode/auth/login?from=${Uri.encodeComponent(from)}';
  static String registerPath(String tenantCode) =>
      '/t/$tenantCode/auth/register';
  static String verifyEmailPath(String tenantCode, String email) =>
      '/t/$tenantCode/auth/verify?email=${Uri.encodeComponent(email)}';
  static String resetRequestPath(String tenantCode) =>
      '/t/$tenantCode/auth/reset';
  static String resetConfirmPath(String tenantCode, String email) =>
      '/t/$tenantCode/auth/reset/confirm?email=${Uri.encodeComponent(email)}';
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
    GoRoute(
      path: AppRoutes.favorites,
      builder: (context, state) =>
          FavoritesScreen(tenantCode: tenantCodeOf(state)!),
    ),
    GoRoute(
      path: AppRoutes.contactStore,
      builder: (context, state) =>
          ContactStoreScreen(tenantCode: tenantCodeOf(state)!),
    ),
    GoRoute(
      path: AppRoutes.login,
      builder: (context, state) => LoginScreen(
        tenantCode: tenantCodeOf(state)!,
        from: state.uri.queryParameters['from'],
      ),
    ),
    GoRoute(
      path: AppRoutes.register,
      builder: (context, state) =>
          RegisterScreen(tenantCode: tenantCodeOf(state)!),
    ),
    GoRoute(
      path: AppRoutes.verifyEmail,
      builder: (context, state) => VerifyEmailScreen(
        tenantCode: tenantCodeOf(state)!,
        email: state.uri.queryParameters['email'] ?? '',
      ),
    ),
    GoRoute(
      path: AppRoutes.resetRequest,
      builder: (context, state) =>
          ResetRequestScreen(tenantCode: tenantCodeOf(state)!),
    ),
    GoRoute(
      path: AppRoutes.resetConfirm,
      builder: (context, state) => ResetConfirmScreen(
        tenantCode: tenantCodeOf(state)!,
        email: state.uri.queryParameters['email'] ?? '',
      ),
    ),
  ];
}

/// Route guard policy (B10, M3). Guests may use every public browsing page
/// and every auth page. A known Customer is redirected away from
/// login/register to their store (no loops: the store route itself is never
/// redirected). The favorites route is customer-only: a known guest is sent
/// to Login with the original location as `from`.
String? appRouteRedirect(SessionState session, GoRouterState state) {
  final location = state.matchedLocation;
  final tenant = tenantCodeOf(state);
  if (tenant == null) return null;
  final isLogin = location == AppRoutes.loginPath(tenant);
  final isRegister = location == AppRoutes.registerPath(tenant);
  if (session.isCustomer && (isLogin || isRegister)) {
    return AppRoutes.storePath(tenant);
  }
  // Favorites are customer-only (M3): a known guest is sent to Login with
  // the favorites route as `from`, keeping the tenant context (D8). A
  // still-restoring session is not redirected (no silent downgrade; the
  // screen shows a loading state until restoration resolves).
  final isFavorites = location == AppRoutes.favoritesPath(tenant);
  if (isFavorites && session.status == SessionStatus.guest) {
    return AppRoutes.loginPath(tenant, from: location);
  }
  return null;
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

final Provider<GoRouter> routerProvider = Provider<GoRouter>((ref) {
  // Re-run the guard when the session changes (login, logout, revocation).
  final refresh = ValueNotifier<int>(0);
  ref
    ..onDispose(refresh.dispose)
    ..listen(sessionControllerProvider, (_, _) => refresh.value++);
  return GoRouter(
    initialLocation: AppRoutes.entry,
    routes: buildAppRoutes(),
    errorBuilder: appRouteErrorBuilder,
    refreshListenable: refresh,
    redirect: (context, state) =>
        appRouteRedirect(ref.read(sessionControllerProvider), state),
  );
});
