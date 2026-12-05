import 'package:flutter_test/flutter_test.dart';

import '../../tool/boundaries.dart';

List<String> rules(Map<String, String> files) =>
    checkBoundaries(files).map((v) => v.rule).toList();

void main() {
  test(
    'domain must not import presentation code or platform storage (M0G)',
    () {
      expect(
        rules({
          'lib/features/catalog/domain/a.dart': "import 'package:multistore_app/features/catalog/presentation/s.dart';\n",
          'lib/features/catalog/domain/b.dart':
              "import '../presentation/s.dart';\n",
          'lib/features/catalog/domain/c.dart': "import 'package:flutter_secure_storage/flutter_secure_storage.dart';\n",
          'lib/features/catalog/domain/d.dart': "import 'package:multistore_app/core/storage/token_storage.dart';\n",
          'lib/features/catalog/domain/ok.dart': "import 'package:multistore_app/features/catalog/domain/x.dart';\nimport 'dart:async';\n",
        }),
        ['domain-pure', 'domain-pure', 'domain-pure', 'domain-pure'],
      );
    },
  );

  test('domain must not import Flutter or dio (absolute)', () {
    expect(
      rules({
        'lib/features/catalog/domain/a.dart':
            "import 'package:flutter/material.dart';\n",
        'lib/features/catalog/domain/b.dart':
            "import 'package:dio/dio.dart';\n",
        'lib/features/catalog/domain/c.dart':
            "import 'package:material_ui/material_ui.dart';\n",
      }),
      everyElement('domain-pure'),
    );
  });

  test('screens never import dio', () {
    expect(
      rules({
        'lib/features/catalog/presentation/s.dart':
            "import 'package:dio/dio.dart';\n",
      }),
      ['no-dio-in-screens'],
    );
  });

  test('design_system imports only Flutter, tokens, theme and layout', () {
    expect(
      rules({
        'lib/design_system/components/b.dart':
            "import 'package:multistore_app/features/catalog/catalog.dart';\n",
      }),
      ['design-system-boundary'],
    );
    expect(
      rules({
        'lib/design_system/components/ok.dart': "import 'dart:math';\nimport 'package:material_ui/material_ui.dart';\nimport 'package:multistore_app/design_system/tokens/spacing.dart';\n",
      }),
      isEmpty,
    );
  });

  test('features may use another feature only through its barrel', () {
    expect(
      rules({
        'lib/features/store/presentation/x.dart':
            "import 'package:multistore_app/features/catalog/data/api.dart';\n",
      }),
      ['feature-barrel-only'],
    );
    expect(
      rules({
        'lib/features/store/presentation/x.dart': "import 'package:multistore_app/features/catalog/catalog.dart';\nimport 'package:multistore_app/features/store/domain/y.dart';\n",
      }),
      isEmpty,
    );
  });

  test('RTL: directional insets and alignments only', () {
    expect(
      rules({
        'lib/app.dart': 'final a = EdgeInsets.only(left: 1);\nfinal b = Alignment.centerLeft;\nfinal c = EdgeInsets.fromLTRB(1, 2, 3, 4);\nfinal d = Alignment(0, 0);\n',
      }),
      everyElement('rtl-directional'),
    );
    expect(
      rules({
        'lib/app.dart': '// EdgeInsets.only is banned\nfinal a = EdgeInsetsDirectional.only(start: 1);\n',
      }),
      isEmpty,
    );
  });

  test('non-lib files are ignored and importsOf reads import and export', () {
    expect(rules({'test/a.dart': "import 'package:dio/dio.dart';"}), isEmpty);
    expect(importsOf("import 'a.dart';\nexport 'b.dart';"), [
      'a.dart',
      'b.dart',
    ]);
    expect(const Violation('r', 'f', 'd').toString(), '[r] f: d');
  });

  group('merchant/customer isolation (IP-7 M1)', () {
    test('merchant features may not import customer features', () {
      expect(
        rules({
          'lib/features/merchant_access/presentation/a.dart': "import 'package:multistore_app/features/catalog/catalog.dart';\n",
          'lib/features/merchant_shell/presentation/b.dart': "import 'package:multistore_app/features/favorites/favorites.dart';\n",
          'lib/features/merchant_access/data/c.dart': "import 'package:multistore_app/features/branding/branding.dart';\n",
        }),
        everyElement('merchant-customer-isolation'),
      );
    });

    test('customer features may not import merchant features', () {
      expect(
        rules({
          'lib/features/catalog/presentation/a.dart': "import 'package:multistore_app/features/merchant_shell/merchant_shell.dart';\n",
          'lib/features/favorites/data/b.dart': "import 'package:multistore_app/features/merchant_access/merchant_access.dart';\n",
          'lib/features/branding/domain/c.dart': "import 'package:multistore_app/features/merchant_access/merchant_access.dart';\n",
        }).where((r) => r == 'merchant-customer-isolation'),
        hasLength(3),
      );
    });

    test('shared layers stay allowed (auth barrel, core, design_system)', () {
      expect(
        rules({
          'lib/features/merchant_access/application/a.dart': "import 'package:multistore_app/features/auth/auth.dart';\nimport 'package:multistore_app/core/network/providers.dart';\nimport 'package:multistore_app/design_system/components/state_views.dart';\n",
          'lib/features/merchant_shell/presentation/b.dart': "import 'package:multistore_app/features/merchant_access/merchant_access.dart';\n",
          'lib/features/catalog/presentation/c.dart': "import 'package:multistore_app/features/auth/auth.dart';\nimport 'package:multistore_app/features/branding/branding.dart';\n",
        }),
        isEmpty,
      );
    });

    test('merchant code may not build parallel network/auth/storage', () {
      expect(
        rules({
          'lib/features/merchant_access/data/a.dart':
              "import 'package:dio/dio.dart';\n",
          'lib/features/merchant_access/data/b.dart': "import 'package:multistore_app/core/network/auth_interceptor.dart';\n",
          'lib/features/merchant_shell/data/c.dart': "import 'package:multistore_app/core/storage/token_storage.dart';\n",
        }).where((r) => r == 'merchant-no-parallel-infra'),
        hasLength(3),
      );
    });

    test('group classification', () {
      expect(isMerchantFeature('merchant_access'), isTrue);
      expect(isCustomerFeature('catalog'), isTrue);
      expect(isCustomerFeature('auth'), isFalse);
      expect(isCustomerFeature('merchant_shell'), isFalse);
    });
  });

  group('Test Import Boundaries (IP-7 M8)', () {
    test('same-feature internals and cross-feature barrels are allowed', () {
      expect(
        rules({
          'test/features/catalog/data/a_test.dart':
              "import 'package:multistore_app/features/catalog/data/x.dart';\n"
              "import 'package:multistore_app/features/favorites/favorites.dart';\n"
              "import 'package:multistore_app/core/network/api_client.dart';\n",
        }),
        isEmpty,
      );
    });

    test('cross-feature internal imports are rejected', () {
      expect(
        rules({
          'test/features/catalog/data/a_test.dart': "import 'package:multistore_app/features/favorites/domain/x.dart';\n",
        }),
        ['test-import-boundary'],
      );
    });

    test('approved shared test paths are allowed, others rejected', () {
      expect(
        rules({
          'test/features/catalog/data/a_test.dart':
              "import '../../../helpers/fake_x.dart';\n"
              "import '../../../fixtures/catalog_fixtures.dart';\n"
              "import '../../tool/boundaries.dart';\n"
              "import 'sibling_test.dart';\n",
        }),
        isEmpty,
      );
      expect(
        rules({
          'test/features/catalog/data/a_test.dart':
              "import '../../../lib/main.dart';\n",
        }),
        ['test-import-boundary'],
      );
    });

    group('Core-test exceptions are exact pairs (IP-7 M8 hardening)', () {
      test('the exact allowlisted Core-test import is accepted', () {
        expect(
          rules({
            'test/core/network/auth_interceptor_test.dart': "import 'package:multistore_app/features/auth/data/auth_api.dart';\n",
          }),
          isEmpty,
        );
      });

      test('an unapproved internal import from the same Core test file is rejected', () {
        expect(
          rules({
            'test/core/network/auth_interceptor_test.dart': "import 'package:multistore_app/features/catalog/data/x.dart';\n",
          }),
          ['test-import-boundary'],
        );
      });

      test('an internal import from another feature is rejected from a different Core test file', () {
        expect(
          rules({
            'test/core/network/api_client_test.dart': "import 'package:multistore_app/features/auth/data/auth_api.dart';\n",
          }),
          ['test-import-boundary'],
        );
      });

      test('a feature test cannot use the Core exception', () {
        // Same-feature internals stay allowed for the feature's own tests...
        expect(
          rules({
            'test/features/auth/data/auth_api_test.dart': "import 'package:multistore_app/features/auth/data/auth_api.dart';\n",
          }),
          isEmpty,
        );
        // ...but the allowlisted pair does not extend to any feature test.
        expect(
          rules({
            'test/features/catalog/data/a_test.dart': "import 'package:multistore_app/features/auth/data/auth_api.dart';\n",
          }),
          ['test-import-boundary'],
        );
        expect(
          rules({
            'test/features/auth/data/auth_api_test.dart': "import 'package:multistore_app/features/catalog/data/x.dart';\n",
          }),
          ['test-import-boundary'],
        );
      });

      test(
        'a valid cross-feature barrel import from a Core test remains accepted',
        () {
          expect(
            rules({
              'test/core/network/auth_interceptor_test.dart':
                  "import 'package:multistore_app/features/auth/auth.dart';\n",
            }),
            isEmpty,
          );
        },
      );

      test('same-feature internal test imports remain accepted', () {
        expect(
          rules({
            'test/features/catalog/data/a_test.dart': "import 'package:multistore_app/features/catalog/data/x.dart';\nimport 'sibling_test.dart';\n",
          }),
          isEmpty,
        );
      });

      test('shared approved helpers and tool imports remain accepted', () {
        expect(
          rules({
            'test/core/network/auth_interceptor_test.dart': "import '../../helpers/fake_http_adapter.dart';\nimport '../../tool/boundaries.dart';\n",
          }),
          isEmpty,
        );
      });
    });
  });
}
