// Import-boundary and RTL checks for the Flutter app (spec 4.5, 15). Pure functions over file text
// so they can be tested with good and bad fixtures. Run: dart run tool/check_boundaries.dart
class Violation {
  const Violation(this.rule, this.file, this.detail);
  final String rule;
  final String file;
  final String detail;
  @override
  String toString() => '[$rule] $file: $detail';
}

final _import = RegExp(
  r'''^\s*(?:import|export)\s+['"]([^'"]+)['"]''',
  multiLine: true,
);

List<String> importsOf(String source) =>
    _import.allMatches(source).map((m) => m.group(1)!).toList();

bool _isFlutter(String i) =>
    i.startsWith('package:flutter/') ||
    i.startsWith('package:material_ui/') ||
    i.startsWith('package:flutter_localizations/') ||
    i == 'dart:ui';

bool _isDio(String i) => i.startsWith('package:dio/');

/// Presentation-specific code: another layer's widgets/screens/providers,
/// reached via package import or a relative path that climbs into
/// `presentation/`.
bool _isPresentation(String i) =>
    RegExp(r'^package:multistore_app/features/[^/]+/presentation/')
        .hasMatch(i) ||
    RegExp(r'^(?:\.{0,2}/)*presentation/').hasMatch(i) ||
    i.contains('/presentation/');

/// Platform-specific storage: the secure-storage plugin or the core storage
/// abstraction that wraps it.
bool _isPlatformStorage(String i) =>
    i.startsWith('package:flutter_secure_storage/') ||
    i.startsWith('${_pkg}core/storage/');

const _pkg = 'package:multistore_app/';

/// Feature groups (IP-7 M1). Merchant features are every `merchant_*`
/// folder; `auth` is the shared session layer both sides may use (through its
/// barrel); every other feature folder is Customer-facing. Groups are read
/// from the tree, so a new Customer or Merchant feature is covered without
/// editing this file.
bool isMerchantFeature(String name) => name.startsWith('merchant_');
bool isSharedFeature(String name) => name == 'auth';
bool isCustomerFeature(String name) =>
    !isMerchantFeature(name) && !isSharedFeature(name);

/// Parallel network/auth/storage infrastructure that Merchant code must not
/// create: it reuses ApiClient, the AuthInterceptor and SessionController.
bool _isParallelInfra(String i) =>
    _isDio(i) ||
    i.startsWith('package:flutter_secure_storage/') ||
    i.startsWith('${_pkg}core/storage/') ||
    i.startsWith('${_pkg}core/network/dio_factory.dart') ||
    i.startsWith('${_pkg}core/network/auth_interceptor.dart') ||
    i.startsWith('${_pkg}core/network/refresh_coordinator.dart');

/// Exact Core-test internal-import exceptions (IP-7 M8 hardening). Core
/// tests exercise the shared core wiring itself, which can legitimately
/// require constructing a feature's data-layer piece — but only the exact
/// (test file, import) pairs listed here, each with its reason. No
/// directory-wide bypass: an unlisted internal import from any
/// test/core/** file is a violation, and feature or helper tests get no
/// exception at all (the keys are exact test/core file paths).
const allowedCoreTestInternalImports = <String, Set<String>>{
  'test/core/network/auth_interceptor_test.dart': {
    // The interceptor refresh-path test must build the real AuthApi over
    // FakeHttpAdapter to verify end-to-end token refresh over HTTP; going
    // through the AuthRepository contract would replace the real HTTP
    // exercise with a fake and lose the integration coverage.
    'package:multistore_app/features/auth/data/auth_api.dart',
  },
};

