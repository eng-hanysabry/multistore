import 'package:multistore_app/core/error/app_error.dart';
import 'package:multistore_app/features/admin/data/admin_api.dart';
import 'package:multistore_app/features/admin/domain/admin_models.dart';
import 'package:multistore_app/features/admin/domain/admin_repository.dart';

/// [AdminRepository] over the shared [AdminApi]. A body that does not match
/// the contract becomes [InvalidDataError] here, so the presentation layer
/// never sees a partially parsed admin record.
class AdminRepositoryImpl implements AdminRepository {
  AdminRepositoryImpl(this._api);

  final AdminApi _api;

  @override
  Future<AdminPage<AdminTenant>> listTenants({
    int limit = 50,
    String? cursor,
  }) async {
    final page = AdminPage.tryParse(
      await _api.listTenants(limit: limit, cursor: cursor),
      AdminTenant.tryParse,
    );
    if (page == null) throw const InvalidDataError();
    return page;
  }

  @override
  Future<AdminTenant> createTenant({
    required String code,
    required String name,
  }) async {
    final tenant = AdminTenant.tryParse(
      await _api.createTenant(code: code, name: name),
    );
    if (tenant == null) throw const InvalidDataError();
    return tenant;
  }

  @override
  Future<AdminTenant> setTenantStatus({
    required String tenantId,
    required String status,
  }) async {
    final tenant = AdminTenant.tryParse(
      await _api.setTenantStatus(tenantId: tenantId, status: status),
    );
    if (tenant == null) throw const InvalidDataError();
    return tenant;
  }

  @override
  Future<AdminMembership> grantMembership({
    required String tenantId,
    required String userId,
    String role = 'MERCHANT',
  }) async {
    final membership = AdminMembership.tryParse(
      await _api.grantMembership(
        tenantId: tenantId,
        userId: userId,
        role: role,
      ),
    );
    if (membership == null) throw const InvalidDataError();
    return membership;
  }

  @override
  Future<void> revokeMembership({
    required String tenantId,
    required String userId,
  }) => _api.revokeMembership(tenantId: tenantId, userId: userId);

  @override
  Future<AdminPage<AdminAuditEntry>> listAuditLog({
    int limit = 50,
    String? cursor,
    String? actorUserId,
    String? tenantId,
    String? action,
    String? outcome,
    DateTime? from,
    DateTime? to,
  }) async {
    final page = AdminPage.tryParse(
      await _api.listAuditLog(
        limit: limit,
        cursor: cursor,
        actorUserId: actorUserId,
        tenantId: tenantId,
        action: action,
        outcome: outcome,
        from: from,
        to: to,
      ),
      AdminAuditEntry.tryParse,
    );
    if (page == null) throw const InvalidDataError();
    return page;
  }

  @override
  Future<AdminSystemStatus> systemStatus() async {
    final status = AdminSystemStatus.tryParse(await _api.systemStatus());
    if (status == null) throw const InvalidDataError();
    return status;
  }

  @override
  Future<AdminStepUp> stepUp({required String password}) async {
    final window = AdminStepUp.tryParse(await _api.stepUp(password: password));
    if (window == null) throw const InvalidDataError();
    return window;
  }
}
