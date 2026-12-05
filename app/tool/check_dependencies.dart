import 'dart:io';

import 'dependency_guard.dart';

/// IP-7 M8 Dependency Guard runner. Run from app/:
/// `dart run tool/check_dependencies.dart`.
///
/// Two independent checks, both required to pass:
/// 1. Inventory integrity: tool/approved_dependencies.txt must contain
///    exactly the package names declared in app/pubspec.yaml at the pinned
///    original M8 base commit, retrieved from Git itself
///    (`git show <sha>:app/pubspec.yaml`). Editing the inventory cannot
///    authorize a new package, and silently removing one fails too.
/// 2. Current pubspec: every package declared in pubspec.yaml today must be
///    in the approved, baseline-verified inventory.
///
/// Exits 1 with a message naming the package, the side of the mismatch
/// (current pubspec or approved inventory), the exact baseline commit and
/// the required remediation when either check fails. Deterministic; no
/// external package is used.
void main() {
  final baselineResult = Process.runSync('git', [
    'show',
    '$pinnedBaselineCommit:app/pubspec.yaml',
  ]);
  if (baselineResult.exitCode != 0) {
    stderr.writeln(
      'dependency-guard: could not read the pinned M8 baseline '
      '(app/pubspec.yaml at $pinnedBaselineCommit) from git '
      '(exit ${baselineResult.exitCode}): ${baselineResult.stderr}',
    );
    exit(1);
  }
  final baselinePubspec = baselineResult.stdout as String;
  final inventory = File('tool/approved_dependencies.txt').readAsStringSync();

  final mismatch = checkInventoryAgainstBaseline(baselinePubspec, inventory);
  if (!mismatch.isClean) {
    for (final name in mismatch.notInBaseline) {
      stderr.writeln(
        'dependency-guard: "$name" is in the approved inventory '
        '(tool/approved_dependencies.txt) but not in the pinned M8 baseline '
        '(app/pubspec.yaml at $pinnedBaselineCommit). An inventory-only '
        'addition cannot authorize a package. Remediation: remove it, or '
        'obtain separate explicit authorization and re-derive the inventory.',
      );
    }
    for (final name in mismatch.missingFromInventory) {
      stderr.writeln(
        'dependency-guard: "$name" is declared in the pinned M8 baseline '
        '(app/pubspec.yaml at $pinnedBaselineCommit) but is missing from '
        'the approved inventory (tool/approved_dependencies.txt). '
        'Remediation: restore it; the inventory must match the baseline '
        'exactly.',
      );
    }
    exit(1);
  }

  final pubspec = File('pubspec.yaml').readAsStringSync();
  final unapproved = checkDependencies(pubspec, inventory);
  for (final name in unapproved) {
    stderr.writeln(
      'dependency-guard: "$name" is declared in the current pubspec.yaml '
      'but is not in the approved M8 baseline inventory (pinned at '
      '$pinnedBaselineCommit). Adding a dependency requires separate '
      'explicit authorization and an intentional inventory update.',
    );
  }
  stdout.writeln(
    'dependency guard: baseline $pinnedBaselineCommit, '
    '${approvedPackages(inventory).length} approved, '
    '${declaredPackages(pubspec).length} declared, '
    '${unapproved.length} unapproved',
  );
  exit(unapproved.isEmpty ? 0 : 1);
}
