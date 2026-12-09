import 'package:flutter_test/flutter_test.dart';
import 'package:multistore_app/core/config/environment.dart';
import 'package:multistore_app/core/error/app_error.dart';
import 'package:multistore_app/core/network/api_client.dart';
import 'package:multistore_app/core/network/dio_factory.dart';
import 'package:multistore_app/features/admin/data/admin_api.dart';
import 'package:multistore_app/features/admin/data/admin_repository_impl.dart';
import 'package:multistore_app/features/admin/domain/admin_repository.dart';

import '../../../helpers/fake_http_adapter.dart';

/// IP-8 Phase 4: the admin transport against the real endpoint contracts
/// (S1-S6 plus D3 step-up). Request shapes are asserted field by field,
/// because the API rejects unknown keys instead of ignoring them.
void main() {
  late FakeHttpAdapter adapter;
  late AdminRepository repo;

  const tenantId = '11111111-1111-1111-1111-111111111111';
  const userId = '22222222-2222-2222-2222-222222222222';

  Map<String, Object?> tenantJson({
    String id = tenantId,
    String status = 'ACTIVE',
  }) => {
    'id': id,
    'code': 'acme',
    'name': 'Acme',
    'status': status,
    'createdAt': '2026-12-09T10:00:00.000Z',
    'updatedAt': '2026-12-09T10:00:00.000Z',
  };

  setUp(() {
    adapter = FakeHttpAdapter();
    final dio = buildDio(const Environment(apiBaseUrl: 'https://api.test'));
    dio.httpClientAdapter = adapter;
    repo = AdminRepositoryImpl(AdminApi(ApiClient(dio)));
  });

  group('S1 list tenants', () {
    test('sends a bounded limit and parses the page', () async {
      adapter.onGet(
        '/admin/tenants',
        FakeResponse(200, {
          'items': [tenantJson()],
          'nextCursor': '2026-12-09T10:00:00.000Z|$tenantId',
        }),
      );
      final page = await repo.listTenants();
      expect(page.items.single.code, 'acme');
      expect(page.items.single.isActive, isTrue);
      expect(page.nextCursor, '2026-12-09T10:00:00.000Z|$tenantId');
      expect(adapter.requests.single.queryParameters, {'limit': '50'});
    });

    test('carries the cursor when one is given', () async {
      adapter.onGet(
        '/admin/tenants',
        const FakeResponse(200, {'items': <Object?>[], 'nextCursor': null}),
      );
      final page = await repo.listTenants(cursor: 'c1');
      expect(page.items, isEmpty);
      expect(page.hasMore, isFalse);
      expect(adapter.requests.single.queryParameters, {
        'limit': '50',
        'cursor': 'c1',
      });
    });

    test('a row that does not match the contract is rejected', () async {
      adapter.onGet(
        '/admin/tenants',
        const FakeResponse(200, {
          'items': [
            {'id': 'x'},
          ],
          'nextCursor': null,
        }),
      );
      await expectLater(repo.listTenants(), throwsA(isA<InvalidDataError>()));
    });
  });

  group('S2 create tenant', () {
    test('posts exactly code and name', () async {
      adapter.onPost('/admin/tenants', FakeResponse(201, tenantJson()));
      final tenant = await repo.createTenant(code: 'acme', name: 'Acme');
      expect(tenant.name, 'Acme');
      expect(adapter.bodiesSeen.single, {'code': 'acme', 'name': 'Acme'});
    });
  });

  group('S3 tenant status', () {
    test('patches the tenant from the path with only the status', () async {
      adapter.onPatch(
        '/admin/tenants/$tenantId',
        FakeResponse(200, tenantJson(status: 'SUSPENDED')),
      );
      final tenant = await repo.setTenantStatus(
        tenantId: tenantId,
        status: 'SUSPENDED',
      );
      expect(tenant.isSuspended, isTrue);
      expect(adapter.methods.single, 'PATCH');
      expect(adapter.bodiesSeen.single, {'status': 'SUSPENDED'});
    });

    test('a step-up refusal keeps its own code', () async {
      adapter.onPatch(
        '/admin/tenants/$tenantId',
        const FakeResponse(403, {
          'code': 'STEP_UP_REQUIRED',
          'message': 'Re-enter your password to continue.',
        }),
      );
      await expectLater(
        repo.setTenantStatus(tenantId: tenantId, status: 'SUSPENDED'),
        throwsA(
          isA<ApiError>().having((e) => e.code, 'code', 'STEP_UP_REQUIRED'),
        ),
      );
    });
  });

  group('S4 memberships', () {
    test('grant posts userId and role to the tenant path', () async {
      adapter.onPost(
        '/admin/tenants/$tenantId/memberships',
        const FakeResponse(200, {
          'id': '33333333-3333-3333-3333-333333333333',
          'tenantId': tenantId,
          'userId': userId,
          'role': 'MERCHANT',
          'status': 'ACTIVE',
        }),
      );
      final membership = await repo.grantMembership(
        tenantId: tenantId,
        userId: userId,
      );
      expect(membership.userId, userId);
      expect(adapter.bodiesSeen.single, {
        'userId': userId,
        'role': 'MERCHANT',
      });
    });

    test('revoke deletes the membership of that user', () async {
      adapter.onDelete(
        '/admin/tenants/$tenantId/memberships/$userId',
        const FakeResponse(204, <String, Object?>{}),
      );
      await repo.revokeMembership(tenantId: tenantId, userId: userId);
      expect(adapter.methods.single, 'DELETE');
    });
  });

  group('S5 audit log', () {
    test('sends only the filters that are set', () async {
      adapter.onGet(
        '/admin/audit-log',
        const FakeResponse(200, {'items': <Object?>[], 'nextCursor': null}),
      );
      await repo.listAuditLog(outcome: 'REJECTED', action: 'ADMIN_TENANT_LIST');
      expect(adapter.requests.single.queryParameters, {
        'limit': '50',
        'action': 'ADMIN_TENANT_LIST',
        'outcome': 'REJECTED',
      });
    });

    test('parses a row without a detail field', () async {
      adapter.onGet(
        '/admin/audit-log',
        const FakeResponse(200, {
          'items': [
            {
              'id': '44444444-4444-4444-4444-444444444444',
              'occurredAt': '2026-12-09T10:00:00.000Z',
              'actorUserId': userId,
              'actorRole': 'SUPER_ADMIN',
              'action': 'ADMIN_TENANT_LIST',
              'tenantId': null,
              'targetType': null,
              'targetId': null,
              'outcome': 'ALLOWED',
              'requestId': 'req-1',
            },
          ],
          'nextCursor': null,
        }),
      );
      final page = await repo.listAuditLog();
      final entry = page.items.single;
      expect(entry.action, 'ADMIN_TENANT_LIST');
      expect(entry.isAllowed, isTrue);
      expect(entry.tenantId, isNull);
    });
  });

  group('S6 system status', () {
    test('parses database, canary and mail', () async {
      adapter.onGet(
        '/admin/status',
        const FakeResponse(200, {
          'database': 'up',
          'rlsCanary': 'ok',
          'mail': {'status': 'DEGRADED', 'reason': 'daily_limit'},
        }),
      );
      final status = await repo.systemStatus();
      expect(status.databaseUp, isTrue);
      expect(status.mailOk, isFalse);
      expect(status.mailReason, 'daily_limit');
    });

    test('a 503 stays distinguishable from a generic failure', () async {
      adapter.onGet(
        '/admin/status',
        const FakeResponse(503, {
          'code': 'UNAVAILABLE',
          'message': 'The request could not be completed. Try again.',
        }),
      );
      await expectLater(
        repo.systemStatus(),
        throwsA(
          isA<ApiError>()
              .having((e) => e.status, 'status', 503)
              .having((e) => e.code, 'code', 'UNAVAILABLE'),
        ),
      );
    });
  });

  group('D3 step-up', () {
    test('posts the password alone and parses the window', () async {
      adapter.onPost(
        '/admin/step-up',
        const FakeResponse(200, {
          'expiresAt': '2026-12-09T10:05:00.000Z',
          'validForSeconds': 300,
        }),
      );
      final window = await repo.stepUp(password: 'correct horse');
      expect(window.validForSeconds, 300);
      expect(adapter.bodiesSeen.single, {'password': 'correct horse'});
    });
  });
}