/// [files] maps a path relative to the app root (for example `lib/features/catalog/domain/x.dart`)
/// to its text.
/// IP-7 M8 Test Import Boundaries for one `test/` file: a feature test may
/// use its own feature's internals, another feature only through its barrel,
/// and shared test code only through the approved `helpers/` and `tool/`
/// paths (the checker libraries are tested through `tool/`). A Core test
/// may additionally use one of the exact allowlisted internal imports in
/// [allowedCoreTestInternalImports].
void _checkTestImports(String path, List<String> imports, List<Violation> out) {
  final ownFeature = RegExp(r'^test/features/([^/]+)/')
      .firstMatch(path)
      ?.group(1);
  for (final i in imports) {
    if (i.startsWith('${_pkg}features/')) {
      final target = i.substring('${_pkg}features/'.length).split('/');
      final other = target.first;
      if (other != ownFeature) {
        final isBarrel = target.length == 2 && target[1] == '$other.dart';
        final isAllowlisted =
            allowedCoreTestInternalImports[path]?.contains(i) ?? false;
        if (!isBarrel && !isAllowlisted) {
          out.add(
            Violation(
              'test-import-boundary',
              path,
              'tests may import another feature only through its barrel: $i',
            ),
          );
        }
      }
    } else if (!i.startsWith('package:') && !i.startsWith('dart:')) {
      // Relative import: same-directory siblings are fine; anything that
      // climbs must land in the approved shared test directories:
      // helpers/ (fakes and harnesses), fixtures/ (shared data fixtures)
      // and tool/ (the checker libraries under test).
      if (!i.contains('..')) continue;
      final norm = i.replaceAll(RegExp(r'^(?:\./|\.\./)+'), '');
      if (!norm.startsWith('helpers/') &&
          !norm.startsWith('fixtures/') &&
          !norm.startsWith('tool/')) {
        out.add(
          Violation(
            'test-import-boundary',
            path,
            'tests may import shared code only from helpers/, fixtures/ or tool/: $i',
          ),
        );
      }
    }
  }
}

List<Violation> checkBoundaries(Map<String, String> files) {
  final out = <Violation>[];
  files.forEach((path, source) {
    final imports = importsOf(source);
    if (path.startsWith('test/')) {
      _checkTestImports(path, imports, out);
      return;
    }
    if (!path.startsWith('lib/')) return;
    final inDomain = RegExp(r'^lib/features/[^/]+/domain/').hasMatch(path);
    final inPresentation = RegExp(r'^lib/features/[^/]+/presentation/')
        .hasMatch(path);
    final inDesign = path.startsWith('lib/design_system/');
    final feature = RegExp(r'^lib/features/([^/]+)/')
        .firstMatch(path)
        ?.group(1);

    for (final i in imports) {
      if (inDomain &&
          (_isFlutter(i) ||
              _isDio(i) ||
              _isPresentation(i) ||
              _isPlatformStorage(i))) {
        out.add(
          Violation(
            'domain-pure',
            path,
            'domain/ must not import Flutter, dio, presentation code or platform storage: $i',
          ),
        );
      }
      if (inPresentation && _isDio(i)) {
        out.add(
          Violation(
            'no-dio-in-screens',
            path,
            'screens read providers, never dio: $i',
          ),
        );
      }
      if (inDesign) {
        final ok =
            _isFlutter(i) ||
            i.startsWith('dart:') ||
            i.startsWith('${_pkg}design_system/') ||
            i.startsWith('${_pkg}l10n/');
        if (!ok) {
          out.add(
            Violation(
              'design-system-boundary',
              path,
              'design_system/ may import only Flutter, tokens, theme and layout: $i',
            ),
          );
        }
      }
      if (feature != null &&
          isMerchantFeature(feature) &&
          _isParallelInfra(i)) {
        out.add(
          Violation(
            'merchant-no-parallel-infra',
            path,
            'Merchant features reuse ApiClient/session; no dio, secure storage, interceptor or refresh code: $i',
          ),
        );
      }
      if (feature != null && i.startsWith('${_pkg}features/')) {
        final target = i.substring('${_pkg}features/'.length).split('/');
        final other = target.first;
        final crossesSides =
            (isMerchantFeature(feature) && isCustomerFeature(other)) ||
            (isCustomerFeature(feature) && isMerchantFeature(other));
        if (crossesSides) {
          out.add(
            Violation(
              'merchant-customer-isolation',
              path,
              'Merchant and Customer features must not import each other (even via a barrel): $i',
            ),
          );
        }
        if (other != feature) {
          final isBarrel = target.length == 2 && target[1] == '$other.dart';
          if (!isBarrel) {
            out.add(
              Violation(
                'feature-barrel-only',
                path,
                'features may import another feature only through its barrel file: $i',
              ),
            );
          }
        }
      }
    }
    // RTL: directional insets and alignments only (spec 4.5 rule 4).
    final stripped = source.replaceAll(RegExp(r'//[^\n]*'), '');
    for (final bad in [
      RegExp(r'\bEdgeInsets\.(only|fromLTRB)\b'),
      RegExp(r'\bAlignment\.\w+'),
      RegExp(r'\bAlignment\('),
    ]) {
      if (bad.hasMatch(stripped)) {
        out.add(
          Violation(
            'rtl-directional',
            path,
            'use EdgeInsetsDirectional / AlignmentDirectional (matched ${bad.pattern})',
          ),
        );
      }
    }
  });
  return out;
}
