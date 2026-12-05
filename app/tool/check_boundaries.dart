import 'dart:io';

import 'boundaries.dart';

void main() {
  final files = <String, String>{};
  // lib/ for the architecture rules, test/ for the M8 Test Import
  // Boundaries.
  for (final dir in ['lib', 'test']) {
    for (final e in Directory(dir).listSync(recursive: true)) {
      if (e is File && e.path.endsWith('.dart')) {
        files[e.path.replaceAll(r'\', '/')] = e.readAsStringSync();
      }
    }
  }
  final v = checkBoundaries(files);
  v.forEach(stderr.writeln);
  stdout.writeln(
    'boundary check: ${files.length} files, ${v.length} violations',
  );
  exit(v.isEmpty ? 0 : 1);
}
