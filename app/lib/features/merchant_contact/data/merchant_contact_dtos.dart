import 'package:multistore_app/core/error/app_error.dart';
import 'package:multistore_app/features/merchant_contact/domain/merchant_contact.dart';

const Set<String> _keys = {'phone', 'whatsapp', 'email'};

/// Contract-shaped parsing. `{}` is an empty contact. A wrong type, an
/// unknown key or a value the backend would never store is an
/// [InvalidDataError], never a guess and never a silent fix.
MerchantContact merchantContactFromJson(Map<String, dynamic> json) {
  for (final key in json.keys) {
    if (!_keys.contains(key)) throw const InvalidDataError();
  }
  String? channel(String key) {
    final v = json[key];
    if (v == null) return null;
    if (v is! String) throw const InvalidDataError();
    return v;
  }

  return MerchantContact(
    phone: channel('phone'),
    whatsapp: channel('whatsapp'),
    email: channel('email'),
  );
}

/// The PATCH body: the FULL final state. A present channel is sent as it is
/// (edited or not); a missing channel is OMITTED (the backend replaces the
/// whole object, so an omitted key is cleared). Never null, never "".
Map<String, dynamic> merchantContactBody(MerchantContact contact) =>
    <String, dynamic>{
      if (contact.phone != null) 'phone': contact.phone,
      if (contact.whatsapp != null) 'whatsapp': contact.whatsapp,
      if (contact.email != null) 'email': contact.email,
    };
