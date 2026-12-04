import {
  assertContactDetails,
  assertEmailAddress,
  assertHexColor,
  assertPhoneNumber,
  assertPlainText,
  assertUuidValue,
  FieldValidationError,
} from '../../src/common/validation/field-policies';

/**
 * STM-22 unit tests: per-field validation policies with real assertions on stored and
 * returned values. Script payloads in plain-text fields are stored byte-identical
 * (inert; D6 plain text only, JSON output). URL schemes — `javascript:`, `data:`,
 * `vbscript:` — are rejected by every typed field policy, including case, whitespace,
 * control-character and entity obfuscation variants.
 */

const XSS = [
  '<script>alert(1)</script>',
  '<img src=x onerror=alert(1)>',
  '<svg onload=alert(1)>',
  '"><script>alert(String.fromCharCode(88,83,83))</script>',
];

const BAD_SCHEMES = [
  'javascript:alert(1)',
  'JaVaScRiPt:alert(1)',
  'JAVASCRIPT:alert(1)',
  ' javascript:alert(1)',
  'javascript:alert(1) ',
  'java\tscript:alert(1)',
  'java\nscript:alert(1)',
  'java\rscript:alert(1)',
  'javascript&#58;alert(1)',
  'javascript&#x3A;alert(1)',
  'data:text/html,<script>alert(1)</script>',
  'data:text/html;base64,PHNjcmlwdD4=',
  'vbscript:msgbox(1)',
  'VBScript:msgbox(1)',
];

const expectReject = (fn: () => unknown, field: string): void => {
  try {
    fn();
  } catch (err) {
    expect(err).toBeInstanceOf(FieldValidationError);
    expect((err as FieldValidationError).field).toBe(field);
    return;
  }
  throw new Error(`expected ${field} to be rejected`);
};

describe('assertPlainText (names, descriptions)', () => {
  it('stores script payloads byte-identical as inert text', () => {
    for (const payload of XSS) {
      expect(assertPlainText(payload, 'name', 200)).toBe(payload);
    }
  });

  it('keeps ordinary text unchanged', () => {
    expect(assertPlainText('شاي أخضر', 'name', 200)).toBe('شاي أخضر');
    expect(assertPlainText('Green tea & herbs', 'description', 5000)).toBe('Green tea & herbs');
  });

  it('rejects non-strings, empty and over-length values', () => {
    expectReject(() => assertPlainText(42, 'name', 200), 'name');
    expectReject(() => assertPlainText('', 'name', 200), 'name');
    expectReject(() => assertPlainText('x'.repeat(201), 'name', 200), 'name');
    expect(assertPlainText('x'.repeat(200), 'name', 200)).toHaveLength(200);
  });
});

describe('assertHexColor (branding colors)', () => {
  it('accepts only #RRGGBB', () => {
    expect(assertHexColor('#a1B2c3', 'primary_color')).toBe('#a1B2c3');
    expect(assertHexColor('#000000', 'primary_color')).toBe('#000000');
  });

  it('rejects every URL scheme payload and malformed color', () => {
    for (const payload of BAD_SCHEMES)
      expectReject(() => assertHexColor(payload, 'primary_color'), 'primary_color');
    for (const bad of [
      'red',
      '#12345',
      '#1234567',
      '#GGGGGG',
      ' #a1B2c3',
      '#a1B2c3 ',
      '";DROP',
      'rgb(1,2,3)',
    ])
      expectReject(() => assertHexColor(bad, 'primary_color'), 'primary_color');
  });
});

describe('assertPhoneNumber (contact phone/whatsapp)', () => {
  it('accepts digit-only numbers with optional +', () => {
    expect(assertPhoneNumber('+201098055971', 'phone')).toBe('+201098055971');
    expect(assertPhoneNumber('01098055971', 'phone')).toBe('01098055971');
  });

  it('rejects every URL scheme payload, tel: prefix and malformed numbers', () => {
    for (const payload of BAD_SCHEMES)
      expectReject(() => assertPhoneNumber(payload, 'phone'), 'phone');
    for (const bad of [
      'tel:+201098055971',
      '123',
      '+',
      '++201098055971',
      '010 980 55971',
      '010-980-55971',
      'a1098055971',
      '0'.repeat(16),
    ])
      expectReject(() => assertPhoneNumber(bad, 'phone'), 'phone');
  });
});

