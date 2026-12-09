/// Admin domain models (IP-8 Phase 4). Field names come from the API
/// contract in `api/src/modules/admin` (TenantView, MembershipView, AuditView,
/// SystemStatusView, `Page<T>` and the step-up answer).
///
/// Parsing is strict: a body that does not match the contract is rejected
/// instead of partially trusted, and no admin value is ever invented. The
/// audit `detail` column is not part of the contract and is never read.
library;

String? _required(Object? value) =>
    value is String && value.isNotEmpty ? value : null;

String? _optional(Object? value) =>
    value is String && value.isNotEmpty ? value : null;

DateTime? _date(Object? value) =>
    value is String ? DateTime.tryParse(value) : null;

/// One tenant as the admin API returns it (S1, S2, S3).
class AdminTenant {
  const AdminTenant({
    required this.id,
    required this.code,
    required this.name,
    required this.status,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String code;
  final String name;

  /// The tenant status as stored: `ACTIVE` or `SUSPENDED`.
  final String status;
  final DateTime createdAt;
  final DateTime updatedAt;

  bool get isActive => status == 'ACTIVE';
  bool get isSuspended => status == 'SUSPENDED';

  static AdminTenant? tryParse(Object? json) {
    if (json is! Map<String, dynamic>) return null;
    final id = _required(json['id']);
    final code = _required(json['code']);
    final name = _required(json['name']);
    final status = _required(json['status']);
    final createdAt = _date(json['createdAt']);
    final updatedAt = _date(json['updatedAt']);
    if (id == null ||
        code == null ||
        name == null ||
        status == null ||
        createdAt == null ||
        updatedAt == null) {
      return null;
    }
    return AdminTenant(
      id: id,
      code: code,
      name: name,
      status: status,
      createdAt: createdAt,
      updatedAt: updatedAt,
    );
  }
}

/// One membership row (S4 grant answer).
class AdminMembership {
  const AdminMembership({
    required this.id,
    required this.tenantId,
    required this.userId,
    required this.role,
    required this.status,
  });

  final String id;
  final String tenantId;
  final String userId;
  final String role;
  final String status;

  static AdminMembership? tryParse(Object? json) {
    if (json is! Map<String, dynamic>) return null;
    final id = _required(json['id']);
    final tenantId = _required(json['tenantId']);
    final userId = _required(json['userId']);
    final role = _required(json['role']);
    final status = _required(json['status']);
    if (id == null || tenantId == null || userId == null) return null;
    if (role == null || status == null) return null;
    return AdminMembership(
      id: id,
      tenantId: tenantId,
      userId: userId,
      role: role,
      status: status,
    );
  }
}

/// One audit row as S5 returns it. `detail` is deliberately absent: the
/// operator sees who/what/when/outcome, never a stored payload.
class AdminAuditEntry {
  const AdminAuditEntry({
    required this.id,
    required this.occurredAt,
    required this.action,
    required this.outcome,
    this.actorUserId,
    this.actorRole,
    this.tenantId,
    this.targetType,
    this.targetId,
    this.requestId,
  });

  final String id;
  final DateTime occurredAt;
  final String action;

  /// `ALLOWED`, `REJECTED` or `FAILED`.
  final String outcome;
  final String? actorUserId;
  final String? actorRole;
  final String? tenantId;
  final String? targetType;
  final String? targetId;
  final String? requestId;

  bool get isAllowed => outcome == 'ALLOWED';
  bool get isRejected => outcome == 'REJECTED';
  bool get isFailed => outcome == 'FAILED';

  static AdminAuditEntry? tryParse(Object? json) {
    if (json is! Map<String, dynamic>) return null;
    final id = _required(json['id']);
    final occurredAt = _date(json['occurredAt']);
    final action = _required(json['action']);
    final outcome = _required(json['outcome']);
    if (id == null || occurredAt == null || action == null || outcome == null) {
      return null;
    }
    return AdminAuditEntry(
      id: id,
      occurredAt: occurredAt,
      action: action,
      outcome: outcome,
      actorUserId: _optional(json['actorUserId']),
      actorRole: _optional(json['actorRole']),
      tenantId: _optional(json['tenantId']),
      targetType: _optional(json['targetType']),
      targetId: _optional(json['targetId']),
      requestId: _optional(json['requestId']),
    );
  }
}

/// System status (S6): database readiness, the RLS canary and the mail
/// circuit state. No Gmail call is made for this answer.
class AdminSystemStatus {
  const AdminSystemStatus({
    required this.database,
    required this.rlsCanary,
    required this.mailStatus,
    this.mailReason,
  });

  /// `up` or `down`.
  final String database;

  /// `ok`, `failed` or `unknown`.
  final String rlsCanary;

  /// `OK` or `DEGRADED`.
  final String mailStatus;

  /// Why mail is degraded, when the API says so.
  final String? mailReason;

  bool get databaseUp => database == 'up';
  bool get mailOk => mailStatus == 'OK';

  static AdminSystemStatus? tryParse(Object? json) {
    if (json is! Map<String, dynamic>) return null;
    final database = _required(json['database']);
    final rlsCanary = _required(json['rlsCanary']);
    final mail = json['mail'];
    if (database == null || rlsCanary == null) return null;
    if (mail is! Map<String, dynamic>) return null;
    final mailStatus = _required(mail['status']);
    if (mailStatus == null) return null;
    return AdminSystemStatus(
      database: database,
      rlsCanary: rlsCanary,
      mailStatus: mailStatus,
      mailReason: _optional(mail['reason']),
    );
  }
}

/// A fresh D3 step-up window (password re-entry, at most five minutes).
class AdminStepUp {
  const AdminStepUp({required this.expiresAt, required this.validForSeconds});

  final DateTime expiresAt;
  final int validForSeconds;

  static AdminStepUp? tryParse(Object? json) {
    if (json is! Map<String, dynamic>) return null;
    final expiresAt = _date(json['expiresAt']);
    final validFor = json['validForSeconds'];
    if (expiresAt == null || validFor is! int || validFor <= 0) return null;
    return AdminStepUp(expiresAt: expiresAt, validForSeconds: validFor);
  }
}

/// One bounded page: `items` plus the opaque cursor of the next page.
class AdminPage<T> {
  const AdminPage({required this.items, this.nextCursor});

  final List<T> items;
  final String? nextCursor;

  bool get hasMore => nextCursor != null;

  static AdminPage<T>? tryParse<T>(Object? json, T? Function(Object?) item) {
    if (json is! Map<String, dynamic>) return null;
    final raw = json['items'];
    if (raw is! List<Object?>) return null;
    final items = <T>[];
    for (final entry in raw) {
      final parsed = item(entry);
      if (parsed == null) return null;
      items.add(parsed);
    }
    final cursor = json['nextCursor'];
    if (cursor != null && cursor is! String) return null;
    return AdminPage<T>(items: items, nextCursor: cursor as String?);
  }
}
