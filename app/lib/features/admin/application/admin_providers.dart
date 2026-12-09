import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:multistore_app/core/error/app_error.dart';
import 'package:multistore_app/core/network/providers.dart';
import 'package:multistore_app/features/admin/data/admin_api.dart';
import 'package:multistore_app/features/admin/data/admin_repository_impl.dart';
import 'package:multistore_app/features/admin/domain/admin_failure.dart';
import 'package:multistore_app/features/admin/domain/admin_models.dart';
import 'package:multistore_app/features/admin/domain/admin_repository.dart';

/// Admin operations over the SHARED ApiClient and session (IP-8 Phase 4).
/// Every call carries the session token; the backend authorizes each one.
final Provider<AdminRepository> adminRepositoryProvider =
    Provider<AdminRepository>(
      (ref) => AdminRepositoryImpl(AdminApi(ref.watch(apiClientProvider))),
    );

/// Maps any thrown error to an [AdminFailure]; a non-AppError can only come
/// from a programming mistake, so it is reported as unexpected rather than
/// shown.
AdminFailure adminFailureOf(Object error) =>
    error is AppError ? adminFailureFrom(error) : const AdminFailure(
      AdminFailureKind.unexpected,
    );

/// One bounded page of a server-paginated list (S1, S5).
enum AdminListStatus { loading, ready, error, denied }

class AdminTenantsState {
  const AdminTenantsState({
    required this.status,
    this.tenants = const <AdminTenant>[],
    this.failure,
    this.nextCursor,
    this.loadingMore = false,
  });

  const AdminTenantsState.loading() : this(status: AdminListStatus.loading);

  final AdminListStatus status;
  final List<AdminTenant> tenants;
  final AdminFailure? failure;
  final String? nextCursor;
  final bool loadingMore;

  bool get hasMore => nextCursor != null;

  AdminTenantsState copyWith({
    AdminListStatus? status,
    List<AdminTenant>? tenants,
    AdminFailure? failure,
    bool clearFailure = false,
    String? nextCursor,
    bool clearCursor = false,
    bool? loadingMore,
  }) => AdminTenantsState(
    status: status ?? this.status,
    tenants: tenants ?? this.tenants,
    failure: clearFailure ? null : (failure ?? this.failure),
    nextCursor: clearCursor ? null : (nextCursor ?? this.nextCursor),
    loadingMore: loadingMore ?? this.loadingMore,
  );
}

/// S1: the tenant list, newest page first, bounded by the server.
class AdminTenantsNotifier extends Notifier<AdminTenantsState> {
  @override
  AdminTenantsState build() {
    Future<void>.microtask(refresh);
    return const AdminTenantsState.loading();
  }

  AdminRepository get _repo => ref.read(adminRepositoryProvider);

  Future<void> refresh() async {
    state = state.copyWith(status: AdminListStatus.loading, clearFailure: true);
    try {
      final page = await _repo.listTenants();
      if (!ref.mounted) return;
      state = AdminTenantsState(
        status: AdminListStatus.ready,
        tenants: page.items,
        nextCursor: page.nextCursor,
      );
    } catch (error) {
      if (!ref.mounted) return;
      final failure = adminFailureOf(error);
      state = state.copyWith(
        status: failure.isAccessLoss
            ? AdminListStatus.denied
            : AdminListStatus.error,
        failure: failure,
      );
    }
  }

  /// Appends the next page. A duplicate tap while a page is loading is
  /// ignored, and a failure keeps the rows already shown.
  Future<void> loadMore() async {
    final cursor = state.nextCursor;
    if (cursor == null || state.loadingMore) return;
    state = state.copyWith(loadingMore: true, clearFailure: true);
    try {
      final page = await _repo.listTenants(cursor: cursor);
      if (!ref.mounted) return;
      state = state.copyWith(
        status: AdminListStatus.ready,
        tenants: [...state.tenants, ...page.items],
        nextCursor: page.nextCursor,
        clearCursor: page.nextCursor == null,
        loadingMore: false,
      );
    } catch (error) {
      if (!ref.mounted) return;
      state = state.copyWith(
        failure: adminFailureOf(error),
        loadingMore: false,
      );
    }
  }

  /// S3: replace one tenant with the server's answer after a status change.
  void replace(AdminTenant tenant) {
    final updated = [
      for (final existing in state.tenants)
        if (existing.id == tenant.id) tenant else existing,
    ];
    state = state.copyWith(tenants: updated);
  }

  /// S2: prepend a freshly created tenant (the server returns it).
  void insert(AdminTenant tenant) {
    state = state.copyWith(tenants: [tenant, ...state.tenants]);
  }
}

