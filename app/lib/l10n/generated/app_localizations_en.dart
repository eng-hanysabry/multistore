// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'MultiStore';

  @override
  String get foundationReady => 'Foundation ready';

  @override
  String get storeEntryTitle => 'Enter a store';

  @override
  String get storeEntryHint => 'Store code';

  @override
  String get storeEntryButton => 'Open store';

  @override
  String get storeEntryInvalid => 'Enter a store code';

  @override
  String storeHomeTitle(String tenantCode) {
    return 'Store $tenantCode';
  }

  @override
  String get categoriesTitle => 'Categories';

  @override
  String get categoriesEmpty => 'No categories yet';

  @override
  String get productsTitle => 'Products';

  @override
  String get productsEmpty => 'No products yet';

  @override
  String get searchTitle => 'Search';

  @override
  String get searchHint => 'Search products';

  @override
  String get searchIdle => 'Type to search this store';

  @override
  String get searchEmpty => 'No matching products';

  @override
  String get storeNotFoundTitle => 'Store not found';

  @override
  String get storeNotFoundMessage => 'Check the store code and try again.';

  @override
  String get productNotFoundTitle => 'Product not available';

  @override
  String get routeNotFoundTitle => 'Page not found';

  @override
  String get errorGeneric => 'Something went wrong';

  @override
  String get errorConnection =>
      'No connection. Check your network and try again.';

  @override
  String get errorTimeout => 'The request timed out. Try again.';

  @override
  String get rateLimitedTitle => 'Too many requests';

  @override
  String rateLimitedWait(int seconds) {
    return 'You can retry in $seconds s';
  }

  @override
  String get retry => 'Retry';

  @override
  String get back => 'Back';

  @override
  String get imageUnavailable => 'Image unavailable';

  @override
  String get priceUnavailable => 'Price unavailable';

  @override
  String get authSignIn => 'Sign in';

  @override
  String get authSignOut => 'Sign out';

  @override
  String get authRegisterTitle => 'Create account';

  @override
  String get authEmailHint => 'Email';

  @override
  String get authPasswordHint => 'Password';

  @override
  String get authNewPasswordHint => 'New password';

  @override
  String get authEmailInvalid => 'Enter a valid email address';

  @override
  String get authPasswordTooShort => 'Password must be at least 8 characters';

  @override
  String get authCodeHint => '6-digit code';

  @override
  String get authCodeInvalid => 'Enter the 6-digit code from the email';

  @override
  String get authRegisterButton => 'Create account';

  @override
  String get authRegisterSuccess =>
      'If this address can be registered, a verification code is on its way.';

  @override
  String get authVerifyTitle => 'Verify your email';

  @override
  String authVerifyMessage(String email) {
    return 'Enter the 6-digit code we sent to $email.';
  }

  @override
  String get authVerifyButton => 'Verify';

  @override
  String get authVerifySuccess => 'Email verified. Welcome!';

  @override
  String get authResendButton => 'Resend code';

  @override
  String authResendCooldown(int seconds) {
    return 'You can resend in $seconds s';
  }

  @override
  String get authLoginTitle => 'Sign in';

  @override
  String get authLoginButton => 'Sign in';

  @override
  String get authInvalidCredentials => 'Invalid email or password.';

  @override
  String get authEmailNotVerified => 'Verify your email before signing in.';

  @override
  String get authCodeInvalidError => 'The code is invalid.';

  @override
  String get authCodeExpired => 'The code has expired.';

  @override
  String get authCodeTooManyAttempts =>
      'Too many attempts. Request a new code.';

  @override
  String get authDailyCodeCap => 'Too many codes requested today.';

  @override
  String get authSessionPersistError =>
      'We could not keep you signed in on this device. You can sign in manually.';

  @override
  String get authResetRequestTitle => 'Reset password';

  @override
  String get authResetRequestButton => 'Send reset code';

  @override
  String get authResetRequestSuccess =>
      'If this address is registered, a reset code is on its way.';

  @override
  String get authResetConfirmTitle => 'Choose a new password';

  @override
  String get authResetConfirmButton => 'Reset password';

  @override
  String get authResetConfirmSuccess =>
      'Password updated. You can sign in now.';

  @override
  String get authForgotPassword => 'Forgot password?';

  @override
  String get authNoAccount => 'No account yet? Create one';

  @override
  String get authHaveAccount => 'Already have an account? Sign in';

  @override
  String get authGoToVerify => 'Verify email';

  @override
  String get authSignedInAs => 'Signed in';

  @override
  String get favoritesTitle => 'Favorites';

  @override
  String get favoritesEmpty => 'No favorites yet';

  @override
  String get favoritesLoginPrompt => 'Sign in to use favorites';

  @override
  String get favoriteAdd => 'Add to favorites';

  @override
  String get favoriteRemove => 'Remove from favorites';

  @override
  String get contactStoreTitle => 'Contact Store';

  @override
  String get contactStoreEmpty => 'No contact channels published yet';

  @override
  String get contactPhone => 'Phone';

  @override
  String get contactWhatsapp => 'WhatsApp';

  @override
  String get contactEmail => 'Email';

  @override
  String get contactOpenUnsupported =>
      'Couldn\'t open this contact channel on your device';

  @override
  String get merchantLoginTitle => 'Merchant sign in';

  @override
  String get merchantLoginHint =>
      'Sign in with your merchant account to manage your stores.';

  @override
  String get merchantStoresTitle => 'Your stores';

  @override
  String get merchantStoresHint => 'Choose a store to manage.';

  @override
  String merchantStoreCode(String tenantCode) {
    return 'Store code: $tenantCode';
  }

  @override
  String get merchantStoresEmptyTitle => 'No stores available';

  @override
  String get merchantStoresEmptyMessage =>
      'This account has no active store access.';

  @override
  String get merchantAccessDeniedTitle => 'Access denied';

  @override
  String get merchantAccessDeniedMessage =>
      'This area is only available to merchant accounts.';

  @override
  String get merchantAccessDeniedBack => 'Go back';

  @override
  String get merchantAccessRevokedMessage =>
      'You no longer have access to that store.';

  @override
  String get merchantStoreNotFoundTitle => 'Store not available';

  @override
  String get merchantStoreNotFoundMessage =>
      'This store is not available for your account.';

  @override
  String get merchantBackToStores => 'Back to stores';

  @override
  String get merchantSessionExpired =>
      'Your session has expired. Sign in again.';

  @override
  String get merchantLoading => 'Loading your stores';

  @override
  String get merchantErrorNetwork =>
      'No connection. Check your network and try again.';

  @override
  String get merchantErrorAuth => 'We could not verify your merchant access.';

  @override
  String get merchantErrorInvalid =>
      'The server sent a response we could not read.';

  @override
  String get merchantErrorUnexpected => 'Something went wrong. Try again.';

  @override
  String get merchantLogout => 'Sign out';

  @override
  String get merchantLogoutConfirmTitle => 'Sign out?';

  @override
  String get merchantLogoutConfirmMessage =>
      'You will need to sign in again to manage your stores.';

  @override
  String get merchantLogoutCancel => 'Cancel';

  @override
  String get merchantSwitchStore => 'Switch store';

  @override
  String merchantDashboardGreeting(String storeName) {
    return 'Welcome, $storeName';
  }

  @override
  String get merchantNavTitle => 'Store tools';

  @override
  String get merchantTileCategories => 'Categories';

  @override
  String get merchantTileProducts => 'Products';

  @override
  String get merchantTileMedia => 'Product media';

  @override
  String get merchantTileBranding => 'Branding';

  @override
  String get merchantTileContact => 'Contact';

  @override
  String get merchantTileLogo => 'Store logo';

  @override
  String get merchantFeatureSoon => 'Coming soon';

  @override
  String get merchantCategoriesTitle => 'Categories';

  @override
  String get merchantCategoriesLoading => 'Loading categories';

  @override
  String get merchantCategoriesEmptyTitle => 'No categories yet';

  @override
  String get merchantCategoriesEmptyMessage =>
      'Create your first category to organize your products.';

  @override
  String get merchantCategoriesPublishedSection => 'Published';

  @override
  String get merchantCategoriesDraftsSection => 'Drafts';

  @override
  String get merchantCategoryStatusPublished => 'Published';

  @override
  String get merchantCategoryStatusDraft => 'Draft';

  @override
  String get merchantCategoryCreate => 'New category';

  @override
  String get merchantCategoryCreateTitle => 'New category';

  @override
  String get merchantCategoryCreateSubmit => 'Create';

  @override
  String get merchantCategoryRenameTitle => 'Rename category';

  @override
  String get merchantCategoryRename => 'Rename';

  @override
  String get merchantCategoryRenameSubmit => 'Save';

  @override
  String get merchantCategoryNameLabel => 'Category name';

  @override
  String get merchantCategoryNameEmpty => 'Enter a category name.';

  @override
  String merchantCategoryNameTooLong(int max) {
    return 'The name can be at most $max characters.';
  }

  @override
  String get merchantCategoryCancel => 'Cancel';

  @override
  String get merchantCategoryPublish => 'Publish';

  @override
  String get merchantCategoryUnpublish => 'Unpublish';

  @override
  String get merchantCategoryDelete => 'Delete';

  @override
  String get merchantCategoryActions => 'Category actions';

  @override
  String get merchantCategoryUnpublishConfirmTitle => 'Unpublish category?';

  @override
  String merchantCategoryUnpublishConfirmMessage(String name) {
    return '\"$name\" will no longer be visible to customers.';
  }

  @override
  String get merchantCategoryDeleteConfirmTitle => 'Delete category?';

  @override
  String merchantCategoryDeleteConfirmMessage(String name) {
    return '\"$name\" will be deleted permanently. This cannot be undone.';
  }

  @override
  String get merchantCategoryCreated => 'Category created as a draft.';

  @override
  String get merchantCategoryRenamed => 'Category renamed.';

  @override
  String get merchantCategoryPublished => 'Category published.';

  @override
  String get merchantCategoryUnpublished => 'Category unpublished.';

  @override
  String get merchantCategoryDeleted => 'Category deleted.';

  @override
  String get merchantCategoriesStale =>
      'Your last change was saved, but the list could not be refreshed. It may be out of date.';

  @override
  String get merchantCategoriesRefresh => 'Refresh';

  @override
  String get merchantCategoryErrorValidation =>
      'The category name was rejected. Check it and try again.';

  @override
  String get merchantCategoryErrorInvalidState =>
      'This category is not in a state that allows that action. The list was refreshed.';

  @override
  String get merchantCategoryErrorInUse =>
      'This category still has products. Remove them from it before deleting.';

  @override
  String get merchantCategoryErrorHasPublishedProducts =>
      'This category has published products. Unpublish those products first.';

  @override
  String get merchantCategoryErrorNotFound =>
      'This category no longer exists. The list was refreshed.';

  @override
  String get merchantCategoryErrorIdempotencyConflict =>
      'That request conflicts with an earlier one. Try again.';

  @override
  String get merchantCategoryErrorNetwork =>
      'No connection. We could not confirm the change, so check the list before trying again.';

  @override
  String get merchantCategoryErrorRateLimited =>
      'Too many requests. Wait a moment and try again.';

  @override
  String get merchantCategoryErrorUnauthorized =>
      'Your session could not be verified. Sign in again.';

  @override
  String get merchantCategoryErrorInvalid =>
      'The server sent a response we could not read. Refresh the list before trying again.';

  @override
  String get merchantCategoryErrorUnexpected =>
      'Something went wrong. Try again.';

  @override
  String get merchantProductsTitle => 'Products';

  @override
  String get merchantProductsLoading => 'Loading products';

  @override
  String get merchantProductsEmptyTitle => 'No products yet';

  @override
  String get merchantProductsEmptyMessage =>
      'Create your first product. It starts as a draft.';

  @override
  String get merchantProductsNoMatches =>
      'No products match your search or filter.';

  @override
  String get merchantProductsSearchHint => 'Search products';

  @override
  String get merchantProductsFilterAll => 'All';

  @override
  String get merchantProductsFilterDraft => 'Drafts';

  @override
  String get merchantProductsFilterPublished => 'Published';

  @override
  String get merchantProductStatusDraft => 'Draft';

  @override
  String get merchantProductStatusPublished => 'Published';

  @override
  String get merchantProductCreate => 'New product';

  @override
  String get merchantProductCreateTitle => 'New product';

  @override
  String get merchantProductEditTitle => 'Edit product';

  @override
  String get merchantProductDetailsTitle => 'Product';

  @override
  String get merchantProductDetailsLoading => 'Loading product';

  @override
  String get merchantProductCreateSubmit => 'Create';

  @override
  String get merchantProductSaveSubmit => 'Save';

  @override
  String get merchantProductEdit => 'Edit';

  @override
  String get merchantProductDelete => 'Delete';

  @override
  String get merchantProductPublish => 'Publish';

  @override
  String get merchantProductUnpublish => 'Unpublish';

  @override
  String get merchantProductCancel => 'Cancel';

  @override
  String get merchantProductNameLabel => 'Product name';

  @override
  String get merchantProductDescriptionLabel => 'Description (optional)';

  @override
  String get merchantProductCategoryLabel => 'Category (optional)';

  @override
  String get merchantProductCategoryNone => 'No category';

  @override
  String merchantProductCategoryDraftOption(String name) {
    return '$name (draft)';
  }

  @override
  String get merchantProductCategoriesUnavailable =>
      'Categories could not be loaded. The current category stays as it is.';

  @override
  String get merchantProductPriceLabel => 'Price (optional)';

  @override
  String get merchantProductCurrencyLabel => 'Currency (3 letters)';

  @override
  String get merchantProductNameEmpty => 'Enter a product name.';

  @override
  String merchantProductNameTooLong(int max) {
    return 'The name can be at most $max characters.';
  }

  @override
  String merchantProductDescriptionTooLong(int max) {
    return 'The description can be at most $max characters.';
  }

  @override
  String get merchantProductCategoryInvalid =>
      'Choose a category from the list.';

  @override
  String get merchantProductPriceInvalid =>
      'Enter the price as a number, for example 10 or 10.50.';

  @override
  String get merchantProductPriceNegative => 'The price cannot be negative.';

  @override
  String get merchantProductPriceTooManyDecimals =>
      'The price can have at most 3 decimal places.';

  @override
  String get merchantProductPriceTooLarge => 'The price is too large.';

  @override
  String get merchantProductPriceNeedsCurrency =>
      'Enter a currency for this price.';

  @override
  String get merchantProductCurrencyNeedsPrice =>
      'Enter a price for this currency, or clear the currency.';

  @override
  String get merchantProductCurrencyInvalid =>
      'Use exactly 3 letters, for example EGP. The code is checked for its shape only, not against the ISO 4217 list.';

  @override
  String get merchantProductCannotClear =>
      'Clearing this field is not available yet. Enter a new value or keep the current one.';

  @override
  String get merchantProductNoChanges => 'Nothing was changed.';

  @override
  String get merchantProductDetailsDescription => 'Description';

  @override
  String get merchantProductDetailsCategory => 'Category';

  @override
  String get merchantProductDetailsPrice => 'Price';

  @override
  String get merchantProductDetailsStatus => 'Status';

  @override
  String get merchantProductDetailsCreated => 'Created';

  @override
  String get merchantProductDetailsUpdated => 'Last updated';

  @override
  String get merchantProductDetailsPublished => 'Published on';

  @override
  String get merchantProductNoDescription => 'No description';

  @override
  String get merchantProductNoPrice => 'No price';

  @override
  String get merchantProductNoCategory => 'No category';

  @override
  String get merchantProductCategoryUnknown => 'Category (name unavailable)';

  @override
  String merchantProductPriceValue(String amount, String currency) {
    return '$amount $currency';
  }

  @override
  String get merchantProductDeleteConfirmTitle => 'Delete product?';

  @override
  String merchantProductDeleteConfirmMessage(String name) {
    return '\"$name\" will be deleted permanently. This cannot be undone.';
  }

  @override
  String get merchantProductUnpublishConfirmTitle => 'Unpublish product?';

  @override
  String merchantProductUnpublishConfirmMessage(String name) {
    return '\"$name\" will no longer be visible to customers.';
  }

  @override
  String get merchantProductCreated => 'Product created as a draft.';

  @override
  String get merchantProductUpdated => 'Product updated.';

  @override
  String get merchantProductDeleted => 'Product deleted.';

  @override
  String get merchantProductPublished => 'Product published.';

  @override
  String get merchantProductUnpublished => 'Product unpublished.';

  @override
  String get merchantProductErrorValidation =>
      'The server rejected the product details. Check them and try again.';

  @override
  String get merchantProductErrorInvalidState =>
      'This product is not in a state that allows that action. It was refreshed.';

  @override
  String get merchantProductErrorNotFound =>
      'This product or the chosen category no longer exists.';

  @override
  String get merchantProductErrorCategoryNotPublished =>
      'The product\'s category is not published. Publish the category first, then publish the product.';

  @override
  String get merchantProductErrorImageRequired =>
      'Add at least one active image to this product before publishing.';

  @override
  String get merchantProductErrorHasMedia =>
      'This product has media and cannot be deleted.';

  @override
  String get merchantProductErrorIdempotencyConflict =>
      'That request conflicts with an earlier one. Try again.';

  @override
  String get merchantProductErrorNetwork =>
      'No connection. We could not confirm the change, so check the product before trying again.';

  @override
  String get merchantProductErrorRateLimited =>
      'Too many requests. Wait a moment and try again.';

  @override
  String get merchantProductErrorUnauthorized =>
      'Your session could not be verified. Sign in again.';

  @override
  String get merchantProductErrorInvalid =>
      'The server sent a response we could not read. Refresh before trying again.';

  @override
  String get merchantProductErrorUnexpected =>
      'Something went wrong. Try again.';

  @override
  String get merchantMediaTitle => 'Images';

  @override
  String get merchantMediaLoading => 'Loading images';

  @override
  String get merchantMediaEmpty =>
      'No images yet. Add at least one image before publishing.';

  @override
  String get merchantMediaReadOnly =>
      'Unpublish the product to change its images.';

  @override
  String get merchantMediaAdd => 'Add image';

  @override
  String get merchantMediaReplace => 'Replace';

  @override
  String get merchantMediaDelete => 'Delete';

  @override
  String get merchantMediaUpload => 'Upload';

  @override
  String get merchantMediaDiscard => 'Discard';

  @override
  String get merchantMediaCancelUpload => 'Cancel upload';

  @override
  String get merchantMediaPendingTitle => 'Selected image (not uploaded yet)';

  @override
  String get merchantMediaPendingReplaceTitle =>
      'Selected replacement (not uploaded yet)';

  @override
  String get merchantMediaUploading => 'Uploading image';

  @override
  String get merchantMediaReplacing => 'Replacing image';

  @override
  String get merchantMediaDeleting => 'Deleting image';

  @override
  String get merchantMediaImageLabel => 'Product image';

  @override
  String get merchantMediaImageUnavailable => 'This image could not be loaded.';

  @override
  String get merchantMediaUploaded => 'Image uploaded.';

  @override
  String get merchantMediaReplaced => 'Image replaced.';

  @override
  String get merchantMediaDeleted => 'Image deleted.';

  @override
  String get merchantMediaDeleteConfirmTitle => 'Delete this image?';

  @override
  String get merchantMediaDeleteConfirmMessage =>
      'The image is removed from the product. This cannot be undone.';

  @override
  String get merchantMediaIssueEmpty => 'The selected file is empty.';

  @override
  String get merchantMediaIssueTooLarge =>
      'The image is larger than 5 MB. Choose a smaller one.';

  @override
  String get merchantMediaIssueUnsupported =>
      'Only JPEG, PNG and WebP images are supported.';

  @override
  String get merchantMediaPickerUnavailable =>
      'The photo picker could not be opened.';

  @override
  String get merchantMediaRecoveredNotice =>
      'The app restarted while you were choosing an image. The image was recovered. Open the product to upload it.';

  @override
  String get merchantMediaRecoveredOpen => 'Open product';

  @override
  String get merchantMediaRecoveryFailed =>
      'The app restarted while you were choosing an image and the image could not be recovered. Choose it again.';

  @override
  String get merchantMediaErrorValidation =>
      'The image request was not valid. Choose the image again.';

  @override
  String get merchantMediaErrorInvalidImage =>
      'The server could not read this file as an image. Choose another image.';

  @override
  String get merchantMediaErrorUnsupportedType =>
      'The server does not accept this image format. Use JPEG, PNG or WebP.';

  @override
  String get merchantMediaErrorTooLarge =>
      'The server rejected the image because it is larger than 5 MB.';

  @override
  String get merchantMediaErrorDimensions =>
      'The image is wider or taller than 4000 pixels. Choose a smaller one.';

  @override
  String get merchantMediaErrorPublished =>
      'Images cannot be changed while the product is published. Unpublish it first. The product was refreshed.';

  @override
  String get merchantMediaErrorIdempotency =>
      'That request conflicts with an earlier one. Choose the image again.';

  @override
  String get merchantMediaErrorStorage =>
      'The image could not be stored. Nothing was saved. Try again.';

  @override
  String get merchantMediaErrorNotFound =>
      'This image or product no longer exists. The list was refreshed.';

  @override
  String get merchantMediaErrorNetwork =>
      'No connection. We could not confirm the change. Your selected image is kept; retry, or check the list first.';

  @override
  String get merchantMediaErrorRateLimited =>
      'Too many requests. Wait a moment and try again. Your selected image is kept.';

  @override
  String get merchantMediaErrorUnauthorized =>
      'Your session could not be verified. Sign in again.';

  @override
  String get merchantMediaErrorInvalid =>
      'The server sent a response we could not read. The list was refreshed.';

  @override
  String get merchantMediaErrorCancelled =>
      'Cancelled. The list was refreshed to check what the server saved. Your selected image is kept.';

  @override
  String get merchantMediaErrorUnexpected => 'Something went wrong. Try again.';

  @override
  String get merchantProductPublishNeedsImage =>
      'Add at least one image before publishing.';

  @override
  String get merchantBrandingTitle => 'Store branding';

  @override
  String get merchantBrandingLoading => 'Loading branding';

  @override
  String get merchantBrandingNameLabel => 'Store name';

  @override
  String get merchantBrandingNameEmpty => 'Enter a store name.';

  @override
  String merchantBrandingNameTooLong(int max) {
    return 'The store name can have at most $max characters.';
  }

  @override
  String get merchantBrandingPrimaryLabel => 'Primary color';

  @override
  String get merchantBrandingSecondaryLabel => 'Secondary color (optional)';

  @override
  String get merchantBrandingColorHint => '#RRGGBB';

  @override
  String get merchantBrandingColorEmpty => 'Enter a color as #RRGGBB.';

  @override
  String get merchantBrandingColorInvalid =>
      'Use the format #RRGGBB, for example #1A73E8.';

  @override
  String merchantBrandingPickColor(String color) {
    return 'Pick $color';
  }

  @override
  String get merchantBrandingClearSecondary => 'No secondary color';

  @override
  String get merchantBrandingPreview => 'Preview';

  @override
  String get merchantBrandingContrastGood =>
      'Text on this color is easy to read.';

  @override
  String get merchantBrandingContrastLow =>
      'Text on this color may be hard to read.';

  @override
  String get merchantBrandingNoRecord =>
      'This store has no branding yet. Fill in the fields and save.';

  @override
  String get merchantBrandingSave => 'Save';

  @override
  String get merchantBrandingSaving => 'Saving';

  @override
  String get merchantBrandingSaved => 'Branding saved.';

  @override
  String get merchantBrandingErrorValidation =>
      'The server rejected these values. Check them and try again.';

  @override
  String get merchantBrandingErrorNetwork =>
      'No connection. We could not confirm the save, so reload before trying again. Your input is kept.';

  @override
  String get merchantBrandingErrorRateLimited =>
      'Too many requests. Wait a moment and try again. Your input is kept.';

  @override
  String get merchantBrandingErrorUnauthorized =>
      'Your session could not be verified. Sign in again.';

  @override
  String get merchantBrandingErrorInvalid =>
      'The server sent a response we could not read. Reload to check what was saved.';

  @override
  String get merchantBrandingErrorUnexpected =>
      'Something went wrong. Try again. Your input is kept.';

  @override
  String get merchantBrandingReload => 'Reload';

  @override
  String get merchantContactTitle => 'Store contact';

  @override
  String get merchantContactLoading => 'Loading contact details';

  @override
  String get merchantContactPhoneLabel => 'Phone';

  @override
  String get merchantContactWhatsappLabel => 'WhatsApp';

  @override
  String get merchantContactEmailLabel => 'Email';

  @override
  String get merchantContactPhoneInvalid =>
      'Use 8 to 15 digits with an optional leading +, no spaces or dashes.';

  @override
  String get merchantContactEmailInvalid =>
      'Enter one email address, for example name@example.com.';

  @override
  String merchantContactEmailTooLong(int max) {
    return 'The email can have at most $max characters.';
  }

  @override
  String get merchantContactClearPhone => 'Remove phone';

  @override
  String get merchantContactClearWhatsapp => 'Remove WhatsApp';

  @override
  String get merchantContactClearEmail => 'Remove email';

  @override
  String get merchantContactNoRecord =>
      'This store has no contact details yet. Fill in any of the fields and save.';

  @override
  String get merchantContactSave => 'Save';

  @override
  String get merchantContactSaving => 'Saving';

  @override
  String get merchantContactSaved => 'Contact details saved.';

  @override
  String get merchantContactErrorValidation =>
      'The server rejected these values. Check them and try again.';

  @override
  String get merchantContactErrorNetwork =>
      'No connection. We could not confirm the save, so reload before trying again. Your input is kept.';

  @override
  String get merchantContactErrorRateLimited =>
      'Too many requests. Wait a moment and try again. Your input is kept.';

  @override
  String get merchantContactErrorUnauthorized =>
      'Your session could not be verified. Sign in again.';

  @override
  String get merchantContactErrorInvalid =>
      'The server sent a response we could not read. Reload to check what was saved.';

  @override
  String get merchantContactErrorUnexpected =>
      'Something went wrong. Try again. Your input is kept.';

  @override
  String get merchantContactReload => 'Reload';

  @override
  String get merchantMediaErrorBrandingRequired =>
      'Save your store branding first, then add a logo.';

  @override
  String get merchantLogoTitle => 'Store logo';

  @override
  String get merchantLogoNeedsBranding =>
      'Save your store branding below first, then you can add a logo.';

  @override
  String get merchantLogoEmpty => 'No logo yet.';

  @override
  String get merchantLogoPendingTitle => 'New logo (not uploaded yet)';

  @override
  String get merchantLogoPendingReplaceTitle =>
      'Replacement logo (not uploaded yet)';

  @override
  String get merchantLogoAdd => 'Add logo';

  @override
  String get merchantLogoReplace => 'Replace logo';

  @override
  String get merchantLogoUpload => 'Upload logo';

  @override
  String get merchantLogoUploading => 'Uploading logo...';

  @override
  String get merchantLogoRemoving => 'Removing logo...';

  @override
  String get merchantLogoRemove => 'Remove logo';

  @override
  String get merchantLogoRemoveConfirmTitle => 'Remove the logo?';

  @override
  String get merchantLogoRemoveConfirmMessage =>
      'The store will have no logo until you upload a new one.';

  @override
  String get merchantLogoUploaded => 'Logo uploaded.';

  @override
  String get merchantLogoRemoved => 'Logo removed.';

  @override
  String get merchantLogoImageLabel => 'Current store logo';

  @override
  String get adminLoginTitle => 'Super Admin sign in';

  @override
  String get adminLoginHint =>
      'Sign in with the account that operates this installation.';

  @override
  String get adminLoginNotAdmin => 'This account is not a Super Admin.';

  @override
  String get adminCancel => 'Cancel';

  @override
  String get adminAccessDeniedTitle => 'Access denied';

  @override
  String get adminAccessDeniedMessage =>
      'This account cannot open the administration area.';

  @override
  String get adminStepUpTitle => 'Confirm your password';

  @override
  String get adminStepUpHint =>
      'Changing a tenant or a membership needs your password again.';

  @override
  String get adminStepUpPassword => 'Password';

  @override
  String get adminStepUpPasswordRequired => 'Enter your password';

  @override
  String get adminStepUpSubmit => 'Confirm';

  @override
  String get adminErrorUnauthenticated => 'Your session ended. Sign in again.';

  @override
  String get adminErrorForbidden =>
      'This account is not allowed to perform admin operations.';

  @override
  String get adminErrorStepUp => 'Confirm your password and try again.';

  @override
  String get adminErrorNotFound => 'That record no longer exists.';

  @override
  String get adminErrorValidation => 'Check the values you entered.';

  @override
  String get adminErrorConflict => 'That record already exists.';

  @override
  String get adminErrorInvalidState =>
      'That record cannot change state right now.';

  @override
  String get adminErrorUnavailable =>
      'The admin database is not available right now.';

  @override
  String get adminErrorNetwork => 'No connection. Nothing was confirmed.';

  @override
  String get adminErrorRateLimited =>
      'Too many requests. Wait a moment and try again.';

  @override
  String get adminErrorInvalidData => 'The server answer was not understood.';

  @override
  String get adminErrorUnexpected => 'Something went wrong. Try again.';

  @override
  String get adminTenantsTitle => 'Tenants';

  @override
  String get adminTenantsEmpty => 'No tenants yet.';

  @override
  String get adminTenantActive => 'Active';

  @override
  String get adminTenantSuspended => 'Suspended';

  @override
  String get adminSuspend => 'Suspend';

  @override
  String get adminReactivate => 'Reactivate';

  @override
  String get adminCreateTenantTitle => 'New tenant';

  @override
  String get adminAuditTitle => 'Audit log';

  @override
  String get adminStatusTitle => 'System status';

  @override
  String get adminMembershipsTitle => 'Memberships';

  @override
  String get adminTenantStatusChanged => 'Tenant updated.';

  @override
  String get adminLoadMore => 'Load more';

  @override
  String get adminCreateTenantHint =>
      'The code is the public store code. It cannot be changed later.';

  @override
  String get adminCreateTenantCode => 'Store code';

  @override
  String get adminCreateTenantName => 'Store name';

  @override
  String get adminCreateTenantCodeRequired => 'Enter a store code';

  @override
  String get adminCreateTenantNameRequired => 'Enter a store name';

  @override
  String get adminCreateTenantDone => 'Tenant created.';

  @override
  String get adminStatusDatabase => 'Database';

  @override
  String get adminStatusCanary => 'Row-level security canary';

  @override
  String get adminStatusMail => 'Email sending';

  @override
  String get adminStatusUp => 'Up';

  @override
  String get adminStatusDown => 'Down';

  @override
  String get adminStatusCanaryOk => 'Passed';

  @override
  String get adminStatusCanaryFailed => 'Failed';

  @override
  String get adminStatusCanaryUnknown => 'Unknown';

  @override
  String get adminStatusMailOk => 'Working';

  @override
  String get adminStatusMailDegraded => 'Degraded';

  @override
  String get adminRefresh => 'Refresh';

  @override
  String get adminMembershipUserId => 'User id';

  @override
  String get adminMembershipUserIdRequired => 'Enter the user id';

  @override
  String get adminMembershipUserIdInvalid => 'A user id is a UUID';

  @override
  String get adminMembershipGrant => 'Grant Merchant access';

  @override
  String get adminMembershipRevoke => 'Revoke Merchant access';

  @override
  String get adminMembershipGranted => 'Membership granted.';

  @override
  String get adminMembershipRevoked => 'Membership revoked.';

  @override
  String get adminAuditOutcome => 'Outcome';

  @override
  String get adminAuditAll => 'All';

  @override
  String get adminAuditAllowed => 'Allowed';

  @override
  String get adminAuditRejected => 'Rejected';

  @override
  String get adminAuditFailed => 'Failed';

  @override
  String get adminAuditEmpty => 'No audit entries match.';

  @override
  String get adminAuditActor => 'Actor';

  @override
  String get adminOpenArea => 'Administration';

  @override
  String get profileTitle => 'Profile';

  @override
  String get profileLoading => 'Loading your profile...';

  @override
  String get profileRetry => 'Retry';

  @override
  String get profileEmailLabel => 'Email';

  @override
  String get profileNameLabel => 'Display name';

  @override
  String get profileSave => 'Save';

  @override
  String get profileClearName => 'Clear name';

  @override
  String get profileSaved => 'Saved.';

  @override
  String get profileLanguageLabel => 'App language';

  @override
  String get profileLanguageEnglish => 'English';

  @override
  String get profileLanguageArabic => 'Arabic';

  @override
  String get profileErrorAuth => 'Your session ended. Sign in again.';

  @override
  String get profileErrorValidation =>
      'Enter a name of 80 characters or fewer.';

  @override
  String get profileErrorNetwork =>
      'Could not reach the server. Check your connection and try again.';

  @override
  String get profileErrorRateLimited =>
      'Too many attempts. Wait a moment and try again.';

  @override
  String get profileErrorUnexpected => 'Something went wrong. Try again.';
}
