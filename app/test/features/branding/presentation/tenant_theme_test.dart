import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:multistore_app/features/branding/branding.dart';

void main() {
  final base = ThemeData(
    colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF607D8B)),
  );

  test('no profile keeps the default theme', () {
    expect(identical(tenantTheme(base, null), base), isTrue);
  });

  test('invalid or missing colors keep the default theme', () {
    expect(
      identical(tenantTheme(base, const StoreProfile(displayName: 'X')), base),
      isTrue,
    );
  });

  test('a valid primary color derives a new scheme', () {
    final theme = tenantTheme(
      base,
      const StoreProfile(displayName: 'X', primaryColor: '#112233'),
    );
    expect(identical(theme, base), isFalse);
    expect(theme.colorScheme.primary, isNot(base.colorScheme.primary));
  });

  test('a valid secondary color is applied; invalid keeps the seeded one', () {
    final theme = tenantTheme(
      base,
      const StoreProfile(
        displayName: 'X',
        primaryColor: '#112233',
        secondaryColor: '#aabbcc',
      ),
    );
    expect(theme.colorScheme.secondary, const Color(0xFFAABBCC));
    final fallback = tenantTheme(
      base,
      const StoreProfile(displayName: 'X', primaryColor: '#112233'),
    );
    expect(fallback.colorScheme.secondary, isNot(const Color(0xFFAABBCC)));
  });
}
