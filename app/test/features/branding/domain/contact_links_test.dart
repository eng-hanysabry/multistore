import 'package:flutter_test/flutter_test.dart';
import 'package:multistore_app/features/branding/branding.dart';

void main() {
  test('valid phone builds a tel: link unchanged', () {
    expect(phoneLink('+201012345678')!.toString(), 'tel:+201012345678');
    expect(phoneLink('201012345678')!.toString(), 'tel:201012345678');
  });

  test('whatsapp builds a wa.me link without the leading plus', () {
    expect(
      whatsAppLink('+201012345678')!.toString(),
      'https://wa.me/201012345678',
    );
  });

  test('valid email builds a mailto: link', () {
    expect(
      emailLink('shop@example.com')!.toString(),
      'mailto:shop@example.com',
    );
  });

  test('invalid or empty values produce no link', () {
    for (final bad in [
      null,
      '',
      'abc',
      '+123',
      '1234567890123456',
      '123 456',
    ]) {
      expect(phoneLink(bad), isNull, reason: '$bad');
      expect(whatsAppLink(bad), isNull, reason: '$bad');
    }
    for (final bad in [null, '', 'not-an-email', 'a@b', 'mailto:x@y.z']) {
      expect(emailLink(bad), isNull, reason: '$bad');
    }
  });

  test('URL payloads are rejected by every channel policy', () {
    const payload = 'javascript:alert(1)';
    expect(phoneLink(payload), isNull);
    expect(whatsAppLink(payload), isNull);
    expect(emailLink(payload), isNull);
  });
}
