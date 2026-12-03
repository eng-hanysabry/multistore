import 'package:multistore_app/features/merchant_contact/domain/contact_failure.dart';
import 'package:multistore_app/features/merchant_contact/domain/merchant_contact.dart';
import 'package:multistore_app/l10n/generated/app_localizations.dart';

/// Localized text for a contact failure. Every string comes from the ARB
/// files; a network failure stays apart from a rejected value.
String contactFailureText(AppLocalizations l10n, ContactFailure failure) =>
    switch (failure.kind) {
      ContactFailureKind.validation => l10n.merchantContactErrorValidation,
      ContactFailureKind.accessRevoked => l10n.merchantAccessRevokedMessage,
      ContactFailureKind.network => l10n.merchantContactErrorNetwork,
      ContactFailureKind.rateLimited => l10n.merchantContactErrorRateLimited,
      ContactFailureKind.unauthorized => l10n.merchantContactErrorUnauthorized,
      ContactFailureKind.invalidData => l10n.merchantContactErrorInvalid,
      ContactFailureKind.cancelled ||
      ContactFailureKind.unexpected => l10n.merchantContactErrorUnexpected,
    };

String contactPhoneIssueText(AppLocalizations l10n, ContactPhoneIssue issue) =>
    switch (issue) {
      ContactPhoneIssue.badFormat => l10n.merchantContactPhoneInvalid,
    };

String contactEmailIssueText(AppLocalizations l10n, ContactEmailIssue issue) =>
    switch (issue) {
      ContactEmailIssue.tooLong => l10n.merchantContactEmailTooLong(
        contactEmailMaxLength,
      ),
      ContactEmailIssue.badFormat => l10n.merchantContactEmailInvalid,
    };