final NotifierProvider<AdminTenantsNotifier, AdminTenantsState>
adminTenantsProvider =
    NotifierProvider<AdminTenantsNotifier, AdminTenantsState>(
      AdminTenantsNotifier.new,
    );

/// S5 filters. Only what the API accepts, and only when set.
class AdminAuditFilter {
  const AdminAuditFilter({
    this.actorUserId,
    this.tenantId,
    this.action,
    this.outcome,
  });

  final String? actorUserId;
  final String? tenantId;
  final String? action;
  final String? outcome;

  AdminAuditFilter copyWith({
    String? actorUserId,
    String? tenantId,
    String? action,
    String? outcome,
    bool clearActor = false,
    bool clearTenant = false,
    bool clearAction = false,
    bool clearOutcome = false,
  }) => AdminAuditFilter(
    actorUserId: clearActor ? null : (actorUserId ?? this.actorUserId),
    tenantId: clearTenant ? null : (tenantId ?? this.tenantId),
    action: clearAction ? null : (action ?? this.action),
    outcome: clearOutcome ? null : (outcome ?? this.outcome),
  );

  bool get isEmpty =>
      actorUserId == null && tenantId == null && action == null &&
      outcome == null;
}

class AdminAuditState {
  const AdminAuditState({
    required this.status,
    this.entries = const <AdminAuditEntry>[],
    this.failure,
    this.nextCursor,
    this.loadingMore = false,
    this.filter = const AdminAuditFilter(),
  });

  const AdminAuditState.loading() : this(status: AdminListStatus.loading);

  final AdminListStatus status;
  final List<AdminAuditEntry> entries;
  final AdminFailure? failure;
  final String? nextCursor;
  final bool loadingMore;
  final AdminAuditFilter filter;

  bool get hasMore => nextCursor != null;

  AdminAuditState copyWith({
    AdminListStatus? status,
    List<AdminAuditEntry>? entries,
    AdminFailure? failure,
    bool clearFailure = false,
    String? nextCursor,
    bool clearCursor = false,
    bool? loadingMore,
    AdminAuditFilter? filter,
  }) => AdminAuditState(
    status: status ?? this.status,
    entries: entries ?? this.entries,
    failure: clearFailure ? null : (failure ?? this.failure),
    nextCursor: clearCursor ? null : (nextCursor ?? this.nextCursor),
    loadingMore: loadingMore ?? this.loadingMore,
    filter: filter ?? this.filter,
  );
}

/// S5: the audit log. Reading it is itself an audited admin action, so the
/// screen reloads on demand rather than polling.
class AdminAuditNotifier extends Notifier<AdminAuditState> {
  @override
  AdminAuditState build() {
    Future<void>.microtask(refresh);
    return const AdminAuditState.loading();
  }

  AdminRepository get _repo => ref.read(adminRepositoryProvider);

  Future<void> refresh() async {
    state = state.copyWith(status: AdminListStatus.loading, clearFailure: true);
    final filter = state.filter;
    try {
      final page = await _repo.listAuditLog(
        actorUserId: filter.actorUserId,
        tenantId: filter.tenantId,
        action: filter.action,
        outcome: filter.outcome,
      );
      if (!ref.mounted) return;
      state = AdminAuditState(
        status: AdminListStatus.ready,
        entries: page.items,
        nextCursor: page.nextCursor,
        filter: filter,
      );
    } catch (error) {
      if (!ref.mounted) return;
      final failure = adminFailureOf(error);
      state = state.copyWith(
        status: failure.isAccessLoss
            ? AdminListStatus.denied
            : AdminListStatus.error,
        failure: failure,
      );
    }
  }

  Future<void> applyFilter(AdminAuditFilter filter) async {
    state = state.copyWith(filter: filter);
    await refresh();
  }

  Future<void> loadMore() async {
    final cursor = state.nextCursor;
    if (cursor == null || state.loadingMore) return;
    final filter = state.filter;
    state = state.copyWith(loadingMore: true, clearFailure: true);
    try {
      final page = await _repo.listAuditLog(
        cursor: cursor,
        actorUserId: filter.actorUserId,
        tenantId: filter.tenantId,
        action: filter.action,
        outcome: filter.outcome,
      );
      if (!ref.mounted) return;
      state = state.copyWith(
        status: AdminListStatus.ready,
        entries: [...state.entries, ...page.items],
        nextCursor: page.nextCursor,
        clearCursor: page.nextCursor == null,
        loadingMore: false,
      );
    } catch (error) {
      if (!ref.mounted) return;
      state = state.copyWith(
        failure: adminFailureOf(error),
        loadingMore: false,
      );
    }
  }
}

final NotifierProvider<AdminAuditNotifier, AdminAuditState> adminAuditProvider =
    NotifierProvider<AdminAuditNotifier, AdminAuditState>(
      AdminAuditNotifier.new,
    );