describe('assertEmailAddress (contact email)', () => {
  it('accepts a plain address', () => {
    expect(assertEmailAddress('store@example.com', 'email')).toBe('store@example.com');
  });

  it('rejects every URL scheme payload, mailto: prefix and malformed addresses', () => {
    for (const payload of BAD_SCHEMES)
      expectReject(() => assertEmailAddress(payload, 'email'), 'email');
    for (const bad of [
      'mailto:store@example.com',
      'a b@example.com',
      'a@',
      '@example.com',
      'a@b',
      'javascript:alert(1)//@x.co',
    ])
      expectReject(() => assertEmailAddress(bad, 'email'), 'email');
  });
});

describe('assertContactDetails (J7 JSONB shape)', () => {
  it('accepts only the approved channels, each validated by its own policy', () => {
    expect(assertContactDetails({})).toEqual({});
    expect(assertContactDetails({ phone: '+201098055971' })).toEqual({ phone: '+201098055971' });
    expect(
      assertContactDetails({
        phone: '+201098055971',
        whatsapp: '201098055971',
        email: 'store@example.com',
      }),
    ).toEqual({ phone: '+201098055971', whatsapp: '201098055971', email: 'store@example.com' });
  });

  it('rejects unknown channels and non-objects', () => {
    expectReject(
      () => assertContactDetails({ website: 'https://x.co' }),
      'contact_details.website',
    );
    expectReject(() => assertContactDetails(null), 'contact_details');
    expectReject(() => assertContactDetails(['+201098055971']), 'contact_details');
    expectReject(() => assertContactDetails('phone'), 'contact_details');
  });

  it('rejects URL payloads inside any channel', () => {
    for (const payload of BAD_SCHEMES) {
      expectReject(() => assertContactDetails({ phone: payload }), 'contact_details.phone');
      expectReject(() => assertContactDetails({ whatsapp: payload }), 'contact_details.whatsapp');
      expectReject(() => assertContactDetails({ email: payload }), 'contact_details.email');
    }
  });
});

describe('assertUuidValue (logo/media references)', () => {
  it('accepts UUIDs and rejects schemes, paths and malformed ids', () => {
    expect(assertUuidValue('11111111-1111-4111-8111-111111111111', 'logo_media_id')).toBe(
      '11111111-1111-4111-8111-111111111111',
    );
    for (const payload of BAD_SCHEMES)
      expectReject(() => assertUuidValue(payload, 'logo_media_id'), 'logo_media_id');
    for (const bad of ['11111111-1111-4111-8111-11111111111', 'not-a-uuid', '../etc/passwd', ''])
      expectReject(() => assertUuidValue(bad, 'logo_media_id'), 'logo_media_id');
  });
});

describe('contact_details full-replacement contract (IP-7 M6 documentation tests)', () => {
  it('returns only the keys that arrive: an omitted key is absent, never null', () => {
    const out = assertContactDetails({ email: 'store@example.com' });
    expect(out).toEqual({ email: 'store@example.com' });
    expect(Object.keys(out)).toEqual(['email']);
    expect(Object.keys(assertContactDetails({}))).toEqual([]);
  });

  it('rejects null for every channel (null is not a way to clear)', () => {
    for (const key of ['phone', 'whatsapp', 'email'])
      expectReject(() => assertContactDetails({ [key]: null }), `contact_details.${key}`);
  });

  it('rejects the empty string for phone, whatsapp and email', () => {
    for (const key of ['phone', 'whatsapp', 'email'])
      expectReject(() => assertContactDetails({ [key]: '' }), `contact_details.${key}`);
  });

  it('phone boundaries: 7 and 16 digits rejected, 8 and 15 accepted, + optional', () => {
    for (const bad of ['1234567', '+1234567', '1'.repeat(16), '+' + '1'.repeat(16)])
      expectReject(() => assertContactDetails({ phone: bad }), 'contact_details.phone');
    for (const good of ['12345678', '+12345678', '1'.repeat(15), '+' + '1'.repeat(15)]) {
      expect(assertContactDetails({ phone: good })).toEqual({ phone: good });
      expect(assertContactDetails({ whatsapp: good })).toEqual({ whatsapp: good });
    }
  });

  it('email boundaries: 254 characters accepted, 255 rejected, no normalization', () => {
    const suffix = '@example.com';
    const at254 = 'a'.repeat(254 - suffix.length) + suffix;
    expect(assertContactDetails({ email: at254 })).toEqual({ email: at254 });
    expectReject(() => assertContactDetails({ email: 'a' + at254 }), 'contact_details.email');
    expect(assertContactDetails({ email: 'Store@Example.COM' })).toEqual({
      email: 'Store@Example.COM',
    });
  });
});
