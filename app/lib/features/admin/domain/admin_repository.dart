import 'package:multistore_app/features/admin/domain/admin_models.dart';

/// Admin operations S1-S6 against the API contract (spec 19.3). Every method
/// throws an [AppError] from core/error; the admin codes are mapped by
/// `adminFailureFrom`. The backend authorizes every call on its own: nothing
/// here decides what the caller may do.
abstract class AdminRepository {
  /// S1: list tenants, bounded by the server (default 50, maximum 100).
  Future<AdminPage<AdminTenant>> listTenants({int limit, String? cursor});

  /// S2: provision a tenant. The code is the public store code.
  Future<AdminTenant> createTenant({
    required String code,
    required String name,
  });

  /// S3: suspend or reactivate a tenant. Requires a fresh step-up.
  Future<AdminTenant> setTenantStatus({
    required String tenantId,
    required String status,
  });

  /// S4: grant a Merchant membership for an explicit tenant. Requires a
  /// fresh step-up.
  Future<AdminMembership> grantMembership({
    required String tenantId,
    required String userId,
    String role,
  });

  /// S4: revoke a Merchant membership. Requires a fresh step-up.
  Future<void> revokeMembership({
    required String tenantId,
    required String userId,
  });

  /// S5: read the audit log, newest first, with server-side filters.
  Future<AdminPage<AdminAuditEntry>> listAuditLog({
    int limit,
    String? cursor,
    String? actorUserId,
    String? tenantId,
    String? action,
    String? outcome,
    DateTime? from,
    DateTime? to,
  });

  /// S6: database readiness, RLS canary and mail status. No Gmail call.
  Future<AdminSystemStatus> systemStatus();

  /// D3: verify the caller's password and open a fresh step-up window.
  Future<AdminStepUp> stepUp({required String password});
}
