/// Admin area navigation policy (IP-8 Phase 4). Pure Dart so it can be
/// tested without a widget tree.
///
/// This is a UX and navigation boundary only. Every admin operation is
/// authorized by the backend on its own: a hidden entry, a client-side role
/// or this guard is never treated as a security control.
library;

/// The admin area root: S1 (tenants) plus the S5/S6 destinations.
const String adminHomeRoute = '/admin';

/// The admin sign-in entry. A normal login with no store context; the API
/// assigns the SUPER_ADMIN role to a flagged account.
const String adminLoginRoute = '/admin/login';

/// S2 (create a tenant).
const String adminTenantNewRoute = '/admin/tenants/new';

/// S5 (read the audit log).
const String adminAuditRoute = '/admin/audit';

/// S6 (system status).
const String adminStatusRoute = '/admin/status';

/// S4 (grant or revoke a Merchant membership) for one tenant.
String adminMembershipsPath(String tenantId) =>
    '/admin/tenants/${Uri.encodeComponent(tenantId)}/memberships';

/// The admin login route, keeping a validated return destination.
String adminLoginPath({String? from}) {
  final safe = safeAdminReturnPath(from);
  return safe == null
      ? adminLoginRoute
      : '$adminLoginRoute?from=${Uri.encodeComponent(safe)}';
}

/// Validates a post-login return destination for the Admin entry. Only
/// in-app admin paths are accepted: no scheme, no host, no
/// protocol-relative or backslash tricks, and never the login route itself.
/// Anything else yields null (the caller falls back to [adminHomeRoute]).
String? safeAdminReturnPath(String? from) {
  if (from == null || from.isEmpty || from.contains(r'\')) return null;
  if (from.startsWith('//') || from.contains('..')) return null;
  final uri = Uri.tryParse(from);
  if (uri == null || uri.hasScheme || uri.hasAuthority) return null;
  final path = uri.path;
  if (!isAdminLocation(path) || path == adminLoginRoute) return null;
  return from;
}

/// True for the admin area root and everything under it.
bool isAdminLocation(String location) =>
    location == adminHomeRoute || location.startsWith('$adminHomeRoute/');

/// The redirect target for an admin [location], or null to stay.
///
/// - A Super Admin never sees the login screen: it sends them to the area.
/// - A still-restoring session is not redirected at all: the screens show a
///   loading state until restoration resolves (no silent downgrade, and no
///   redirect loop while the answer is unknown).
/// - A guest is sent to the admin login with the original destination kept.
/// - An ordinary signed-in user (Customer or Merchant) is NOT redirected:
///   the screens show Access Denied and the session is left untouched, the
///   same convention the Merchant subtree already uses. Redirecting them
///   here would either bounce them back (a loop) or sign them out, and
///   neither is the app's decision to make.
String? adminRouteRedirect({
  required bool restoring,
  required bool guest,
  required bool superAdmin,
  required String location,
  required String fullUri,
}) {
  if (location == adminLoginRoute) return superAdmin ? adminHomeRoute : null;
  if (restoring) return null;
  if (guest) return adminLoginPath(from: fullUri);
  return null;
}