/// S6: system status, loaded on entry and on an explicit retry only.
class AdminStatusState {
  const AdminStatusState({required this.status, this.value, this.failure});

  const AdminStatusState.loading() : this(status: AdminListStatus.loading);

  final AdminListStatus status;
  final AdminSystemStatus? value;
  final AdminFailure? failure;
}

class AdminStatusNotifier extends Notifier<AdminStatusState> {
  @override
  AdminStatusState build() {
    Future<void>.microtask(refresh);
    return const AdminStatusState.loading();
  }

  Future<void> refresh() async {
    state = const AdminStatusState.loading();
    try {
      final value = await ref.read(adminRepositoryProvider).systemStatus();
      if (!ref.mounted) return;
      state = AdminStatusState(status: AdminListStatus.ready, value: value);
    } catch (error) {
      if (!ref.mounted) return;
      final failure = adminFailureOf(error);
      state = AdminStatusState(
        status: failure.isAccessLoss
            ? AdminListStatus.denied
            : AdminListStatus.error,
        failure: failure,
      );
    }
  }
}

final NotifierProvider<AdminStatusNotifier, AdminStatusState>
adminStatusProvider =
    NotifierProvider<AdminStatusNotifier, AdminStatusState>(
      AdminStatusNotifier.new,
    );

/// One write result: [failure] is null only when the server confirmed it.
class AdminWriteResult {
  const AdminWriteResult.ok([this.value]) : failure = null;
  const AdminWriteResult.failed(AdminFailure this.failure) : value = null;

  final AdminFailure? failure;
  final AdminTenant? value;

  bool get ok => failure == null;
}

/// D3 step-up plus the writes it protects (S3, S4). The screen asks for the
/// password, calls [stepUp], then repeats the write; a write that still
/// answers STEP_UP_REQUIRED (the window expired in between) reports
/// `needsStepUp` and the screen asks again once.
class AdminActionsNotifier extends Notifier<bool> {
  /// True while a step-up or a protected write is in flight.
  @override
  bool build() => false;

  AdminRepository get _repo => ref.read(adminRepositoryProvider);

  Future<AdminFailure?> stepUp(String password) async {
    if (state) return null;
    state = true;
    try {
      await _repo.stepUp(password: password);
      return null;
    } catch (error) {
      return adminFailureOf(error);
    } finally {
      if (ref.mounted) state = false;
    }
  }

  Future<AdminWriteResult> setTenantStatus({
    required String tenantId,
    required String status,
  }) async {
    if (state) {
      return const AdminWriteResult.failed(
        AdminFailure(AdminFailureKind.unexpected),
      );
    }
    state = true;
    try {
      final tenant = await _repo.setTenantStatus(
        tenantId: tenantId,
        status: status,
      );
      ref.read(adminTenantsProvider.notifier).replace(tenant);
      return AdminWriteResult.ok(tenant);
    } catch (error) {
      return AdminWriteResult.failed(adminFailureOf(error));
    } finally {
      if (ref.mounted) state = false;
    }
  }

  Future<AdminWriteResult> createTenant({
    required String code,
    required String name,
  }) async {
    if (state) {
      return const AdminWriteResult.failed(
        AdminFailure(AdminFailureKind.unexpected),
      );
    }
    state = true;
    try {
      final tenant = await _repo.createTenant(code: code, name: name);
      ref.read(adminTenantsProvider.notifier).insert(tenant);
      return AdminWriteResult.ok(tenant);
    } catch (error) {
      return AdminWriteResult.failed(adminFailureOf(error));
    } finally {
      if (ref.mounted) state = false;
    }
  }

  Future<AdminFailure?> grantMembership({
    required String tenantId,
    required String userId,
  }) async {
    if (state) return const AdminFailure(AdminFailureKind.unexpected);
    state = true;
    try {
      await _repo.grantMembership(tenantId: tenantId, userId: userId);
      return null;
    } catch (error) {
      return adminFailureOf(error);
    } finally {
      if (ref.mounted) state = false;
    }
  }

  Future<AdminFailure?> revokeMembership({
    required String tenantId,
    required String userId,
  }) async {
    if (state) return const AdminFailure(AdminFailureKind.unexpected);
    state = true;
    try {
      await _repo.revokeMembership(tenantId: tenantId, userId: userId);
      return null;
    } catch (error) {
      return adminFailureOf(error);
    } finally {
      if (ref.mounted) state = false;
    }
  }
}

final NotifierProvider<AdminActionsNotifier, bool> adminActionsProvider =
    NotifierProvider<AdminActionsNotifier, bool>(AdminActionsNotifier.new);
