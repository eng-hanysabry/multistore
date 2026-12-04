import 'package:flutter_test/flutter_test.dart';
import 'package:multistore_app/features/branding/domain/contact_links.dart'
    as public;
import 'package:multistore_app/features/merchant_contact/domain/contact_failure.dart';
import 'package:multistore_app/features/merchant_contact/domain/merchant_contact.dart';
import 'package:multistore_app/core/error/app_error.dart';

void main() {
  group('phone / WhatsApp rule (8..15 digits, one optional +)', () {
    test('accepts valid values with and without +', () {
      for (final v in ['+201098055971', '01098055971', '12345678', '1' * 15]) {
        expect(validateContactPhone(v), isNull, reason: v);
      }
    });
    test('rejects short, long, spaces, dashes, letters, schemes', () {
      for (final v in [
        '1234567',
        '1' * 16,
        '+1234567',
        '++201098055971',
        '010 980 55971',
        '010-980-55971',
        'a1098055971',
        'tel:+201098055971',
        '+',
      ]) {
        expect(validateContactPhone(v), ContactPhoneIssue.badFormat, reason: v);
      }
    });
    test('surrounding spaces fail the rule (no trimming)', () {
      expect(validateContactPhone('0123456789 '), isNotNull);
      expect(validateContactEmail(' a@b.co'), isNotNull);
      expect(validateContactEmail('a@b.co '), isNotNull);
      expect(validateContactPhone('   '), isNotNull);
    });
    test('empty means no value, not an error', () {
      expect(validateContactPhone(''), isNull);
    });
    test('no silent normalization: spaces are not trimmed by the rule', () {
      expect(validateContactPhone(' 01098055971'), isNotNull);
    });
  });

  group('email rule (one address, max 254, no scheme)', () {
    test('accepts a plain address', () {
      expect(validateContactEmail('store@example.com'), isNull);
    });
    test('rejects malformed, display name, mailto and URLs', () {
      for (final v in [
        'a b@example.com',
        'a@',
        '@example.com',
        'a@b',
        'mailto:store@example.com',
        'javascript:alert(1)//@x.co',
        'Name <a@b.co>',
        'a@b.co, c@d.co',
        'https://x.co',
      ]) {
        expect(validateContactEmail(v), ContactEmailIssue.badFormat, reason: v);
      }
    });
    test('254 characters pass, 255 fail as too long', () {
      final local = 'a' * (254 - '@example.com'.length);
      expect(validateContactEmail('$local@example.com'), isNull);
      expect(
        validateContactEmail('a$local@example.com'),
        ContactEmailIssue.tooLong,
      );
    });
    test('empty means no value', () {
      expect(validateContactEmail(''), isNull);
    });
  });

  test('parity with the public Contact Store validation (same rules)', () {
    final samples = [
      '+201098055971',
      '1234567',
      '1' * 16,
      '010 980 55971',
      'store@example.com',
      'a@b',
      'mailto:a@b.co',
      '',
    ];
    for (final s in samples.where((s) => s.isNotEmpty)) {
      expect(
        validateContactPhone(s) == null,
        public.isValidPhone(s),
        reason: s,
      );
      expect(
        validateContactEmail(s) == null,
        public.isValidEmail(s),
        reason: s,
      );
    }
  });

  test('contactFromText: empty text becomes a null channel', () {
    final c = contactFromText(phone: '', whatsapp: '0123456789', email: '');
    expect(c.phone, isNull);
    expect(c.whatsapp, '0123456789');
    expect(c.email, isNull);
    expect(c.isEmpty, isFalse);
    expect(const MerchantContact().isEmpty, isTrue);
  });

  test('isContactValid checks every present channel', () {
    expect(isContactValid(const MerchantContact()), isTrue);
    expect(isContactValid(const MerchantContact(phone: '123')), isFalse);
    expect(isContactValid(const MerchantContact(email: 'x')), isFalse);
    expect(
      isContactValid(
        const MerchantContact(phone: '0123456789', email: 'a@b.co'),
      ),
      isTrue,
    );
  });

  test('equality and hash', () {
    const a = MerchantContact(phone: '0123456789');
    const b = MerchantContact(phone: '0123456789');
    expect(a, b);
    expect(a.hashCode, b.hashCode);
    expect(a == const MerchantContact(), isFalse);
    expect(a.toString(), 'MerchantContact');
  });

  group('failure mapping', () {
    test('kinds', () {
      expect(
        contactFailureFrom(const ConnectionError()).kind,
        ContactFailureKind.network,
      );
      expect(
        contactFailureFrom(const InvalidDataError()).kind,
        ContactFailureKind.invalidData,
      );
      expect(
        contactFailureFrom(const UnexpectedError()).kind,
        ContactFailureKind.unexpected,
      );
      expect(
        contactFailureFrom(
          const ApiError(status: 400, code: 'VALIDATION', message: 'x'),
        ).kind,
        ContactFailureKind.validation,
      );
      expect(
        contactFailureFrom(
          const ApiError(status: 400, code: 'UNKNOWN', message: 'x'),
        ).kind,
        ContactFailureKind.validation,
      );
      expect(
        contactFailureFrom(const ApiError(status: 500, code: 'X', message: 'x'))
            .kind,
        ContactFailureKind.unexpected,
      );
      expect(
        contactFailureFrom(
          const ApiError(status: 401, code: 'UNAUTHENTICATED', message: 'x'),
        ).kind,
        ContactFailureKind.unauthorized,
      );
    });
    test('outcomeUnknown only for network, unexpected, invalidData', () {
      expect(
        const ContactFailure(ContactFailureKind.network).outcomeUnknown,
        isTrue,
      );
      expect(
        const ContactFailure(ContactFailureKind.validation).outcomeUnknown,
        isFalse,
      );
      expect(
        const ContactFailure(ContactFailureKind.rateLimited).outcomeUnknown,
        isFalse,
      );
      expect(
        const ContactFailure(ContactFailureKind.network).toString(),
        'ContactFailure(ContactFailureKind.network)',
      );
    });
  });
}
