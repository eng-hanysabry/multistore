import 'dart:convert';

/// IP-7 M8: ARB parity between the English and Arabic translation files.
///
/// Pure library so both the runnable checker (`check_l10n_parity.dart`) and
/// the fixture tests (`test/tool/l10n_parity_test.dart`) share one
/// implementation. Compares real translation keys (metadata entries `@...`
/// and `@@locale` are ignored), and for every shared key validates
/// placeholder name and placeholder type parity from its `@key` metadata.
/// Returns one human-readable entry per mismatch; empty means parity.

/// Translation keys of [arbJson]: every key that is not metadata.
Set<String> arbKeys(String arbJson) {
  final decoded = jsonDecode(arbJson);
  if (decoded is! Map<String, Object?>) {
    throw const FormatException('ARB root is not a JSON object');
  }
  return decoded.keys.where((k) => !k.startsWith('@')).toSet();
}

/// Placeholder name → type for [key] from its `@key` metadata entry.
Map<String, String?> arbPlaceholders(String arbJson, String key) {
  final decoded = jsonDecode(arbJson) as Map<String, Object?>;
  final meta = decoded['@$key'];
  if (meta is! Map<String, Object?>) return const {};
  final placeholders = meta['placeholders'];
  if (placeholders is! Map<String, Object?>) return const {};
  return {
    for (final e in placeholders.entries)
      e.key: e.value is Map<String, Object?>
          ? (e.value as Map<String, Object?>)['type'] as String?
          : null,
  };
}

/// Every parity violation between [enJson] and [arJson], one entry each.
List<String> checkArbParity(String enJson, String arJson) {
  final problems = <String>[];
  final en = arbKeys(enJson);
  final ar = arbKeys(arJson);
  for (final k in en.difference(ar)) {
    problems.add('missing in app_ar.arb: "$k"');
  }
  for (final k in ar.difference(en)) {
    problems.add('extra in app_ar.arb: "$k"');
  }
  for (final k in en.intersection(ar)) {
    final enPh = arbPlaceholders(enJson, k);
    final arPh = arbPlaceholders(arJson, k);
    for (final name in enPh.keys.toSet().difference(arPh.keys.toSet())) {
      problems.add('placeholder "$name" of "$k" missing in app_ar.arb');
    }
    for (final name in arPh.keys.toSet().difference(enPh.keys.toSet())) {
      problems.add('placeholder "$name" of "$k" extra in app_ar.arb');
    }
    for (final name in enPh.keys.toSet().intersection(arPh.keys.toSet())) {
      if (enPh[name] != arPh[name]) {
        problems.add(
          'placeholder "$name" of "$k" type mismatch: '
          'en=${enPh[name]} ar=${arPh[name]}',
        );
      }
    }
  }
  return problems..sort();
}
