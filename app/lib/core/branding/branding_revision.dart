import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Per-store "the saved branding changed" counter (IP-7 M5).
///
/// The Merchant branding feature bumps it after the backend confirms a save;
/// the public store profile reads it, so it is fetched again for THAT store
/// only. It lives in `core/` because Merchant and Customer features may not
/// import each other. It carries no data: only a number per tenant code.
class BrandingRevision extends Notifier<int> {
  BrandingRevision(this.tenantCode);

  final String tenantCode;

  @override
  int build() => 0;

  void bump() => state++;
}

final brandingRevisionProvider =
    NotifierProvider.family<BrandingRevision, int, String>(
      BrandingRevision.new,
    );
