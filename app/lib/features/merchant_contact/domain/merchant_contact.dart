/// Merchant store contact (IP-7 M6). Pure Dart: no Flutter, no dio.
///
/// Mirrors the live backend contract (`api/src/modules/branding`):
/// GET/PATCH `/t/{tenantCode}/merchant/store/contact` with the object
/// `{phone?, whatsapp?, email?}`. GET answers `{}` when nothing is stored.
/// PATCH is a FULL OBJECT REPLACEMENT, not a merge: only the keys that arrive
/// are stored, so a key left out of the body is CLEARED and `{}` clears all.
/// `null` and `""` are not valid values and the backend rejects them.
library;

/// Backend limit for the email (`EMAIL_MAX`).
const int contactEmailMaxLength = 254;

/// Backend phone/WhatsApp rule: one optional leading `+`, 8..15 digits, no
/// spaces or dashes (`PHONE_RE` in field-policies.ts).
final RegExp _phoneRe = RegExp(r'^\+?[0-9]{8,15}$');

/// Backend email rule (`EMAIL_RE`): one plain address, no scheme, no name.
final RegExp _emailRe = RegExp(
  r'^[A-Za-z0-9._%+-]+@[A-Za-z0-9](?:[A-Za-z0-9-]*[A-Za-z0-9])?'
  r'(?:\.[A-Za-z0-9](?:[A-Za-z0-9-]*[A-Za-z0-9])?)+$',
);

/// The three channels. A null channel is not stored.
class MerchantContact {
  const MerchantContact({this.phone, this.whatsapp, this.email});

  final String? phone;
  final String? whatsapp;
  final String? email;

  bool get isEmpty => phone == null && whatsapp == null && email == null;

  @override
  bool operator ==(Object other) =>
      other is MerchantContact &&
      other.phone == phone &&
      other.whatsapp == whatsapp &&
      other.email == email;

  @override
  int get hashCode => Object.hash(phone, whatsapp, email);

  @override
  String toString() => 'MerchantContact';
}

enum ContactPhoneIssue { badFormat }

enum ContactEmailIssue { tooLong, badFormat }

/// Empty means "no value" (the channel is cleared, never sent). A non-empty
/// value must match the backend rule exactly; nothing is trimmed or changed.
ContactPhoneIssue? validateContactPhone(String value) {
  if (value.isEmpty) return null;
  return _phoneRe.hasMatch(value) ? null : ContactPhoneIssue.badFormat;
}

ContactEmailIssue? validateContactEmail(String value) {
  if (value.isEmpty) return null;
  if (value.length > contactEmailMaxLength) return ContactEmailIssue.tooLong;
  return _emailRe.hasMatch(value) ? null : ContactEmailIssue.badFormat;
}

/// The final state to store, built from what the form holds. Empty text
/// becomes a null channel (to be omitted from the body).
MerchantContact contactFromText({
  required String phone,
  required String whatsapp,
  required String email,
}) => MerchantContact(
  phone: phone.isEmpty ? null : phone,
  whatsapp: whatsapp.isEmpty ? null : whatsapp,
  email: email.isEmpty ? null : email,
);

/// True when every present channel is valid.
bool isContactValid(MerchantContact c) =>
    validateContactPhone(c.phone ?? '') == null &&
    validateContactPhone(c.whatsapp ?? '') == null &&
    validateContactEmail(c.email ?? '') == null;
