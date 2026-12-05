import 'dart:io';

import 'dependency_guard.dart';

/// IP-7 M8 Dependency Guard runner. Run from app/:
/// `dart run tool/check_dependencies.dart`. Exits 1 when pubspec.yaml
/// declares a package that is not in tool/approved_dependencies.txt, so the
/// same check works locally and in CI. No external package is used.
void main() {
  final pubspec = File('pubspec.yaml').readAsStringSync();
  final inventory = File('tool/approved_dependencies.txt').readAsStringSync();
  final unapproved = checkDependencies(pubspec, inventory);
  for (final name in unapproved) {
    stderr.writeln(
      'dependency-guard: "$name" is not in the approved inventory '
      '(tool/approved_dependencies.txt). Adding a dependency requires '
      'separate explicit authorization and an intentional inventory update.',
    );
  }
  stdout.writeln(
    'dependency guard: ${declaredPackages(pubspec).length} declared, '
    '${unapproved.length} unapproved',
  );
  exit(unapproved.isEmpty ? 0 : 1);
}
