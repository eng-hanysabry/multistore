import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:multistore_app/l10n/generated/app_localizations.dart';

List<String> _texts(AppLocalizations l) => [
  l.merchantMediaTitle,
  l.merchantMediaLoading,
  l.merchantMediaEmpty,
  l.merchantMediaReadOnly,
  l.merchantMediaAdd,
  l.merchantMediaReplace,
  l.merchantMediaDelete,
  l.merchantMediaUpload,
  l.merchantMediaDiscard,
  l.merchantMediaCancelUpload,
  l.merchantMediaPendingTitle,
  l.merchantMediaPendingReplaceTitle,
  l.merchantMediaUploading,
  l.merchantMediaReplacing,
  l.merchantMediaDeleting,
  l.merchantMediaImageLabel,
  l.merchantMediaImageUnavailable,
  l.merchantMediaUploaded,
  l.merchantMediaReplaced,
  l.merchantMediaDeleted,
  l.merchantMediaDeleteConfirmTitle,
  l.merchantMediaDeleteConfirmMessage,
  l.merchantMediaIssueEmpty,
  l.merchantMediaIssueTooLarge,
  l.merchantMediaIssueUnsupported,
  l.merchantMediaPickerUnavailable,
  l.merchantMediaErrorValidation,
  l.merchantMediaErrorInvalidImage,
  l.merchantMediaErrorUnsupportedType,
  l.merchantMediaErrorTooLarge,
  l.merchantMediaErrorDimensions,
  l.merchantMediaErrorPublished,
  l.merchantMediaErrorIdempotency,
  l.merchantMediaErrorStorage,
  l.merchantMediaErrorNotFound,
  l.merchantMediaErrorNetwork,
  l.merchantMediaErrorRateLimited,
  l.merchantMediaErrorUnauthorized,
  l.merchantMediaErrorInvalid,
  l.merchantMediaErrorCancelled,
  l.merchantMediaErrorUnexpected,
  l.merchantProductPublishNeedsImage,
];

/// Every Product Media string exists, is not empty, and is really translated
/// (the Arabic text differs from the English one).
void main() {
  test('Product Media strings: EN and AR are complete and different', () async {
    final en = await AppLocalizations.delegate.load(const Locale('en'));
    final ar = await AppLocalizations.delegate.load(const Locale('ar'));
    final a = _texts(en);
    final b = _texts(ar);
    expect(a.length, b.length);
    for (var i = 0; i < a.length; i++) {
      expect(a[i].trim(), isNotEmpty, reason: 'en #$i');
      expect(b[i].trim(), isNotEmpty, reason: 'ar #$i');
      expect(b[i], isNot(a[i]), reason: 'ar #$i is translated');
    }
  });
}
