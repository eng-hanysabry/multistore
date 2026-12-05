import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../../tool/l10n_parity.dart';

/// IP-7 M8: the ARB parity checker compares real translation keys and
/// placeholder names/types, ignoring `@...` metadata and `@@locale`.
void main() {
  test('matching files pass, metadata is ignored', () {
    const en = '''
{
  "@@locale": "en",
  "hello": "Hello {name}",
  "@hello": {"placeholders": {"name": {"type": "String"}}},
  "bye": "Bye"
}''';
    const ar = '''
{
  "@@locale": "ar",
  "hello": "مرحبا {name}",
  "@hello": {"placeholders": {"name": {"type": "String"}}},
  "bye": "وداعا"
}''';
    expect(checkArbParity(en, ar), isEmpty);
  });

  test('a missing key is reported', () {
    const en = '{"a": "A", "b": "B"}';
    const ar = '{"a": "A"}';
    expect(checkArbParity(en, ar), ['missing in app_ar.arb: "b"']);
  });

  test('an extra key is reported', () {
    const en = '{"a": "A"}';
    const ar = '{"a": "A", "z": "Z"}';
    expect(checkArbParity(en, ar), ['extra in app_ar.arb: "z"']);
  });

  test('a placeholder name mismatch is reported both ways', () {
    const en = '''
{"hi": "Hi {name}", "@hi": {"placeholders": {"name": {"type": "String"}}}}''';
    const ar = '''
{"hi": "مرحبا {user}", "@hi": {"placeholders": {"user": {"type": "String"}}}}''';
    expect(checkArbParity(en, ar), [
      'placeholder "name" of "hi" missing in app_ar.arb',
      'placeholder "user" of "hi" extra in app_ar.arb',
    ]);
  });

  test('a placeholder type mismatch is reported', () {
    const en = '''
{"price": "{amount}", "@price": {"placeholders": {"amount": {"type": "double"}}}}''';
    const ar = '''
{"price": "{amount}", "@price": {"placeholders": {"amount": {"type": "String"}}}}''';
    expect(checkArbParity(en, ar), [
      'placeholder "amount" of "price" type mismatch: en=double ar=String',
    ]);
  });

  test('the real ARB files are in parity (keys and placeholders)', () {
    final en = File('lib/l10n/app_en.arb').readAsStringSync();
    final ar = File('lib/l10n/app_ar.arb').readAsStringSync();
    expect(arbKeys(en), isNotEmpty);
    expect(checkArbParity(en, ar), isEmpty);
  });
}
