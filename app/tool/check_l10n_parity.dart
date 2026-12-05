import 'dart:io';

import 'l10n_parity.dart';

/// IP-7 M8: deterministic ARB parity gate. Run from app/:
/// `dart run tool/check_l10n_parity.dart`. Exits 1 on any mismatch so the
/// same check works locally and in CI. No external package is used.
void main() {
  final en = File('lib/l10n/app_en.arb').readAsStringSync();
  final ar = File('lib/l10n/app_ar.arb').readAsStringSync();
  final problems = checkArbParity(en, ar);
  problems.forEach(stderr.writeln);
  stdout.writeln(
    'ARB parity: ${arbKeys(en).length} keys, ${problems.length} mismatches',
  );
  exit(problems.isEmpty ? 0 : 1);
}
