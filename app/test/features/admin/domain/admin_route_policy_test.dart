import 'package:flutter_test/flutter_test.dart';
import 'package:multistore_app/features/admin/admin.dart';

void main() {
  group('admin area location', () {
    test('the root and its children are admin locations', () {
      expect(isAdminLocation('/admin'), isTrue);
      expect(isAdminLocation('/admin/audit'), isTrue);
      expect(isAdminLocation('/admin/login'), isTrue);
    });

    test('other areas are not admin locations', () {
      expect(isAdminLocation('/'), isFalse);
      expect(isAdminLocation('/administrator'), isFalse);
      expect(isAdminLocation('/m/stores'), isFalse);
      expect(isAdminLocation('/t/acme'), isFalse);
    });
  });

  group('return path validation', () {
    test('keeps in-app admin destinations', () {
      expect(safeAdminReturnPath('/admin'), '/admin');
      expect(
        safeAdminReturnPath('/admin/audit?outcome=REJECTED'),
        '/admin/audit?outcome=REJECTED',
      );
    });

    test('rejects the login route, other areas and external targets', () {
      expect(safeAdminReturnPath('/admin/login'), isNull);
      expect(safeAdminReturnPath('/t/acme'), isNull);
      expect(safeAdminReturnPath('https://evil.test/admin'), isNull);
      expect(safeAdminReturnPath('//evil.test/admin'), isNull);
      expect(safeAdminReturnPath(r'/admin\..\admin'), isNull);
      expect(safeAdminReturnPath('/admin/../m'), isNull);
      expect(safeAdminReturnPath(''), isNull);
      expect(safeAdminReturnPath(null), isNull);
    });

    test('the login path carries only a validated destination', () {
      expect(adminLoginPath(), adminLoginRoute);
      expect(adminLoginPath(from: '/admin/login'), adminLoginRoute);
      expect(
        adminLoginPath(from: '/admin/audit'),
        '$adminLoginRoute?from=%2Fadmin%2Faudit',
      );
    });
  });

  group('route guard', () {
    String? redirect({
      bool restoring = false,
      bool guest = false,
      bool superAdmin = false,
      String location = adminHomeRoute,
      String? uri,
    }) => adminRouteRedirect(
      restoring: restoring,
      guest: guest,
      superAdmin: superAdmin,
      location: location,
      fullUri: uri ?? location,
    );

    test('a guest is sent to the admin login keeping the destination', () {
      expect(
        redirect(guest: true, location: adminAuditRoute),
        '$adminLoginRoute?from=%2Fadmin%2Faudit',
      );
    });

    test('a restoring session is never redirected', () {
      expect(redirect(restoring: true, location: adminAuditRoute), isNull);
      expect(redirect(restoring: true, location: adminLoginRoute), isNull);
    });

    test('an ordinary signed-in user is not redirected (no loop)', () {
      expect(redirect(location: adminHomeRoute), isNull);
      expect(redirect(location: adminStatusRoute), isNull);
    });

    test('a Super Admin at the login route goes to the area', () {
      expect(
        redirect(superAdmin: true, location: adminLoginRoute),
        adminHomeRoute,
      );
    });

    test('a Super Admin stays where they are inside the area', () {
      expect(redirect(superAdmin: true, location: adminAuditRoute), isNull);
    });

    test('a guest at the login route stays there', () {
      expect(redirect(guest: true, location: adminLoginRoute), isNull);
    });

    test('a destination with a query survives the login redirect', () {
      expect(
        redirect(
          guest: true,
          location: adminAuditRoute,
          uri: '$adminAuditRoute?outcome=ALLOWED',
        ),
        '$adminLoginRoute?from=%2Fadmin%2Faudit%3Foutcome%3DALLOWED',
      );
    });
  });
}
