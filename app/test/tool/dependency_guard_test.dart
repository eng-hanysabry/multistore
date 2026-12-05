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
}
