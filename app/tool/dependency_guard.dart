// IP-7 M8 Dependency Guard: fails when pubspec.yaml declares a package that
// is not in the approved inventory derived from the exact M8 base commit.
// Pure functions over file text, tested with fixtures. No external package.
//
// A future dependency addition requires separate explicit authorization and
// an intentional update of `tool/approved_dependencies.txt`; editing the
// inventory to smuggle a package in is exactly what review must catch.

/// The exact original M8 base commit the approved inventory is pinned to.
/// This value is part of the guard itself: it must never be inferred from
/// the current branch or read from a mutable file.
const pinnedBaselineCommit = 'bd17ceab9310298fb49afb96e3b977720b703fff';

/// Declared package names in [pubspecYaml]: the union of `dependencies`,
/// `dev_dependencies` and `dependency_overrides` entries (SDK packages such
/// as flutter/flutter_test included). Section-scoped, indentation-based and
/// deterministic for the project's pubspec format.
Set<String> declaredPackages(String pubspecYaml) {
  const sections = {'dependencies', 'dev_dependencies', 'dependency_overrides'};
  final names = <String>{};
  String? section;
  for (final line in pubspecYaml.split('\n')) {
    if (line.trim().isEmpty || line.trimLeft().startsWith('#')) continue;
    final top = RegExp(r'^([A-Za-z_]+):').firstMatch(line);
    if (top != null) {
      section = sections.contains(top.group(1)) ? top.group(1) : null;
      continue;
    }
    if (section == null) continue;
    final entry = RegExp(r'^  ([A-Za-z0-9_]+):').firstMatch(line);
    if (entry != null) names.add(entry.group(1)!);
  }
  return names;
}

/// The approved inventory file content: one package name per line, `#`
/// comments allowed.
Set<String> approvedPackages(String inventory) {
  return inventory
      .split('\n')
      .map((l) => l.trim())
      .where((l) => l.isNotEmpty && !l.startsWith('#'))
      .toSet();
}

/// Every declared package missing from the approved inventory, sorted.
List<String> checkDependencies(String pubspecYaml, String inventory) {
  final approved = approvedPackages(inventory);
  return declaredPackages(pubspecYaml)
      .where((name) => !approved.contains(name))
      .toList()
    ..sort();
}

/// Baseline-integrity result (IP-7 M8 hardening): both directions of the
/// difference between the approved inventory and the package set declared
/// in app/pubspec.yaml at [pinnedBaselineCommit].
class InventoryMismatch {
  const InventoryMismatch(this.notInBaseline, this.missingFromInventory);

  /// In the inventory but not in the pinned baseline: an unauthorized
  /// inventory-only addition, which must never authorize a package.
  final List<String> notInBaseline;

  /// In the pinned baseline but missing from the inventory: a silent
  /// removal, which would drop baseline packages from the guard.
  final List<String> missingFromInventory;

  bool get isClean => notInBaseline.isEmpty && missingFromInventory.isEmpty;
}

/// Compares the approved inventory against the package names declared in
/// the pinned baseline pubspec (retrieved from Git itself by the runner).
/// The comparison is by package name only; version strings are ignored.
InventoryMismatch checkInventoryAgainstBaseline(
  String baselinePubspecYaml,
  String inventory,
) {
  final baseline = declaredPackages(baselinePubspecYaml);
  final approved = approvedPackages(inventory);
  return InventoryMismatch(
    approved.where((name) => !baseline.contains(name)).toList()..sort(),
    baseline.where((name) => !approved.contains(name)).toList()..sort(),
  );
}
