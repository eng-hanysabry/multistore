import 'package:flutter_test/flutter_test.dart';
import 'package:multistore_app/core/routing/app_router.dart';

void main() {
  group('safeMerchantReturnPath', () {
    for (final ok in [
      '/m',
      '/m/stores',
      '/m/acme',
      '/m/acme?x=1',
      '/m/stores?access=revoked',
    ]) {
      test('accepts $ok', () => expect(safeMerchantReturnPath(ok), ok));
    }
    for (final bad in <String?>[
      null,
      '',
      'https://evil.example/m',
      'http://evil.example',
      '//evil.example/m',
      r'/m\evil',
      '/m/../t/x',
      '/t/acme',
      '/',
      '/m/login',
      '/mx',
      'm/acme',
      'javascript:alert(1)',
      '/a/m/acme',
      'mailto:a@b.c',
    ]) {
      test('rejects $bad', () => expect(safeMerchantReturnPath(bad), isNull));
    }
  });

  group('route builders', () {
    test('merchantStorePath encodes the code', () {
      expect(AppRoutes.merchantStorePath('acme'), '/m/acme');
      expect(AppRoutes.merchantStorePath('a b/c'), '/m/a%20b%2Fc');
    });
    test('login path without from', () {
      expect(AppRoutes.merchantLoginPath(), '/m/login');
    });
    test('login path keeps a valid from', () {
      expect(
        AppRoutes.merchantLoginPath(from: '/m/acme'),
        '/m/login?from=%2Fm%2Facme',
      );
    });
    test('login path drops an unsafe from', () {
      expect(
        AppRoutes.merchantLoginPath(from: 'https://evil.example'),
        '/m/login',
      );
      expect(AppRoutes.merchantLoginPath(from: '//evil.example'), '/m/login');
    });
    test('constants', () {
      expect(AppRoutes.merchantEntry, '/m');
      expect(AppRoutes.merchantStores, '/m/stores');
      expect(AppRoutes.merchantStoresRevokedPath, '/m/stores?access=revoked');
    });
  });
}
