import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:multistore_app/design_system/components/state_views.dart';
import 'package:multistore_app/core/network/providers.dart';
import 'package:multistore_app/features/admin/admin.dart';
import 'package:multistore_app/features/auth/application/session_controller.dart';
import 'package:multistore_app/features/auth/domain/auth_models.dart';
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
import 'package:multistore_app/features/profile/profile.dart';
import 'package:multistore_app/features/merchant_access/presentation/merchant_entry_screen.dart';
import 'package:multistore_app/features/merchant_access/presentation/store_selection_screen.dart';
import 'package:multistore_app/features/merchant_branding/merchant_branding.dart';
import 'package:multistore_app/features/merchant_contact/merchant_contact.dart';
import 'package:multistore_app/features/merchant_categories/merchant_categories.dart';
import 'package:multistore_app/features/merchant_products/merchant_products.dart';
import 'package:multistore_app/features/merchant_shell/presentation/merchant_shell_screen.dart';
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
  static const profile = '/t/:tenantCode/profile';
  static const contactStore = '/t/:tenantCode/contact';
  static const login = '/t/:tenantCode/auth/login';
  static const register = '/t/:tenantCode/auth/register';
  static const verifyEmail = '/t/:tenantCode/auth/verify';
  static const resetRequest = '/t/:tenantCode/auth/reset';
  static const resetConfirm = '/t/:tenantCode/auth/reset/confirm';

  // Admin subtree (IP-8 Phase 4). A UX guard only: every admin operation is
  // authorized by the backend on its own.
  static const admin = adminHomeRoute;
  static const adminLogin = adminLoginRoute;
  static const adminTenantNew = adminTenantNewRoute;
  static const adminAudit = adminAuditRoute;
  static const adminStatus = adminStatusRoute;
  static String adminMemberships(String tenantId) =>
      adminMembershipsPath(tenantId);

  // Merchant subtree (IP-7 M1). Static segments (`stores`, `login`) are
  // registered before `:tenantCode`, so those two words are never tenants.
  static const merchantEntry = '/m';
  static const merchantStores = '/m/stores';
  static const merchantLogin = '/m/login';
  static const merchantStore = '/m/:tenantCode';
  static const merchantCategories = '/m/:tenantCode/categories';
  static const merchantBranding = '/m/:tenantCode/branding';
  static const merchantContact = '/m/:tenantCode/contact';
  static const merchantProducts = '/m/:tenantCode/products';
  static const merchantProductNew = '/m/:tenantCode/products/new';
  static const merchantProduct = '/m/:tenantCode/products/:productId';
  static const merchantStoresRevokedPath = '/m/stores?access=revoked';

  static String merchantStorePath(String tenantCode) =>
      '/m/${Uri.encodeComponent(tenantCode)}';
  static String merchantCategoriesPath(String tenantCode) =>
      '/m/${Uri.encodeComponent(tenantCode)}/categories';
  static String merchantBrandingPath(String tenantCode) =>
      '/m/${Uri.encodeComponent(tenantCode)}/branding';
  static String merchantContactPath(String tenantCode) =>
      '/m/${Uri.encodeComponent(tenantCode)}/contact';
  static String merchantProductsPath(String tenantCode) =>
      '/m/${Uri.encodeComponent(tenantCode)}/products';
  static String merchantProductNewPath(String tenantCode) =>
      '/m/${Uri.encodeComponent(tenantCode)}/products/new';
  static String merchantProductPath(String tenantCode, String productId) =>
      '/m/${Uri.encodeComponent(tenantCode)}/products/${Uri.encodeComponent(productId)}';
  static String merchantLoginPath({String? from}) {
    final safe = safeMerchantReturnPath(from);
    return safe == null
        ? merchantLogin
        : '$merchantLogin?from=${Uri.encodeComponent(safe)}';
  }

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
  static String profilePath(String tenantCode) => '/t/$tenantCode/profile';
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

