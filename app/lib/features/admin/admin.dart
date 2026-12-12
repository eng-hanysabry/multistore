/// Barrel for the admin feature (IP-8 Phase 4). Other features, core routing
/// and the app shell reach this feature only through this file (boundary
/// rule).
library;

export 'package:multistore_app/features/admin/application/admin_providers.dart';
export 'package:multistore_app/features/admin/domain/admin_failure.dart';
export 'package:multistore_app/features/admin/domain/admin_models.dart';
export 'package:multistore_app/features/admin/domain/admin_repository.dart';
export 'package:multistore_app/features/admin/domain/admin_route_policy.dart';
export 'package:multistore_app/features/admin/presentation/admin_audit_screen.dart';
export 'package:multistore_app/features/admin/presentation/admin_memberships_screen.dart';
export 'package:multistore_app/features/admin/presentation/admin_status_screen.dart';
export 'package:multistore_app/features/admin/presentation/admin_tenant_create_screen.dart';
export 'package:multistore_app/features/admin/presentation/admin_tenants_screen.dart';
