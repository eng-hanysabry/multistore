/// Contact channel validation and safe link construction (M4). Mirrors the
/// server-side STM-22 field policies (field-policies.ts): phone/WhatsApp are
/// digits with an optional leading `+` (8-15 digits); email is a single
/// plain address. Links are built only from already-validated values;
/// invalid or empty values produce null and are never shown or launched.
library;

final RegExp _phonePattern = RegExp(r'^\+?[0-9]{8,15}$');
final RegExp _emailPattern = RegExp(
  r'^[A-Za-z0-9._%+-]+@[A-Za-z0-9](?:[A-Za-z0-9-]*[A-Za-z0-9])?'
  r'(?:\.[A-Za-z0-9](?:[A-Za-z0-9-]*[A-Za-z0-9])?)+$',
);

const int _emailMaxLength = 254;

bool isValidPhone(String? value) =>
    value != null && _phonePattern.hasMatch(value);

bool isValidEmail(String? value) =>
    value != null &&
    value.length <= _emailMaxLength &&
    _emailPattern.hasMatch(value);

/// tel: link for the dialer, keeping the validated value unchanged.
Uri? phoneLink(String? value) =>
    isValidPhone(value) ? Uri(scheme: 'tel', path: value!) : null;

/// wa.me link. wa.me takes digits only, so a leading `+` is stripped.
Uri? whatsAppLink(String? value) {
  if (!isValidPhone(value)) return null;
  final digits = value!.startsWith('+') ? value.substring(1) : value;
  return Uri.parse('https://wa.me/$digits');
}

/// mailto: link for the mail app.
Uri? emailLink(String? value) =>
    isValidEmail(value) ? Uri(scheme: 'mailto', path: value!) : null;

/// Opens a contact link on the device. No url_launcher dependency is
/// approved yet (see the M4 blocker), so the production implementation
/// reports unavailability; tests substitute a fake.
abstract class ContactLauncher {
  /// Opens [uri] in the matching external app. Returns false when the
  /// device cannot open it (including the current no-launcher build).
  Future<bool> open(Uri uri);
}