/// Validates a post-login return destination for Merchant login. Only
/// in-app Merchant paths (`/m`, `/m/...`) are accepted: no scheme, no host,
/// no protocol-relative or backslash tricks, and never the login route
/// itself. Anything else yields null (caller falls back to `/m`).
String? safeMerchantReturnPath(String? from) {
  if (from == null || from.isEmpty || from.contains(r'\')) return null;
  if (from.startsWith('//') || from.contains('..')) return null;
  final uri = Uri.tryParse(from);
  if (uri == null || uri.hasScheme || uri.hasAuthority) return null;
  final path = uri.path;
  final inMerchant = path == '/m' || path.startsWith('/m/');
  if (!inMerchant || path == AppRoutes.merchantLogin) return null;
  return from;
}

/// Route table, extracted so tests can build routers at any initial location.
List<RouteBase> buildAppRoutes() {
  return [
    GoRoute(
      path: AppRoutes.entry,
      builder: (context, state) => const StoreEntryScreen(),
    ),
    GoRoute(
      path: AppRoutes.admin,
      builder: (context, state) => const AdminTenantsScreen(),
    ),
    GoRoute(
      path: AppRoutes.adminTenantNew,
      builder: (context, state) => const AdminTenantCreateScreen(),
    ),
    GoRoute(
      path: AppRoutes.adminStatus,
      builder: (context, state) => const AdminStatusScreen(),
    ),
    GoRoute(
      path: '/admin/tenants/:tenantId/memberships',
      builder: (context, state) =>
          AdminMembershipsScreen(tenantId: state.pathParameters['tenantId']!),
    ),
    GoRoute(
      path: AppRoutes.adminAudit,
      builder: (context, state) => const AdminAuditScreen(),
    ),
    GoRoute(
      path: AppRoutes.adminLogin,
      builder: (context, state) => LoginScreen(
        adminEntry: true,
        from: state.uri.queryParameters['from'],
      ),
    ),
    GoRoute(
      path: AppRoutes.merchantEntry,
      builder: (context, state) => const MerchantEntryScreen(),
    ),
    GoRoute(
      path: AppRoutes.merchantStores,
      builder: (context, state) => StoreSelectionScreen(
        accessRevoked: state.uri.queryParameters['access'] == 'revoked',
      ),
    ),
    GoRoute(
      path: AppRoutes.merchantLogin,
      builder: (context, state) => LoginScreen(
        mode: AuthRole.merchant,
        from: state.uri.queryParameters['from'],
      ),
    ),
    GoRoute(
      path: AppRoutes.merchantStore,
      builder: (context, state) =>
          MerchantShellScreen(tenantCode: tenantCodeOf(state)!),
    ),
    GoRoute(
      path: AppRoutes.merchantCategories,
      builder: (context, state) =>
          MerchantCategoriesScreen(tenantCode: tenantCodeOf(state)!),
    ),
    GoRoute(
      path: AppRoutes.merchantBranding,
      builder: (context, state) =>
          MerchantBrandingScreen(tenantCode: tenantCodeOf(state)!),
    ),
    GoRoute(
      path: AppRoutes.merchantContact,
      builder: (context, state) =>
          MerchantContactScreen(tenantCode: tenantCodeOf(state)!),
    ),
    GoRoute(
      path: AppRoutes.merchantProducts,
      builder: (context, state) =>
          MerchantProductsScreen(tenantCode: tenantCodeOf(state)!),
    ),
    // `new` is registered before `:productId`, so it is never read as an id.
    GoRoute(
      path: AppRoutes.merchantProductNew,
      builder: (context, state) =>
          MerchantProductCreateScreen(tenantCode: tenantCodeOf(state)!),
    ),
    GoRoute(
      path: AppRoutes.merchantProduct,
      builder: (context, state) => MerchantProductDetailsScreen(
        tenantCode: tenantCodeOf(state)!,
        productId: state.pathParameters['productId']!,
      ),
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
      path: AppRoutes.profile,
      builder: (context, state) => const ProfileScreen(),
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
  // Admin subtree (IP-8 Phase 4): UX guard only; the backend authorizes.
  if (isAdminLocation(location)) {
    return adminRouteRedirect(
      restoring: session.status == SessionStatus.restoring,
      guest: session.status == SessionStatus.guest,
      superAdmin: session.isSuperAdmin,
      location: location,
      fullUri: state.uri.toString(),
    );
  }
  // Merchant subtree (IP-7 M1): UX guard only; the backend authorizes.
  if (location == AppRoutes.merchantEntry ||
      location.startsWith('${AppRoutes.merchantEntry}/')) {
    if (location == AppRoutes.merchantLogin) {
      return session.isMerchant ? AppRoutes.merchantEntry : null;
    }
    // A known guest goes to Merchant login keeping the original destination
    // (validated, so no open redirect). Restoring is not redirected; a
    // Customer is not redirected either: the screens show Access Denied and
    // the Customer session is left untouched.
    if (session.status == SessionStatus.guest) {
      return AppRoutes.merchantLoginPath(from: state.uri.toString());
    }
    return null;
  }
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
  // The profile and settings page belongs to the signed-in user (C8): a known
  // guest is sent to Login keeping the tenant context, exactly like
  // favorites.
  final isProfile = location == AppRoutes.profilePath(tenant);
  if (isProfile && session.status == SessionStatus.guest) {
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
