import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:multistore_app/features/admin/domain/admin_failure.dart';
import 'package:multistore_app/features/admin/presentation/admin_error_text.dart';
import 'package:multistore_app/l10n/generated/app_localizations.dart';

/// The operator-facing text for every admin failure kind, in both locales
/// (IP-8 Phase 4, spec 8.5): the app's own words, never a server message, and
/// never an empty string.
void main() {
  final kinds = <AdminFailureKind, String>{
    AdminFailureKind.unauthenticated: 'adminErrorUnauthenticated',
    AdminFailureKind.forbidden: 'adminErrorForbidden',
    AdminFailureKind.stepUpRequired: 'adminErrorStepUp',
    AdminFailureKind.notFound: 'adminErrorNotFound',
    AdminFailureKind.validation: 'adminErrorValidation',
    AdminFailureKind.conflict: 'adminErrorConflict',
    AdminFailureKind.invalidState: 'adminErrorInvalidState',
    AdminFailureKind.unavailable: 'adminErrorUnavailable',
    AdminFailureKind.network: 'adminErrorNetwork',
    AdminFailureKind.rateLimited: 'adminErrorRateLimited',
    AdminFailureKind.invalidData: 'adminErrorInvalidData',
    AdminFailureKind.unexpected: 'adminErrorUnexpected',
  };

  Future<AppLocalizations> load(Locale locale) =>
      AppLocalizations.delegate.load(locale);

  test('every failure kind has its own English text', () async {
    final l10n = await load(const Locale('en'));
    final seen = <String>{};
    for (final entry in kinds.entries) {
      final text = adminFailureText(l10n, AdminFailure(entry.key));
      expect(text, isNotEmpty, reason: '${entry.key}');
      expect(
        text.contains('Exception') || text.contains('Error:'),
        isFalse,
        reason: '${entry.key} must not leak a server message',
      );
      expect(
        seen.add(text),
        isTrue,
        reason: '${entry.key} reuses another text',
      );
    }
    expect(
      adminFailureText(l10n, const AdminFailure(AdminFailureKind.forbidden)),
      'This account is not allowed to perform admin operations.',
    );
  });

  test('every failure kind has its own Arabic text', () async {
    final l10n = await load(const Locale('ar'));
    final seen = <String>{};
    for (final entry in kinds.entries) {
      final text = adminFailureText(l10n, AdminFailure(entry.key));
      expect(text, isNotEmpty, reason: '${entry.key}');
      expect(
        text.contains(RegExp(r'[A-Za-z]{4,}')),
        isFalse,
        reason: '${entry.key} must be Arabic, not English',
      );
      expect(
        seen.add(text),
        isTrue,
        reason: '${entry.key} reuses another text',
      );
    }
    expect(
      adminFailureText(l10n, const AdminFailure(AdminFailureKind.notFound)),
      'لم يعد هذا السجل موجودًا.',
    );
  });

  test('a step-up failure is the one that asks for the password again', () {
    const stepUp = AdminFailure(AdminFailureKind.stepUpRequired);
    const forbidden = AdminFailure(AdminFailureKind.forbidden);
    expect(stepUp.needsStepUp, isTrue);
    expect(forbidden.needsStepUp, isFalse);
    expect(stepUp.isAccessLoss, isFalse);
    expect(forbidden.isAccessLoss, isTrue);
    expect(
      const AdminFailure(AdminFailureKind.network).outcomeUnknown,
      isTrue,
      reason: 'a network failure on a write must reload, not report success',
    );
  });
}
