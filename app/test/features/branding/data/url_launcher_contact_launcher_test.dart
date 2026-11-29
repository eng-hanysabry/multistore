import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:multistore_app/features/branding/branding.dart';
import 'package:multistore_app/features/branding/data/url_launcher_contact_launcher.dart';
import 'package:url_launcher/url_launcher.dart' as url_launcher;

/// UrlLauncherContactLauncher (IP-6 finalization): the production
/// ContactLauncher wired to url_launcher, tested with an injected launch
/// call so no real system app ever opens.
void main() {
  late List<({Uri uri, url_launcher.LaunchMode mode})> calls;
  late Future<bool> Function(Uri, url_launcher.LaunchMode) behavior;

  UrlLauncherContactLauncher buildLauncher() => UrlLauncherContactLauncher(
    launch: (uri, mode) {
      calls.add((uri: uri, mode: mode));
      return behavior(uri, mode);
    },
  );

  setUp(() {
    calls = [];
    behavior = (uri, mode) async => true;
  });

  test(
    'phone channel: the validated tel: link is launched unchanged',
    () async {
      final uri = phoneLink('+201098055971')!;
      final opened = await buildLauncher().open(uri);
      expect(opened, isTrue);
      expect(calls.single.uri, Uri(scheme: 'tel', path: '+201098055971'));
      expect(calls.single.uri.scheme, 'tel');
    },
  );

  test(
    'whatsapp channel: wa.me link uses digits only, no message text',
    () async {
      final uri = whatsAppLink('+201098055971')!;
      await buildLauncher().open(uri);
      expect(calls.single.uri.toString(), 'https://wa.me/201098055971');
      expect(calls.single.uri.query, isEmpty);
    },
  );

  test(
    'email channel: the validated mailto: link is launched unchanged',
    () async {
      final uri = emailLink('store@example.com')!;
      await buildLauncher().open(uri);
      expect(
        calls.single.uri,
        Uri(scheme: 'mailto', path: 'store@example.com'),
      );
    },
  );

  test('every launch uses LaunchMode.externalApplication', () async {
    final launcher = buildLauncher();
    await launcher.open(phoneLink('+201098055971')!);
    await launcher.open(emailLink('a@b.co')!);
    await launcher.open(whatsAppLink('+201098055971')!);
    expect(calls, hasLength(3));
    for (final call in calls) {
      expect(call.mode, url_launcher.LaunchMode.externalApplication);
    }
  });

  test('a successful launch returns true', () async {
    behavior = (uri, mode) async => true;
    expect(await buildLauncher().open(phoneLink('201098055971')!), isTrue);
  });

  test(
    'plugin false (no app can handle the link) returns false, no crash',
    () async {
      behavior = (uri, mode) async => false;
      expect(await buildLauncher().open(phoneLink('201098055971')!), isFalse);
    },
  );

  test('PlatformException returns false instead of crashing', () async {
    behavior = (uri, mode) =>
        throw PlatformException(code: 'ACTIVITY_NOT_FOUND');
    expect(await buildLauncher().open(phoneLink('201098055971')!), isFalse);
  });

  test('any unexpected error returns false instead of crashing', () async {
    behavior = (uri, mode) => throw StateError('unexpected');
    expect(await buildLauncher().open(phoneLink('201098055971')!), isFalse);
  });

  test(
    'a broken value that reaches the layer returns false, not a crash',
    () async {
      behavior = (uri, mode) => throw const FormatException('Cannot parse');
      expect(await buildLauncher().open(Uri()), isFalse);
    },
  );

  test(
    'invalid channel values never produce a link, so nothing is launched',
    () async {
      expect(phoneLink('not-a-phone'), isNull);
      expect(phoneLink('123'), isNull);
      expect(whatsAppLink('abc'), isNull);
      expect(emailLink('not-an-email'), isNull);
      expect(emailLink(null), isNull);
      // The screen renders no tile for a null link, so open is unreachable for
      // invalid values; nothing here ever reaches the launcher.
      expect(calls, isEmpty);
    },
  );
}
