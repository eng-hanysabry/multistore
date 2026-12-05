import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../../tool/dependency_guard.dart';

/// IP-7 M8 Dependency Guard fixtures: the approved baseline passes, any
/// unapproved addition (dependency, dev dependency or override) fails.
void main() {
  const inventory = 'dio\nflutter\ngo_router\nmocktail\n';

  test('the approved baseline passes', () {
    const pubspec = '''
name: multistore_app
dependencies:
  flutter:
    sdk: flutter
  dio: ^5.11.1
  go_router: ^18.1.4
dev_dependencies:
  flutter_test:
    sdk: flutter
  mocktail: ^1.0.4
''';
    expect(checkDependencies(pubspec, '$inventory\nflutter_test\n'), isEmpty);
  });

  test('an added dependency is rejected by name', () {
    const pubspec = '''
dependencies:
  flutter:
    sdk: flutter
  dio: ^5.11.1
  http: ^1.2.0
''';
    expect(checkDependencies(pubspec, inventory), ['http']);
  });

  test('an added dev dependency is rejected by name', () {
    const pubspec = '''
dependencies:
  flutter:
    sdk: flutter
dev_dependencies:
  mocktail: ^1.0.4
  patrol: ^3.0.0
''';
    expect(checkDependencies(pubspec, inventory), ['patrol']);
  });

  test('an added dependency override is rejected by name', () {
    const pubspec = '''
dependencies:
  flutter:
    sdk: flutter
dependency_overrides:
  go_router: ^19.0.0
  sneaky: ^0.0.1
''';
    expect(checkDependencies(pubspec, inventory), ['sneaky']);
  });

  test('a foreign section is not misread as dependencies', () {
    const pubspec = '''
name: multistore_app
environment:
  sdk: ^3.14.0
dependencies:
  flutter:
    sdk: flutter
flutter:
  uses-material-design: true
''';
    expect(checkDependencies(pubspec, inventory), isEmpty);
  });

  test('the real pubspec matches the approved M8 inventory', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final inventoryFile = File('tool/approved_dependencies.txt')
        .readAsStringSync();
    expect(approvedPackages(inventoryFile), isNotEmpty);
    expect(checkDependencies(pubspec, inventoryFile), isEmpty);
  });

  group('baseline integrity (IP-7 M8 hardening)', () {
    const baseline = '''
name: multistore_app
dependencies:
  flutter:
    sdk: flutter
  dio: ^5.11.1
  go_router: ^18.1.4
dev_dependencies:
  flutter_test:
    sdk: flutter
  mocktail: ^1.0.4
''';
    const baselineInventory =
        'dio\nflutter\nflutter_test\ngo_router\nmocktail\n';

    test('the real 14-package inventory matches the pinned M8 baseline', () {
      // The one repository-integration fixture: the baseline pubspec is
      // read from Git itself at the pinned commit, exactly as the runner
      // does, so the check proves the same pinned-baseline behavior.
      final result = Process.runSync('git', [
        'show',
        '$pinnedBaselineCommit:app/pubspec.yaml',
      ]);
      expect(result.exitCode, 0, reason: result.stderr.toString());
      final inventoryFile = File('tool/approved_dependencies.txt')
          .readAsStringSync();
      expect(approvedPackages(inventoryFile), hasLength(14));
      expect(
        checkInventoryAgainstBaseline(
          result.stdout as String,
          inventoryFile,
        ).isClean,
        isTrue,
      );
    });

    test('an inventory-only unauthorized addition fails', () {
      final mismatch = checkInventoryAgainstBaseline(
        baseline,
        '$baselineInventory\nsneaky\n',
      );
      expect(mismatch.notInBaseline, ['sneaky']);
      expect(mismatch.missingFromInventory, isEmpty);
      expect(mismatch.isClean, isFalse);
    });

    test('removing a baseline package from the inventory fails', () {
      final mismatch = checkInventoryAgainstBaseline(
        baseline,
        'dio\nflutter\nflutter_test\nmocktail\n',
      );
      expect(mismatch.notInBaseline, isEmpty);
      expect(mismatch.missingFromInventory, ['go_router']);
      expect(mismatch.isClean, isFalse);
    });

    test('a version change without a package-name change passes', () {
      const renamed = '''
dependencies:
  flutter:
    sdk: flutter
  dio: ^9.9.9
  go_router: ^99.0.0
dev_dependencies:
  flutter_test:
    sdk: flutter
  mocktail: ^2.0.0
''';
      expect(
        checkInventoryAgainstBaseline(renamed, baselineInventory).isClean,
        isTrue,
      );
      expect(checkDependencies(renamed, baselineInventory), isEmpty);
    });

    test('SDK entries are parsed as package names', () {
      expect(
        declaredPackages(baseline),
        containsAll(['flutter', 'flutter_test']),
      );
    });
  });
}
