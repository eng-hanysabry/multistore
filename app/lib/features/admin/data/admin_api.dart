import 'package:multistore_app/core/network/api_client.dart';

/// Thin transport for the admin endpoints (IP-8 Phase 4) over the shared
/// [ApiClient]. Paths, bodies and query keys come from
/// `api/src/modules/admin/presentation/*.controller.ts`; the API parses them
/// strictly, so nothing extra is ever sent.
class AdminApi {
  AdminApi(this._client);

  final ApiClient _client;

  static const _tenants = '/admin/tenants';
  static const _audit = '/admin/audit-log';
  static const _status = '/admin/status';
  static const _stepUp = '/admin/step-up';

  String _tenant(String tenantId) =>
      '$_tenants/${Uri.encodeComponent(tenantId)}';

  String _memberships(String tenantId) => '${_tenant(tenantId)}/memberships';

  /// S1.
  Future<Map<String, dynamic>> listTenants({
    required int limit,
    String? cursor,
  }) => _client.getJson(
    _tenants,
    queryParameters: {
      'limit': '$limit',
      'cursor': ?cursor,
    },
  );

  /// S2.
  Future<Map<String, dynamic>> createTenant({
    required String code,
    required String name,
  }) => _client.postJson(_tenants, {'code': code, 'name': name});

  /// S3.
  Future<Map<String, dynamic>> setTenantStatus({
    required String tenantId,
    required String status,
  }) => _client.patchJson(_tenant(tenantId), {'status': status});

  /// S4 grant.
  Future<Map<String, dynamic>> grantMembership({
    required String tenantId,
    required String userId,
    required String role,
  }) => _client.postJson(_memberships(tenantId), {
    'userId': userId,
    'role': role,
  });

  /// S4 revoke.
  Future<void> revokeMembership({
    required String tenantId,
    required String userId,
  }) => _client.deleteNoContent(
    '${_memberships(tenantId)}/${Uri.encodeComponent(userId)}',
  );

  /// S5. Only the filters the API accepts are sent, and only when set.
  Future<Map<String, dynamic>> listAuditLog({
    required int limit,
    String? cursor,
    String? actorUserId,
    String? tenantId,
    String? action,
    String? outcome,
    DateTime? from,
    DateTime? to,
  }) => _client.getJson(
    _audit,
    queryParameters: {
      'limit': '$limit',
      'cursor': ?cursor,
      'actorUserId': ?actorUserId,
      'tenantId': ?tenantId,
      'action': ?action,
      'outcome': ?outcome,
      if (from != null) 'from': from.toUtc().toIso8601String(),
      if (to != null) 'to': to.toUtc().toIso8601String(),
    },
  );

  /// S6.
  Future<Map<String, dynamic>> systemStatus() => _client.getJson(_status);

  /// D3 step-up.
  Future<Map<String, dynamic>> stepUp({required String password}) =>
      _client.postJson(_stepUp, {'password': password});
}
