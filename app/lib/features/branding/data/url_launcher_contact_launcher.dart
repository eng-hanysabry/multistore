import 'package:url_launcher/url_launcher.dart' as url_launcher;

import 'package:multistore_app/features/branding/domain/contact_links.dart';

/// Launch call used by [UrlLauncherContactLauncher]. Injected in tests so no
/// real system app is ever opened (IP-6 finalization).
typedef ContactLaunchCall = Future<bool> Function(
  Uri uri,
  url_launcher.LaunchMode mode,
);

/// Production [ContactLauncher] backed by the url_launcher plugin. Opens
/// tel:, mailto: and https://wa.me/ links in the matching external app via
/// LaunchMode.externalApplication.
///
/// Failure is reported, never faked: a plugin `false` (no app can handle the
/// link), a PlatformException, or any unexpected error (including a broken
/// value that somehow reaches this layer) all return false and the UI shows
/// the localized unavailable notice. canLaunchUrl is not consulted: Android
/// package visibility makes it unreliable, so the real launch attempt's
/// result is what decides. No data is sent to any backend and nothing is
/// stored.
class UrlLauncherContactLauncher implements ContactLauncher {
  UrlLauncherContactLauncher({ContactLaunchCall? launch})
    : _launch = launch ?? _pluginLaunch;

  final ContactLaunchCall _launch;

  static Future<bool> _pluginLaunch(Uri uri, url_launcher.LaunchMode mode) =>
      url_launcher.launchUrl(uri, mode: mode);

  @override
  Future<bool> open(Uri uri) async {
    try {
      return await _launch(uri, url_launcher.LaunchMode.externalApplication);
    } catch (_) {
      // Plugin false is returned, not thrown; anything thrown here (platform
      // exception or an unexpected error) means the channel did not open.
      return false;
    }
  }
}
