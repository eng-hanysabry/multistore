import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations;
import 'package:intl/intl.dart' as intl;

import 'app_localizations_ar.dart';
import 'app_localizations_en.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'generated/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegates.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        ...GlobalMaterialLocalizations.delegates,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('ar'),
    Locale('en'),
  ];

  /// Application title
  ///
  /// In en, this message translates to:
  /// **'MultiStore'**
  String get appTitle;

  /// No description provided for @foundationReady.
  ///
  /// In en, this message translates to:
  /// **'Foundation ready'**
  String get foundationReady;

  /// No description provided for @storeEntryTitle.
  ///
  /// In en, this message translates to:
  /// **'Enter a store'**
  String get storeEntryTitle;

  /// No description provided for @storeEntryHint.
  ///
  /// In en, this message translates to:
  /// **'Store code'**
  String get storeEntryHint;

  /// No description provided for @storeEntryButton.
  ///
  /// In en, this message translates to:
  /// **'Open store'**
  String get storeEntryButton;

  /// No description provided for @storeEntryInvalid.
  ///
  /// In en, this message translates to:
  /// **'Enter a store code'**
  String get storeEntryInvalid;

  /// No description provided for @storeHomeTitle.
  ///
  /// In en, this message translates to:
  /// **'Store {tenantCode}'**
  String storeHomeTitle(String tenantCode);

  /// No description provided for @categoriesTitle.
  ///
  /// In en, this message translates to:
  /// **'Categories'**
  String get categoriesTitle;

  /// No description provided for @categoriesEmpty.
  ///
  /// In en, this message translates to:
  /// **'No categories yet'**
  String get categoriesEmpty;

  /// No description provided for @productsTitle.
  ///
  /// In en, this message translates to:
  /// **'Products'**
  String get productsTitle;

  /// No description provided for @productsEmpty.
  ///
  /// In en, this message translates to:
  /// **'No products yet'**
  String get productsEmpty;

  /// No description provided for @searchTitle.
  ///
  /// In en, this message translates to:
  /// **'Search'**
  String get searchTitle;

  /// No description provided for @searchHint.
  ///
  /// In en, this message translates to:
  /// **'Search products'**
  String get searchHint;

  /// No description provided for @searchIdle.
  ///
  /// In en, this message translates to:
  /// **'Type to search this store'**
  String get searchIdle;

  /// No description provided for @searchEmpty.
  ///
  /// In en, this message translates to:
  /// **'No matching products'**
  String get searchEmpty;

  /// No description provided for @storeNotFoundTitle.
  ///
  /// In en, this message translates to:
  /// **'Store not found'**
  String get storeNotFoundTitle;

  /// No description provided for @storeNotFoundMessage.
  ///
  /// In en, this message translates to:
  /// **'Check the store code and try again.'**
  String get storeNotFoundMessage;

  /// No description provided for @productNotFoundTitle.
  ///
  /// In en, this message translates to:
  /// **'Product not available'**
  String get productNotFoundTitle;

  /// No description provided for @routeNotFoundTitle.
  ///
  /// In en, this message translates to:
  /// **'Page not found'**
  String get routeNotFoundTitle;

  /// No description provided for @errorGeneric.
  ///
  /// In en, this message translates to:
  /// **'Something went wrong'**
  String get errorGeneric;

  /// No description provided for @errorConnection.
  ///
  /// In en, this message translates to:
  /// **'No connection. Check your network and try again.'**
  String get errorConnection;

  /// No description provided for @errorTimeout.
  ///
  /// In en, this message translates to:
  /// **'The request timed out. Try again.'**
  String get errorTimeout;

  /// No description provided for @rateLimitedTitle.
  ///
  /// In en, this message translates to:
  /// **'Too many requests'**
  String get rateLimitedTitle;

  /// No description provided for @rateLimitedWait.
  ///
  /// In en, this message translates to:
  /// **'You can retry in {seconds} s'**
  String rateLimitedWait(int seconds);

  /// No description provided for @retry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get retry;

  /// No description provided for @back.
  ///
  /// In en, this message translates to:
  /// **'Back'**
  String get back;

  /// No description provided for @imageUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Image unavailable'**
  String get imageUnavailable;

  /// No description provided for @priceUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Price unavailable'**
  String get priceUnavailable;

  /// No description provided for @authSignIn.
  ///
  /// In en, this message translates to:
  /// **'Sign in'**
  String get authSignIn;

  /// No description provided for @authSignOut.
  ///
  /// In en, this message translates to:
  /// **'Sign out'**
  String get authSignOut;

  /// No description provided for @authRegisterTitle.
  ///
  /// In en, this message translates to:
  /// **'Create account'**
  String get authRegisterTitle;

  /// No description provided for @authEmailHint.
  ///
  /// In en, this message translates to:
  /// **'Email'**
  String get authEmailHint;

  /// No description provided for @authPasswordHint.
  ///
  /// In en, this message translates to:
  /// **'Password'**
  String get authPasswordHint;

  /// No description provided for @authNewPasswordHint.
  ///
  /// In en, this message translates to:
  /// **'New password'**
  String get authNewPasswordHint;

  /// No description provided for @authEmailInvalid.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid email address'**
  String get authEmailInvalid;

  /// No description provided for @authPasswordTooShort.
  ///
  /// In en, this message translates to:
  /// **'Password must be at least 8 characters'**
  String get authPasswordTooShort;

  /// No description provided for @authCodeHint.
  ///
  /// In en, this message translates to:
  /// **'6-digit code'**
  String get authCodeHint;

  /// No description provided for @authCodeInvalid.
  ///
  /// In en, this message translates to:
  /// **'Enter the 6-digit code from the email'**
  String get authCodeInvalid;

  /// No description provided for @authRegisterButton.
  ///
  /// In en, this message translates to:
  /// **'Create account'**
  String get authRegisterButton;

  /// No description provided for @authRegisterSuccess.
  ///
  /// In en, this message translates to:
  /// **'If this address can be registered, a verification code is on its way.'**
  String get authRegisterSuccess;

  /// No description provided for @authVerifyTitle.
  ///
  /// In en, this message translates to:
  /// **'Verify your email'**
  String get authVerifyTitle;

  /// No description provided for @authVerifyMessage.
  ///
  /// In en, this message translates to:
  /// **'Enter the 6-digit code we sent to {email}.'**
  String authVerifyMessage(String email);

  /// No description provided for @authVerifyButton.
  ///
  /// In en, this message translates to:
  /// **'Verify'**
  String get authVerifyButton;

  /// No description provided for @authVerifySuccess.
  ///
  /// In en, this message translates to:
  /// **'Email verified. Welcome!'**
  String get authVerifySuccess;

  /// No description provided for @authResendButton.
  ///
  /// In en, this message translates to:
  /// **'Resend code'**
  String get authResendButton;

  /// No description provided for @authResendCooldown.
  ///
  /// In en, this message translates to:
  /// **'You can resend in {seconds} s'**
  String authResendCooldown(int seconds);

  /// No description provided for @authLoginTitle.
  ///
  /// In en, this message translates to:
  /// **'Sign in'**
  String get authLoginTitle;

  /// No description provided for @authLoginButton.
  ///
  /// In en, this message translates to:
  /// **'Sign in'**
  String get authLoginButton;

  /// No description provided for @authInvalidCredentials.
  ///
  /// In en, this message translates to:
  /// **'Invalid email or password.'**
  String get authInvalidCredentials;

  /// No description provided for @authEmailNotVerified.
  ///
  /// In en, this message translates to:
  /// **'Verify your email before signing in.'**
  String get authEmailNotVerified;

  /// No description provided for @authCodeInvalidError.
  ///
  /// In en, this message translates to:
  /// **'The code is invalid.'**
  String get authCodeInvalidError;

  /// No description provided for @authCodeExpired.
  ///
  /// In en, this message translates to:
  /// **'The code has expired.'**
  String get authCodeExpired;

  /// No description provided for @authCodeTooManyAttempts.
  ///
  /// In en, this message translates to:
  /// **'Too many attempts. Request a new code.'**
  String get authCodeTooManyAttempts;

  /// No description provided for @authDailyCodeCap.
  ///
  /// In en, this message translates to:
  /// **'Too many codes requested today.'**
  String get authDailyCodeCap;

  /// No description provided for @authSessionPersistError.
  ///
  /// In en, this message translates to:
  /// **'We could not keep you signed in on this device. You can sign in manually.'**
  String get authSessionPersistError;

  /// No description provided for @authResetRequestTitle.
  ///
  /// In en, this message translates to:
  /// **'Reset password'**
  String get authResetRequestTitle;

  /// No description provided for @authResetRequestButton.
  ///
  /// In en, this message translates to:
  /// **'Send reset code'**
  String get authResetRequestButton;

  /// No description provided for @authResetRequestSuccess.
  ///
  /// In en, this message translates to:
  /// **'If this address is registered, a reset code is on its way.'**
  String get authResetRequestSuccess;

  /// No description provided for @authResetConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Choose a new password'**
  String get authResetConfirmTitle;

  /// No description provided for @authResetConfirmButton.
  ///
  /// In en, this message translates to:
  /// **'Reset password'**
  String get authResetConfirmButton;

  /// No description provided for @authResetConfirmSuccess.
  ///
  /// In en, this message translates to:
  /// **'Password updated. You can sign in now.'**
  String get authResetConfirmSuccess;

  /// No description provided for @authForgotPassword.
  ///
  /// In en, this message translates to:
  /// **'Forgot password?'**
  String get authForgotPassword;

  /// No description provided for @authNoAccount.
  ///
  /// In en, this message translates to:
  /// **'No account yet? Create one'**
  String get authNoAccount;

  /// No description provided for @authHaveAccount.
  ///
  /// In en, this message translates to:
  /// **'Already have an account? Sign in'**
  String get authHaveAccount;

  /// No description provided for @authGoToVerify.
  ///
  /// In en, this message translates to:
  /// **'Verify email'**
  String get authGoToVerify;

  /// No description provided for @authSignedInAs.
  ///
  /// In en, this message translates to:
  /// **'Signed in'**
  String get authSignedInAs;

  /// No description provided for @favoritesTitle.
  ///
  /// In en, this message translates to:
  /// **'Favorites'**
  String get favoritesTitle;

  /// No description provided for @favoritesEmpty.
  ///
  /// In en, this message translates to:
  /// **'No favorites yet'**
  String get favoritesEmpty;

  /// No description provided for @favoritesLoginPrompt.
  ///
  /// In en, this message translates to:
  /// **'Sign in to use favorites'**
  String get favoritesLoginPrompt;

  /// No description provided for @favoriteAdd.
  ///
  /// In en, this message translates to:
  /// **'Add to favorites'**
  String get favoriteAdd;

  /// No description provided for @favoriteRemove.
  ///
  /// In en, this message translates to:
  /// **'Remove from favorites'**
  String get favoriteRemove;

  /// No description provided for @contactStoreTitle.
  ///
  /// In en, this message translates to:
  /// **'Contact Store'**
  String get contactStoreTitle;

  /// No description provided for @contactStoreEmpty.
  ///
  /// In en, this message translates to:
  /// **'No contact channels published yet'**
  String get contactStoreEmpty;

  /// No description provided for @contactPhone.
  ///
  /// In en, this message translates to:
  /// **'Phone'**
  String get contactPhone;

  /// No description provided for @contactWhatsapp.
  ///
  /// In en, this message translates to:
  /// **'WhatsApp'**
  String get contactWhatsapp;

  /// No description provided for @contactEmail.
  ///
  /// In en, this message translates to:
  /// **'Email'**
  String get contactEmail;

  /// No description provided for @contactOpenUnsupported.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t open this contact channel on your device'**
  String get contactOpenUnsupported;

  /// No description provided for @merchantLoginTitle.
  ///
  /// In en, this message translates to:
  /// **'Merchant sign in'**
  String get merchantLoginTitle;

  /// No description provided for @merchantLoginHint.
  ///
  /// In en, this message translates to:
  /// **'Sign in with your merchant account to manage your stores.'**
  String get merchantLoginHint;

  /// No description provided for @merchantStoresTitle.
  ///
  /// In en, this message translates to:
  /// **'Your stores'**
  String get merchantStoresTitle;

  /// No description provided for @merchantStoresHint.
  ///
  /// In en, this message translates to:
  /// **'Choose a store to manage.'**
  String get merchantStoresHint;

  /// No description provided for @merchantStoreCode.
  ///
  /// In en, this message translates to:
  /// **'Store code: {tenantCode}'**
  String merchantStoreCode(String tenantCode);

  /// No description provided for @merchantStoresEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'No stores available'**
  String get merchantStoresEmptyTitle;

  /// No description provided for @merchantStoresEmptyMessage.
  ///
  /// In en, this message translates to:
  /// **'This account has no active store access.'**
  String get merchantStoresEmptyMessage;

  /// No description provided for @merchantAccessDeniedTitle.
  ///
  /// In en, this message translates to:
  /// **'Access denied'**
  String get merchantAccessDeniedTitle;

  /// No description provided for @merchantAccessDeniedMessage.
  ///
  /// In en, this message translates to:
  /// **'This area is only available to merchant accounts.'**
  String get merchantAccessDeniedMessage;

  /// No description provided for @merchantAccessDeniedBack.
  ///
  /// In en, this message translates to:
  /// **'Go back'**
  String get merchantAccessDeniedBack;

  /// No description provided for @merchantAccessRevokedMessage.
  ///
  /// In en, this message translates to:
  /// **'You no longer have access to that store.'**
  String get merchantAccessRevokedMessage;

  /// No description provided for @merchantStoreNotFoundTitle.
  ///
  /// In en, this message translates to:
  /// **'Store not available'**
  String get merchantStoreNotFoundTitle;

  /// No description provided for @merchantStoreNotFoundMessage.
  ///
  /// In en, this message translates to:
  /// **'This store is not available for your account.'**
  String get merchantStoreNotFoundMessage;

  /// No description provided for @merchantBackToStores.
  ///
  /// In en, this message translates to:
  /// **'Back to stores'**
  String get merchantBackToStores;

  /// No description provided for @merchantSessionExpired.
  ///
  /// In en, this message translates to:
  /// **'Your session has expired. Sign in again.'**
  String get merchantSessionExpired;

  /// No description provided for @merchantLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading your stores'**
  String get merchantLoading;

  /// No description provided for @merchantErrorNetwork.
  ///
  /// In en, this message translates to:
  /// **'No connection. Check your network and try again.'**
  String get merchantErrorNetwork;

  /// No description provided for @merchantErrorAuth.
  ///
  /// In en, this message translates to:
  /// **'We could not verify your merchant access.'**
  String get merchantErrorAuth;

  /// No description provided for @merchantErrorInvalid.
  ///
  /// In en, this message translates to:
  /// **'The server sent a response we could not read.'**
  String get merchantErrorInvalid;

  /// No description provided for @merchantErrorUnexpected.
  ///
  /// In en, this message translates to:
  /// **'Something went wrong. Try again.'**
  String get merchantErrorUnexpected;

  /// No description provided for @merchantLogout.
  ///
  /// In en, this message translates to:
  /// **'Sign out'**
  String get merchantLogout;

  /// No description provided for @merchantLogoutConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Sign out?'**
  String get merchantLogoutConfirmTitle;

  /// No description provided for @merchantLogoutConfirmMessage.
  ///
  /// In en, this message translates to:
  /// **'You will need to sign in again to manage your stores.'**
  String get merchantLogoutConfirmMessage;

  /// No description provided for @merchantLogoutCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get merchantLogoutCancel;

  /// No description provided for @merchantSwitchStore.
  ///
  /// In en, this message translates to:
  /// **'Switch store'**
  String get merchantSwitchStore;

  /// No description provided for @merchantDashboardGreeting.
  ///
  /// In en, this message translates to:
  /// **'Welcome, {storeName}'**
  String merchantDashboardGreeting(String storeName);

  /// No description provided for @merchantNavTitle.
  ///
  /// In en, this message translates to:
  /// **'Store tools'**
  String get merchantNavTitle;

  /// No description provided for @merchantTileCategories.
  ///
  /// In en, this message translates to:
  /// **'Categories'**
  String get merchantTileCategories;

  /// No description provided for @merchantTileProducts.
  ///
  /// In en, this message translates to:
  /// **'Products'**
  String get merchantTileProducts;

  /// No description provided for @merchantTileMedia.
  ///
  /// In en, this message translates to:
  /// **'Product media'**
  String get merchantTileMedia;

  /// No description provided for @merchantTileBranding.
  ///
  /// In en, this message translates to:
  /// **'Branding'**
  String get merchantTileBranding;

  /// No description provided for @merchantTileContact.
  ///
  /// In en, this message translates to:
  /// **'Contact'**
  String get merchantTileContact;

  /// No description provided for @merchantTileLogo.
  ///
  /// In en, this message translates to:
  /// **'Store logo'**
  String get merchantTileLogo;

  /// No description provided for @merchantFeatureSoon.
  ///
  /// In en, this message translates to:
  /// **'Coming soon'**
  String get merchantFeatureSoon;

  /// No description provided for @merchantCategoriesTitle.
  ///
  /// In en, this message translates to:
  /// **'Categories'**
  String get merchantCategoriesTitle;

  /// No description provided for @merchantCategoriesLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading categories'**
  String get merchantCategoriesLoading;

  /// No description provided for @merchantCategoriesEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'No categories yet'**
  String get merchantCategoriesEmptyTitle;

  /// No description provided for @merchantCategoriesEmptyMessage.
  ///
  /// In en, this message translates to:
  /// **'Create your first category to organize your products.'**
  String get merchantCategoriesEmptyMessage;

  /// No description provided for @merchantCategoriesPublishedSection.
  ///
  /// In en, this message translates to:
  /// **'Published'**
  String get merchantCategoriesPublishedSection;

  /// No description provided for @merchantCategoriesDraftsSection.
  ///
  /// In en, this message translates to:
  /// **'Drafts'**
  String get merchantCategoriesDraftsSection;

  /// No description provided for @merchantCategoryStatusPublished.
  ///
  /// In en, this message translates to:
  /// **'Published'**
  String get merchantCategoryStatusPublished;

  /// No description provided for @merchantCategoryStatusDraft.
  ///
  /// In en, this message translates to:
  /// **'Draft'**
  String get merchantCategoryStatusDraft;

  /// No description provided for @merchantCategoryCreate.
  ///
  /// In en, this message translates to:
  /// **'New category'**
  String get merchantCategoryCreate;

  /// No description provided for @merchantCategoryCreateTitle.
  ///
  /// In en, this message translates to:
  /// **'New category'**
  String get merchantCategoryCreateTitle;

  /// No description provided for @merchantCategoryCreateSubmit.
  ///
  /// In en, this message translates to:
  /// **'Create'**
  String get merchantCategoryCreateSubmit;

  /// No description provided for @merchantCategoryRenameTitle.
  ///
  /// In en, this message translates to:
  /// **'Rename category'**
  String get merchantCategoryRenameTitle;

  /// No description provided for @merchantCategoryRename.
  ///
  /// In en, this message translates to:
  /// **'Rename'**
  String get merchantCategoryRename;

  /// No description provided for @merchantCategoryRenameSubmit.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get merchantCategoryRenameSubmit;

  /// No description provided for @merchantCategoryNameLabel.
  ///
  /// In en, this message translates to:
  /// **'Category name'**
  String get merchantCategoryNameLabel;

  /// No description provided for @merchantCategoryNameEmpty.
  ///
  /// In en, this message translates to:
  /// **'Enter a category name.'**
  String get merchantCategoryNameEmpty;

  /// No description provided for @merchantCategoryNameTooLong.
  ///
  /// In en, this message translates to:
  /// **'The name can be at most {max} characters.'**
  String merchantCategoryNameTooLong(int max);

  /// No description provided for @merchantCategoryCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get merchantCategoryCancel;

  /// No description provided for @merchantCategoryPublish.
  ///
  /// In en, this message translates to:
  /// **'Publish'**
  String get merchantCategoryPublish;

  /// No description provided for @merchantCategoryUnpublish.
  ///
  /// In en, this message translates to:
  /// **'Unpublish'**
  String get merchantCategoryUnpublish;

  /// No description provided for @merchantCategoryDelete.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get merchantCategoryDelete;

  /// No description provided for @merchantCategoryActions.
  ///
  /// In en, this message translates to:
  /// **'Category actions'**
  String get merchantCategoryActions;

  /// No description provided for @merchantCategoryUnpublishConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Unpublish category?'**
  String get merchantCategoryUnpublishConfirmTitle;

  /// No description provided for @merchantCategoryUnpublishConfirmMessage.
  ///
  /// In en, this message translates to:
  /// **'\"{name}\" will no longer be visible to customers.'**
  String merchantCategoryUnpublishConfirmMessage(String name);

  /// No description provided for @merchantCategoryDeleteConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete category?'**
  String get merchantCategoryDeleteConfirmTitle;

  /// No description provided for @merchantCategoryDeleteConfirmMessage.
  ///
  /// In en, this message translates to:
  /// **'\"{name}\" will be deleted permanently. This cannot be undone.'**
  String merchantCategoryDeleteConfirmMessage(String name);

  /// No description provided for @merchantCategoryCreated.
  ///
  /// In en, this message translates to:
  /// **'Category created as a draft.'**
  String get merchantCategoryCreated;

  /// No description provided for @merchantCategoryRenamed.
  ///
  /// In en, this message translates to:
  /// **'Category renamed.'**
  String get merchantCategoryRenamed;

  /// No description provided for @merchantCategoryPublished.
  ///
  /// In en, this message translates to:
  /// **'Category published.'**
  String get merchantCategoryPublished;

  /// No description provided for @merchantCategoryUnpublished.
  ///
  /// In en, this message translates to:
  /// **'Category unpublished.'**
  String get merchantCategoryUnpublished;

  /// No description provided for @merchantCategoryDeleted.
  ///
  /// In en, this message translates to:
  /// **'Category deleted.'**
  String get merchantCategoryDeleted;

  /// No description provided for @merchantCategoriesStale.
  ///
  /// In en, this message translates to:
  /// **'Your last change was saved, but the list could not be refreshed. It may be out of date.'**
  String get merchantCategoriesStale;

  /// No description provided for @merchantCategoriesRefresh.
  ///
  /// In en, this message translates to:
  /// **'Refresh'**
  String get merchantCategoriesRefresh;

  /// No description provided for @merchantCategoryErrorValidation.
  ///
  /// In en, this message translates to:
  /// **'The category name was rejected. Check it and try again.'**
  String get merchantCategoryErrorValidation;

  /// No description provided for @merchantCategoryErrorInvalidState.
  ///
  /// In en, this message translates to:
  /// **'This category is not in a state that allows that action. The list was refreshed.'**
  String get merchantCategoryErrorInvalidState;

  /// No description provided for @merchantCategoryErrorInUse.
  ///
  /// In en, this message translates to:
  /// **'This category still has products. Remove them from it before deleting.'**
  String get merchantCategoryErrorInUse;

  /// No description provided for @merchantCategoryErrorHasPublishedProducts.
  ///
  /// In en, this message translates to:
  /// **'This category has published products. Unpublish those products first.'**
  String get merchantCategoryErrorHasPublishedProducts;

  /// No description provided for @merchantCategoryErrorNotFound.
  ///
  /// In en, this message translates to:
  /// **'This category no longer exists. The list was refreshed.'**
  String get merchantCategoryErrorNotFound;

  /// No description provided for @merchantCategoryErrorIdempotencyConflict.
  ///
  /// In en, this message translates to:
  /// **'That request conflicts with an earlier one. Try again.'**
  String get merchantCategoryErrorIdempotencyConflict;

  /// No description provided for @merchantCategoryErrorNetwork.
  ///
  /// In en, this message translates to:
  /// **'No connection. We could not confirm the change, so check the list before trying again.'**
  String get merchantCategoryErrorNetwork;

  /// No description provided for @merchantCategoryErrorRateLimited.
  ///
  /// In en, this message translates to:
  /// **'Too many requests. Wait a moment and try again.'**
  String get merchantCategoryErrorRateLimited;

  /// No description provided for @merchantCategoryErrorUnauthorized.
  ///
  /// In en, this message translates to:
  /// **'Your session could not be verified. Sign in again.'**
  String get merchantCategoryErrorUnauthorized;

  /// No description provided for @merchantCategoryErrorInvalid.
  ///
  /// In en, this message translates to:
  /// **'The server sent a response we could not read. Refresh the list before trying again.'**
  String get merchantCategoryErrorInvalid;

  /// No description provided for @merchantCategoryErrorUnexpected.
  ///
  /// In en, this message translates to:
  /// **'Something went wrong. Try again.'**
  String get merchantCategoryErrorUnexpected;

  /// No description provided for @merchantProductsTitle.
  ///
  /// In en, this message translates to:
  /// **'Products'**
  String get merchantProductsTitle;

  /// No description provided for @merchantProductsLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading products'**
  String get merchantProductsLoading;

  /// No description provided for @merchantProductsEmptyTitle.
  ///
  /// In en, this message translates to:
  /// **'No products yet'**
  String get merchantProductsEmptyTitle;

  /// No description provided for @merchantProductsEmptyMessage.
  ///
  /// In en, this message translates to:
  /// **'Create your first product. It starts as a draft.'**
  String get merchantProductsEmptyMessage;

  /// No description provided for @merchantProductsNoMatches.
  ///
  /// In en, this message translates to:
  /// **'No products match your search or filter.'**
  String get merchantProductsNoMatches;

  /// No description provided for @merchantProductsSearchHint.
  ///
  /// In en, this message translates to:
  /// **'Search products'**
  String get merchantProductsSearchHint;

  /// No description provided for @merchantProductsFilterAll.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get merchantProductsFilterAll;

  /// No description provided for @merchantProductsFilterDraft.
  ///
  /// In en, this message translates to:
  /// **'Drafts'**
  String get merchantProductsFilterDraft;

  /// No description provided for @merchantProductsFilterPublished.
  ///
  /// In en, this message translates to:
  /// **'Published'**
  String get merchantProductsFilterPublished;

  /// No description provided for @merchantProductStatusDraft.
  ///
  /// In en, this message translates to:
  /// **'Draft'**
  String get merchantProductStatusDraft;

  /// No description provided for @merchantProductStatusPublished.
  ///
  /// In en, this message translates to:
  /// **'Published'**
  String get merchantProductStatusPublished;

  /// No description provided for @merchantProductCreate.
  ///
  /// In en, this message translates to:
  /// **'New product'**
  String get merchantProductCreate;

  /// No description provided for @merchantProductCreateTitle.
  ///
  /// In en, this message translates to:
  /// **'New product'**
  String get merchantProductCreateTitle;

  /// No description provided for @merchantProductEditTitle.
  ///
  /// In en, this message translates to:
  /// **'Edit product'**
  String get merchantProductEditTitle;

  /// No description provided for @merchantProductDetailsTitle.
  ///
  /// In en, this message translates to:
  /// **'Product'**
  String get merchantProductDetailsTitle;

  /// No description provided for @merchantProductDetailsLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading product'**
  String get merchantProductDetailsLoading;

  /// No description provided for @merchantProductCreateSubmit.
  ///
  /// In en, this message translates to:
  /// **'Create'**
  String get merchantProductCreateSubmit;

  /// No description provided for @merchantProductSaveSubmit.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get merchantProductSaveSubmit;

  /// No description provided for @merchantProductEdit.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get merchantProductEdit;

  /// No description provided for @merchantProductDelete.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get merchantProductDelete;

  /// No description provided for @merchantProductPublish.
  ///
  /// In en, this message translates to:
  /// **'Publish'**
  String get merchantProductPublish;

  /// No description provided for @merchantProductUnpublish.
  ///
  /// In en, this message translates to:
  /// **'Unpublish'**
  String get merchantProductUnpublish;

  /// No description provided for @merchantProductCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get merchantProductCancel;

  /// No description provided for @merchantProductNameLabel.
  ///
  /// In en, this message translates to:
  /// **'Product name'**
  String get merchantProductNameLabel;

  /// No description provided for @merchantProductDescriptionLabel.
  ///
  /// In en, this message translates to:
  /// **'Description (optional)'**
  String get merchantProductDescriptionLabel;

  /// No description provided for @merchantProductCategoryLabel.
  ///
  /// In en, this message translates to:
  /// **'Category (optional)'**
  String get merchantProductCategoryLabel;

  /// No description provided for @merchantProductCategoryNone.
  ///
  /// In en, this message translates to:
  /// **'No category'**
  String get merchantProductCategoryNone;

  /// No description provided for @merchantProductCategoryDraftOption.
  ///
  /// In en, this message translates to:
  /// **'{name} (draft)'**
  String merchantProductCategoryDraftOption(String name);

  /// No description provided for @merchantProductCategoriesUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Categories could not be loaded. The current category stays as it is.'**
  String get merchantProductCategoriesUnavailable;

  /// No description provided for @merchantProductPriceLabel.
  ///
  /// In en, this message translates to:
  /// **'Price (optional)'**
  String get merchantProductPriceLabel;

  /// No description provided for @merchantProductCurrencyLabel.
  ///
  /// In en, this message translates to:
  /// **'Currency (3 letters)'**
  String get merchantProductCurrencyLabel;

  /// No description provided for @merchantProductNameEmpty.
  ///
  /// In en, this message translates to:
  /// **'Enter a product name.'**
  String get merchantProductNameEmpty;

  /// No description provided for @merchantProductNameTooLong.
  ///
  /// In en, this message translates to:
  /// **'The name can be at most {max} characters.'**
  String merchantProductNameTooLong(int max);

  /// No description provided for @merchantProductDescriptionTooLong.
  ///
  /// In en, this message translates to:
  /// **'The description can be at most {max} characters.'**
  String merchantProductDescriptionTooLong(int max);

  /// No description provided for @merchantProductCategoryInvalid.
  ///
  /// In en, this message translates to:
  /// **'Choose a category from the list.'**
  String get merchantProductCategoryInvalid;

  /// No description provided for @merchantProductPriceInvalid.
  ///
  /// In en, this message translates to:
  /// **'Enter the price as a number, for example 10 or 10.50.'**
  String get merchantProductPriceInvalid;

  /// No description provided for @merchantProductPriceNegative.
  ///
  /// In en, this message translates to:
  /// **'The price cannot be negative.'**
  String get merchantProductPriceNegative;

  /// No description provided for @merchantProductPriceTooManyDecimals.
  ///
  /// In en, this message translates to:
  /// **'The price can have at most 3 decimal places.'**
  String get merchantProductPriceTooManyDecimals;

  /// No description provided for @merchantProductPriceTooLarge.
  ///
  /// In en, this message translates to:
  /// **'The price is too large.'**
  String get merchantProductPriceTooLarge;

  /// No description provided for @merchantProductPriceNeedsCurrency.
  ///
  /// In en, this message translates to:
  /// **'Enter a currency for this price.'**
  String get merchantProductPriceNeedsCurrency;

  /// No description provided for @merchantProductCurrencyNeedsPrice.
  ///
  /// In en, this message translates to:
  /// **'Enter a price for this currency, or clear the currency.'**
  String get merchantProductCurrencyNeedsPrice;

  /// No description provided for @merchantProductCurrencyInvalid.
  ///
  /// In en, this message translates to:
  /// **'Use exactly 3 letters, for example EGP. The code is checked for its shape only, not against the ISO 4217 list.'**
  String get merchantProductCurrencyInvalid;

  /// No description provided for @merchantProductCannotClear.
  ///
  /// In en, this message translates to:
  /// **'Clearing this field is not available yet. Enter a new value or keep the current one.'**
  String get merchantProductCannotClear;

  /// No description provided for @merchantProductNoChanges.
  ///
  /// In en, this message translates to:
  /// **'Nothing was changed.'**
  String get merchantProductNoChanges;

  /// No description provided for @merchantProductDetailsDescription.
  ///
  /// In en, this message translates to:
  /// **'Description'**
  String get merchantProductDetailsDescription;

  /// No description provided for @merchantProductDetailsCategory.
  ///
  /// In en, this message translates to:
  /// **'Category'**
  String get merchantProductDetailsCategory;

  /// No description provided for @merchantProductDetailsPrice.
  ///
  /// In en, this message translates to:
  /// **'Price'**
  String get merchantProductDetailsPrice;

  /// No description provided for @merchantProductDetailsStatus.
  ///
  /// In en, this message translates to:
  /// **'Status'**
  String get merchantProductDetailsStatus;

  /// No description provided for @merchantProductDetailsCreated.
  ///
  /// In en, this message translates to:
  /// **'Created'**
  String get merchantProductDetailsCreated;

  /// No description provided for @merchantProductDetailsUpdated.
  ///
  /// In en, this message translates to:
  /// **'Last updated'**
  String get merchantProductDetailsUpdated;

  /// No description provided for @merchantProductDetailsPublished.
  ///
  /// In en, this message translates to:
  /// **'Published on'**
  String get merchantProductDetailsPublished;

  /// No description provided for @merchantProductNoDescription.
  ///
  /// In en, this message translates to:
  /// **'No description'**
  String get merchantProductNoDescription;

  /// No description provided for @merchantProductNoPrice.
  ///
  /// In en, this message translates to:
  /// **'No price'**
  String get merchantProductNoPrice;

  /// No description provided for @merchantProductNoCategory.
  ///
  /// In en, this message translates to:
  /// **'No category'**
  String get merchantProductNoCategory;

  /// No description provided for @merchantProductCategoryUnknown.
  ///
  /// In en, this message translates to:
  /// **'Category (name unavailable)'**
  String get merchantProductCategoryUnknown;

  /// No description provided for @merchantProductPriceValue.
  ///
  /// In en, this message translates to:
  /// **'{amount} {currency}'**
  String merchantProductPriceValue(String amount, String currency);

  /// No description provided for @merchantProductDeleteConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete product?'**
  String get merchantProductDeleteConfirmTitle;

  /// No description provided for @merchantProductDeleteConfirmMessage.
  ///
  /// In en, this message translates to:
  /// **'\"{name}\" will be deleted permanently. This cannot be undone.'**
  String merchantProductDeleteConfirmMessage(String name);

  /// No description provided for @merchantProductUnpublishConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Unpublish product?'**
  String get merchantProductUnpublishConfirmTitle;

  /// No description provided for @merchantProductUnpublishConfirmMessage.
  ///
  /// In en, this message translates to:
  /// **'\"{name}\" will no longer be visible to customers.'**
  String merchantProductUnpublishConfirmMessage(String name);

  /// No description provided for @merchantProductCreated.
  ///
  /// In en, this message translates to:
  /// **'Product created as a draft.'**
  String get merchantProductCreated;

  /// No description provided for @merchantProductUpdated.
  ///
  /// In en, this message translates to:
  /// **'Product updated.'**
  String get merchantProductUpdated;

  /// No description provided for @merchantProductDeleted.
  ///
  /// In en, this message translates to:
  /// **'Product deleted.'**
  String get merchantProductDeleted;

  /// No description provided for @merchantProductPublished.
  ///
  /// In en, this message translates to:
  /// **'Product published.'**
  String get merchantProductPublished;

  /// No description provided for @merchantProductUnpublished.
  ///
  /// In en, this message translates to:
  /// **'Product unpublished.'**
  String get merchantProductUnpublished;

  /// No description provided for @merchantProductErrorValidation.
  ///
  /// In en, this message translates to:
  /// **'The server rejected the product details. Check them and try again.'**
  String get merchantProductErrorValidation;

  /// No description provided for @merchantProductErrorInvalidState.
  ///
  /// In en, this message translates to:
  /// **'This product is not in a state that allows that action. It was refreshed.'**
  String get merchantProductErrorInvalidState;

  /// No description provided for @merchantProductErrorNotFound.
  ///
  /// In en, this message translates to:
  /// **'This product or the chosen category no longer exists.'**
  String get merchantProductErrorNotFound;

  /// No description provided for @merchantProductErrorCategoryNotPublished.
  ///
  /// In en, this message translates to:
  /// **'The product\'s category is not published. Publish the category first, then publish the product.'**
  String get merchantProductErrorCategoryNotPublished;

  /// No description provided for @merchantProductErrorImageRequired.
  ///
  /// In en, this message translates to:
  /// **'Add at least one active image to this product before publishing.'**
  String get merchantProductErrorImageRequired;

  /// No description provided for @merchantProductErrorHasMedia.
  ///
  /// In en, this message translates to:
  /// **'This product has media and cannot be deleted.'**
  String get merchantProductErrorHasMedia;

  /// No description provided for @merchantProductErrorIdempotencyConflict.
  ///
  /// In en, this message translates to:
  /// **'That request conflicts with an earlier one. Try again.'**
  String get merchantProductErrorIdempotencyConflict;

  /// No description provided for @merchantProductErrorNetwork.
  ///
  /// In en, this message translates to:
  /// **'No connection. We could not confirm the change, so check the product before trying again.'**
  String get merchantProductErrorNetwork;

  /// No description provided for @merchantProductErrorRateLimited.
  ///
  /// In en, this message translates to:
  /// **'Too many requests. Wait a moment and try again.'**
  String get merchantProductErrorRateLimited;

  /// No description provided for @merchantProductErrorUnauthorized.
  ///
  /// In en, this message translates to:
  /// **'Your session could not be verified. Sign in again.'**
  String get merchantProductErrorUnauthorized;

  /// No description provided for @merchantProductErrorInvalid.
  ///
  /// In en, this message translates to:
  /// **'The server sent a response we could not read. Refresh before trying again.'**
  String get merchantProductErrorInvalid;

  /// No description provided for @merchantProductErrorUnexpected.
  ///
  /// In en, this message translates to:
  /// **'Something went wrong. Try again.'**
  String get merchantProductErrorUnexpected;

  /// No description provided for @merchantMediaTitle.
  ///
  /// In en, this message translates to:
  /// **'Images'**
  String get merchantMediaTitle;

  /// No description provided for @merchantMediaLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading images'**
  String get merchantMediaLoading;

  /// No description provided for @merchantMediaEmpty.
  ///
  /// In en, this message translates to:
  /// **'No images yet. Add at least one image before publishing.'**
  String get merchantMediaEmpty;

  /// No description provided for @merchantMediaReadOnly.
  ///
  /// In en, this message translates to:
  /// **'Unpublish the product to change its images.'**
  String get merchantMediaReadOnly;

  /// No description provided for @merchantMediaAdd.
  ///
  /// In en, this message translates to:
  /// **'Add image'**
  String get merchantMediaAdd;

  /// No description provided for @merchantMediaReplace.
  ///
  /// In en, this message translates to:
  /// **'Replace'**
  String get merchantMediaReplace;

  /// No description provided for @merchantMediaDelete.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get merchantMediaDelete;

  /// No description provided for @merchantMediaUpload.
  ///
  /// In en, this message translates to:
  /// **'Upload'**
  String get merchantMediaUpload;

  /// No description provided for @merchantMediaDiscard.
  ///
  /// In en, this message translates to:
  /// **'Discard'**
  String get merchantMediaDiscard;

  /// No description provided for @merchantMediaCancelUpload.
  ///
  /// In en, this message translates to:
  /// **'Cancel upload'**
  String get merchantMediaCancelUpload;

  /// No description provided for @merchantMediaPendingTitle.
  ///
  /// In en, this message translates to:
  /// **'Selected image (not uploaded yet)'**
  String get merchantMediaPendingTitle;

  /// No description provided for @merchantMediaPendingReplaceTitle.
  ///
  /// In en, this message translates to:
  /// **'Selected replacement (not uploaded yet)'**
  String get merchantMediaPendingReplaceTitle;

  /// No description provided for @merchantMediaUploading.
  ///
  /// In en, this message translates to:
  /// **'Uploading image'**
  String get merchantMediaUploading;

  /// No description provided for @merchantMediaReplacing.
  ///
  /// In en, this message translates to:
  /// **'Replacing image'**
  String get merchantMediaReplacing;

  /// No description provided for @merchantMediaDeleting.
  ///
  /// In en, this message translates to:
  /// **'Deleting image'**
  String get merchantMediaDeleting;

  /// No description provided for @merchantMediaImageLabel.
  ///
  /// In en, this message translates to:
  /// **'Product image'**
  String get merchantMediaImageLabel;

  /// No description provided for @merchantMediaImageUnavailable.
  ///
  /// In en, this message translates to:
  /// **'This image could not be loaded.'**
  String get merchantMediaImageUnavailable;

  /// No description provided for @merchantMediaUploaded.
  ///
  /// In en, this message translates to:
  /// **'Image uploaded.'**
  String get merchantMediaUploaded;

  /// No description provided for @merchantMediaReplaced.
  ///
  /// In en, this message translates to:
  /// **'Image replaced.'**
  String get merchantMediaReplaced;

  /// No description provided for @merchantMediaDeleted.
  ///
  /// In en, this message translates to:
  /// **'Image deleted.'**
  String get merchantMediaDeleted;

  /// No description provided for @merchantMediaDeleteConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete this image?'**
  String get merchantMediaDeleteConfirmTitle;

  /// No description provided for @merchantMediaDeleteConfirmMessage.
  ///
  /// In en, this message translates to:
  /// **'The image is removed from the product. This cannot be undone.'**
  String get merchantMediaDeleteConfirmMessage;

  /// No description provided for @merchantMediaIssueEmpty.
  ///
  /// In en, this message translates to:
  /// **'The selected file is empty.'**
  String get merchantMediaIssueEmpty;

  /// No description provided for @merchantMediaIssueTooLarge.
  ///
  /// In en, this message translates to:
  /// **'The image is larger than 5 MB. Choose a smaller one.'**
  String get merchantMediaIssueTooLarge;

  /// No description provided for @merchantMediaIssueUnsupported.
  ///
  /// In en, this message translates to:
  /// **'Only JPEG, PNG and WebP images are supported.'**
  String get merchantMediaIssueUnsupported;

  /// No description provided for @merchantMediaPickerUnavailable.
  ///
  /// In en, this message translates to:
  /// **'The photo picker could not be opened.'**
  String get merchantMediaPickerUnavailable;

  /// No description provided for @merchantMediaRecoveredNotice.
  ///
  /// In en, this message translates to:
  /// **'The app restarted while you were choosing an image. The image was recovered. Open the product to upload it.'**
  String get merchantMediaRecoveredNotice;

  /// No description provided for @merchantMediaRecoveredOpen.
  ///
  /// In en, this message translates to:
  /// **'Open product'**
  String get merchantMediaRecoveredOpen;

  /// No description provided for @merchantMediaRecoveryFailed.
  ///
  /// In en, this message translates to:
  /// **'The app restarted while you were choosing an image and the image could not be recovered. Choose it again.'**
  String get merchantMediaRecoveryFailed;

  /// No description provided for @merchantMediaErrorValidation.
  ///
  /// In en, this message translates to:
  /// **'The image request was not valid. Choose the image again.'**
  String get merchantMediaErrorValidation;

  /// No description provided for @merchantMediaErrorInvalidImage.
  ///
  /// In en, this message translates to:
  /// **'The server could not read this file as an image. Choose another image.'**
  String get merchantMediaErrorInvalidImage;

  /// No description provided for @merchantMediaErrorUnsupportedType.
  ///
  /// In en, this message translates to:
  /// **'The server does not accept this image format. Use JPEG, PNG or WebP.'**
  String get merchantMediaErrorUnsupportedType;

  /// No description provided for @merchantMediaErrorTooLarge.
  ///
  /// In en, this message translates to:
  /// **'The server rejected the image because it is larger than 5 MB.'**
  String get merchantMediaErrorTooLarge;

  /// No description provided for @merchantMediaErrorDimensions.
  ///
  /// In en, this message translates to:
  /// **'The image is wider or taller than 4000 pixels. Choose a smaller one.'**
  String get merchantMediaErrorDimensions;

  /// No description provided for @merchantMediaErrorPublished.
  ///
  /// In en, this message translates to:
  /// **'Images cannot be changed while the product is published. Unpublish it first. The product was refreshed.'**
  String get merchantMediaErrorPublished;

  /// No description provided for @merchantMediaErrorIdempotency.
  ///
  /// In en, this message translates to:
  /// **'That request conflicts with an earlier one. Choose the image again.'**
  String get merchantMediaErrorIdempotency;

  /// No description provided for @merchantMediaErrorStorage.
  ///
  /// In en, this message translates to:
  /// **'The image could not be stored. Nothing was saved. Try again.'**
  String get merchantMediaErrorStorage;

  /// No description provided for @merchantMediaErrorNotFound.
  ///
  /// In en, this message translates to:
  /// **'This image or product no longer exists. The list was refreshed.'**
  String get merchantMediaErrorNotFound;

  /// No description provided for @merchantMediaErrorNetwork.
  ///
  /// In en, this message translates to:
  /// **'No connection. We could not confirm the change. Your selected image is kept; retry, or check the list first.'**
  String get merchantMediaErrorNetwork;

  /// No description provided for @merchantMediaErrorRateLimited.
  ///
  /// In en, this message translates to:
  /// **'Too many requests. Wait a moment and try again. Your selected image is kept.'**
  String get merchantMediaErrorRateLimited;

  /// No description provided for @merchantMediaErrorUnauthorized.
  ///
  /// In en, this message translates to:
  /// **'Your session could not be verified. Sign in again.'**
  String get merchantMediaErrorUnauthorized;

  /// No description provided for @merchantMediaErrorInvalid.
  ///
  /// In en, this message translates to:
  /// **'The server sent a response we could not read. The list was refreshed.'**
  String get merchantMediaErrorInvalid;

  /// No description provided for @merchantMediaErrorCancelled.
  ///
  /// In en, this message translates to:
  /// **'Cancelled. The list was refreshed to check what the server saved. Your selected image is kept.'**
  String get merchantMediaErrorCancelled;

  /// No description provided for @merchantMediaErrorUnexpected.
  ///
  /// In en, this message translates to:
  /// **'Something went wrong. Try again.'**
  String get merchantMediaErrorUnexpected;

  /// No description provided for @merchantProductPublishNeedsImage.
  ///
  /// In en, this message translates to:
  /// **'Add at least one image before publishing.'**
  String get merchantProductPublishNeedsImage;

  /// No description provided for @merchantBrandingTitle.
  ///
  /// In en, this message translates to:
  /// **'Store branding'**
  String get merchantBrandingTitle;

  /// No description provided for @merchantBrandingLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading branding'**
  String get merchantBrandingLoading;

  /// No description provided for @merchantBrandingNameLabel.
  ///
  /// In en, this message translates to:
  /// **'Store name'**
  String get merchantBrandingNameLabel;

  /// No description provided for @merchantBrandingNameEmpty.
  ///
  /// In en, this message translates to:
  /// **'Enter a store name.'**
  String get merchantBrandingNameEmpty;

  /// No description provided for @merchantBrandingNameTooLong.
  ///
  /// In en, this message translates to:
  /// **'The store name can have at most {max} characters.'**
  String merchantBrandingNameTooLong(int max);

  /// No description provided for @merchantBrandingPrimaryLabel.
  ///
  /// In en, this message translates to:
  /// **'Primary color'**
  String get merchantBrandingPrimaryLabel;

  /// No description provided for @merchantBrandingSecondaryLabel.
  ///
  /// In en, this message translates to:
  /// **'Secondary color (optional)'**
  String get merchantBrandingSecondaryLabel;

  /// No description provided for @merchantBrandingColorHint.
  ///
  /// In en, this message translates to:
  /// **'#RRGGBB'**
  String get merchantBrandingColorHint;

  /// No description provided for @merchantBrandingColorEmpty.
  ///
  /// In en, this message translates to:
  /// **'Enter a color as #RRGGBB.'**
  String get merchantBrandingColorEmpty;

  /// No description provided for @merchantBrandingColorInvalid.
  ///
  /// In en, this message translates to:
  /// **'Use the format #RRGGBB, for example #1A73E8.'**
  String get merchantBrandingColorInvalid;

  /// No description provided for @merchantBrandingPickColor.
  ///
  /// In en, this message translates to:
  /// **'Pick {color}'**
  String merchantBrandingPickColor(String color);

  /// No description provided for @merchantBrandingClearSecondary.
  ///
  /// In en, this message translates to:
  /// **'No secondary color'**
  String get merchantBrandingClearSecondary;

  /// No description provided for @merchantBrandingPreview.
  ///
  /// In en, this message translates to:
  /// **'Preview'**
  String get merchantBrandingPreview;

  /// No description provided for @merchantBrandingContrastGood.
  ///
  /// In en, this message translates to:
  /// **'Text on this color is easy to read.'**
  String get merchantBrandingContrastGood;

  /// No description provided for @merchantBrandingContrastLow.
  ///
  /// In en, this message translates to:
  /// **'Text on this color may be hard to read.'**
  String get merchantBrandingContrastLow;

  /// No description provided for @merchantBrandingNoRecord.
  ///
  /// In en, this message translates to:
  /// **'This store has no branding yet. Fill in the fields and save.'**
  String get merchantBrandingNoRecord;

  /// No description provided for @merchantBrandingSave.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get merchantBrandingSave;

  /// No description provided for @merchantBrandingSaving.
  ///
  /// In en, this message translates to:
  /// **'Saving'**
  String get merchantBrandingSaving;

  /// No description provided for @merchantBrandingSaved.
  ///
  /// In en, this message translates to:
  /// **'Branding saved.'**
  String get merchantBrandingSaved;

  /// No description provided for @merchantBrandingErrorValidation.
  ///
  /// In en, this message translates to:
  /// **'The server rejected these values. Check them and try again.'**
  String get merchantBrandingErrorValidation;

  /// No description provided for @merchantBrandingErrorNetwork.
  ///
  /// In en, this message translates to:
  /// **'No connection. We could not confirm the save, so reload before trying again. Your input is kept.'**
  String get merchantBrandingErrorNetwork;

  /// No description provided for @merchantBrandingErrorRateLimited.
  ///
  /// In en, this message translates to:
  /// **'Too many requests. Wait a moment and try again. Your input is kept.'**
  String get merchantBrandingErrorRateLimited;

  /// No description provided for @merchantBrandingErrorUnauthorized.
  ///
  /// In en, this message translates to:
  /// **'Your session could not be verified. Sign in again.'**
  String get merchantBrandingErrorUnauthorized;

  /// No description provided for @merchantBrandingErrorInvalid.
  ///
  /// In en, this message translates to:
  /// **'The server sent a response we could not read. Reload to check what was saved.'**
  String get merchantBrandingErrorInvalid;

  /// No description provided for @merchantBrandingErrorUnexpected.
  ///
  /// In en, this message translates to:
  /// **'Something went wrong. Try again. Your input is kept.'**
  String get merchantBrandingErrorUnexpected;

  /// No description provided for @merchantBrandingReload.
  ///
  /// In en, this message translates to:
  /// **'Reload'**
  String get merchantBrandingReload;

  /// No description provided for @merchantContactTitle.
  ///
  /// In en, this message translates to:
  /// **'Store contact'**
  String get merchantContactTitle;

  /// No description provided for @merchantContactLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading contact details'**
  String get merchantContactLoading;

  /// No description provided for @merchantContactPhoneLabel.
  ///
  /// In en, this message translates to:
  /// **'Phone'**
  String get merchantContactPhoneLabel;

  /// No description provided for @merchantContactWhatsappLabel.
  ///
  /// In en, this message translates to:
  /// **'WhatsApp'**
  String get merchantContactWhatsappLabel;

  /// No description provided for @merchantContactEmailLabel.
  ///
  /// In en, this message translates to:
  /// **'Email'**
  String get merchantContactEmailLabel;

  /// No description provided for @merchantContactPhoneInvalid.
  ///
  /// In en, this message translates to:
  /// **'Use 8 to 15 digits with an optional leading +, no spaces or dashes.'**
  String get merchantContactPhoneInvalid;

  /// No description provided for @merchantContactEmailInvalid.
  ///
  /// In en, this message translates to:
  /// **'Enter one email address, for example name@example.com.'**
  String get merchantContactEmailInvalid;

  /// No description provided for @merchantContactEmailTooLong.
  ///
  /// In en, this message translates to:
  /// **'The email can have at most {max} characters.'**
  String merchantContactEmailTooLong(int max);

  /// No description provided for @merchantContactClearPhone.
  ///
  /// In en, this message translates to:
  /// **'Remove phone'**
  String get merchantContactClearPhone;

  /// No description provided for @merchantContactClearWhatsapp.
  ///
  /// In en, this message translates to:
  /// **'Remove WhatsApp'**
  String get merchantContactClearWhatsapp;

  /// No description provided for @merchantContactClearEmail.
  ///
  /// In en, this message translates to:
  /// **'Remove email'**
  String get merchantContactClearEmail;

  /// No description provided for @merchantContactNoRecord.
  ///
  /// In en, this message translates to:
  /// **'This store has no contact details yet. Fill in any of the fields and save.'**
  String get merchantContactNoRecord;

  /// No description provided for @merchantContactSave.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get merchantContactSave;

  /// No description provided for @merchantContactSaving.
  ///
  /// In en, this message translates to:
  /// **'Saving'**
  String get merchantContactSaving;

  /// No description provided for @merchantContactSaved.
  ///
  /// In en, this message translates to:
  /// **'Contact details saved.'**
  String get merchantContactSaved;

  /// No description provided for @merchantContactErrorValidation.
  ///
  /// In en, this message translates to:
  /// **'The server rejected these values. Check them and try again.'**
  String get merchantContactErrorValidation;

  /// No description provided for @merchantContactErrorNetwork.
  ///
  /// In en, this message translates to:
  /// **'No connection. We could not confirm the save, so reload before trying again. Your input is kept.'**
  String get merchantContactErrorNetwork;

  /// No description provided for @merchantContactErrorRateLimited.
  ///
  /// In en, this message translates to:
  /// **'Too many requests. Wait a moment and try again. Your input is kept.'**
  String get merchantContactErrorRateLimited;

  /// No description provided for @merchantContactErrorUnauthorized.
  ///
  /// In en, this message translates to:
  /// **'Your session could not be verified. Sign in again.'**
  String get merchantContactErrorUnauthorized;

  /// No description provided for @merchantContactErrorInvalid.
  ///
  /// In en, this message translates to:
  /// **'The server sent a response we could not read. Reload to check what was saved.'**
  String get merchantContactErrorInvalid;

  /// No description provided for @merchantContactErrorUnexpected.
  ///
  /// In en, this message translates to:
  /// **'Something went wrong. Try again. Your input is kept.'**
  String get merchantContactErrorUnexpected;

  /// No description provided for @merchantContactReload.
  ///
  /// In en, this message translates to:
  /// **'Reload'**
  String get merchantContactReload;

  /// No description provided for @merchantMediaErrorBrandingRequired.
  ///
  /// In en, this message translates to:
  /// **'Save your store branding first, then add a logo.'**
  String get merchantMediaErrorBrandingRequired;

  /// No description provided for @merchantLogoTitle.
  ///
  /// In en, this message translates to:
  /// **'Store logo'**
  String get merchantLogoTitle;

  /// No description provided for @merchantLogoNeedsBranding.
  ///
  /// In en, this message translates to:
  /// **'Save your store branding below first, then you can add a logo.'**
  String get merchantLogoNeedsBranding;

  /// No description provided for @merchantLogoEmpty.
  ///
  /// In en, this message translates to:
  /// **'No logo yet.'**
  String get merchantLogoEmpty;

  /// No description provided for @merchantLogoPendingTitle.
  ///
  /// In en, this message translates to:
  /// **'New logo (not uploaded yet)'**
  String get merchantLogoPendingTitle;

  /// No description provided for @merchantLogoPendingReplaceTitle.
  ///
  /// In en, this message translates to:
  /// **'Replacement logo (not uploaded yet)'**
  String get merchantLogoPendingReplaceTitle;

  /// No description provided for @merchantLogoAdd.
  ///
  /// In en, this message translates to:
  /// **'Add logo'**
  String get merchantLogoAdd;

  /// No description provided for @merchantLogoReplace.
  ///
  /// In en, this message translates to:
  /// **'Replace logo'**
  String get merchantLogoReplace;

  /// No description provided for @merchantLogoUpload.
  ///
  /// In en, this message translates to:
  /// **'Upload logo'**
  String get merchantLogoUpload;

  /// No description provided for @merchantLogoUploading.
  ///
  /// In en, this message translates to:
  /// **'Uploading logo...'**
  String get merchantLogoUploading;

  /// No description provided for @merchantLogoRemoving.
  ///
  /// In en, this message translates to:
  /// **'Removing logo...'**
  String get merchantLogoRemoving;

  /// No description provided for @merchantLogoRemove.
  ///
  /// In en, this message translates to:
  /// **'Remove logo'**
  String get merchantLogoRemove;

  /// No description provided for @merchantLogoRemoveConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Remove the logo?'**
  String get merchantLogoRemoveConfirmTitle;

  /// No description provided for @merchantLogoRemoveConfirmMessage.
  ///
  /// In en, this message translates to:
  /// **'The store will have no logo until you upload a new one.'**
  String get merchantLogoRemoveConfirmMessage;

  /// No description provided for @merchantLogoUploaded.
  ///
  /// In en, this message translates to:
  /// **'Logo uploaded.'**
  String get merchantLogoUploaded;

  /// No description provided for @merchantLogoRemoved.
  ///
  /// In en, this message translates to:
  /// **'Logo removed.'**
  String get merchantLogoRemoved;

  /// No description provided for @merchantLogoImageLabel.
  ///
  /// In en, this message translates to:
  /// **'Current store logo'**
  String get merchantLogoImageLabel;

  /// No description provided for @adminLoginTitle.
  ///
  /// In en, this message translates to:
  /// **'Super Admin sign in'**
  String get adminLoginTitle;

  /// No description provided for @adminLoginHint.
  ///
  /// In en, this message translates to:
  /// **'Sign in with the account that operates this installation.'**
  String get adminLoginHint;

  /// No description provided for @adminLoginNotAdmin.
  ///
  /// In en, this message translates to:
  /// **'This account is not a Super Admin.'**
  String get adminLoginNotAdmin;

  /// No description provided for @adminCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get adminCancel;

  /// No description provided for @adminAccessDeniedTitle.
  ///
  /// In en, this message translates to:
  /// **'Access denied'**
  String get adminAccessDeniedTitle;

  /// No description provided for @adminAccessDeniedMessage.
  ///
  /// In en, this message translates to:
  /// **'This account cannot open the administration area.'**
  String get adminAccessDeniedMessage;

  /// No description provided for @adminStepUpTitle.
  ///
  /// In en, this message translates to:
  /// **'Confirm your password'**
  String get adminStepUpTitle;

  /// No description provided for @adminStepUpHint.
  ///
  /// In en, this message translates to:
  /// **'Changing a tenant or a membership needs your password again.'**
  String get adminStepUpHint;

  /// No description provided for @adminStepUpPassword.
  ///
  /// In en, this message translates to:
  /// **'Password'**
  String get adminStepUpPassword;

  /// No description provided for @adminStepUpPasswordRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter your password'**
  String get adminStepUpPasswordRequired;

  /// No description provided for @adminStepUpSubmit.
  ///
  /// In en, this message translates to:
  /// **'Confirm'**
  String get adminStepUpSubmit;

  /// No description provided for @adminErrorUnauthenticated.
  ///
  /// In en, this message translates to:
  /// **'Your session ended. Sign in again.'**
  String get adminErrorUnauthenticated;

  /// No description provided for @adminErrorForbidden.
  ///
  /// In en, this message translates to:
  /// **'This account is not allowed to perform admin operations.'**
  String get adminErrorForbidden;

  /// No description provided for @adminErrorStepUp.
  ///
  /// In en, this message translates to:
  /// **'Confirm your password and try again.'**
  String get adminErrorStepUp;

  /// No description provided for @adminErrorNotFound.
  ///
  /// In en, this message translates to:
  /// **'That record no longer exists.'**
  String get adminErrorNotFound;

  /// No description provided for @adminErrorValidation.
  ///
  /// In en, this message translates to:
  /// **'Check the values you entered.'**
  String get adminErrorValidation;

  /// No description provided for @adminErrorConflict.
  ///
  /// In en, this message translates to:
  /// **'That record already exists.'**
  String get adminErrorConflict;

  /// No description provided for @adminErrorInvalidState.
  ///
  /// In en, this message translates to:
  /// **'That record cannot change state right now.'**
  String get adminErrorInvalidState;

  /// No description provided for @adminErrorUnavailable.
  ///
  /// In en, this message translates to:
  /// **'The admin database is not available right now.'**
  String get adminErrorUnavailable;

  /// No description provided for @adminErrorNetwork.
  ///
  /// In en, this message translates to:
  /// **'No connection. Nothing was confirmed.'**
  String get adminErrorNetwork;

  /// No description provided for @adminErrorRateLimited.
  ///
  /// In en, this message translates to:
  /// **'Too many requests. Wait a moment and try again.'**
  String get adminErrorRateLimited;

  /// No description provided for @adminErrorInvalidData.
  ///
  /// In en, this message translates to:
  /// **'The server answer was not understood.'**
  String get adminErrorInvalidData;

  /// No description provided for @adminErrorUnexpected.
  ///
  /// In en, this message translates to:
  /// **'Something went wrong. Try again.'**
  String get adminErrorUnexpected;

  /// No description provided for @adminTenantsTitle.
  ///
  /// In en, this message translates to:
  /// **'Tenants'**
  String get adminTenantsTitle;

  /// No description provided for @adminTenantsEmpty.
  ///
  /// In en, this message translates to:
  /// **'No tenants yet.'**
  String get adminTenantsEmpty;

  /// No description provided for @adminTenantActive.
  ///
  /// In en, this message translates to:
  /// **'Active'**
  String get adminTenantActive;

  /// No description provided for @adminTenantSuspended.
  ///
  /// In en, this message translates to:
  /// **'Suspended'**
  String get adminTenantSuspended;

  /// No description provided for @adminSuspend.
  ///
  /// In en, this message translates to:
  /// **'Suspend'**
  String get adminSuspend;

  /// No description provided for @adminReactivate.
  ///
  /// In en, this message translates to:
  /// **'Reactivate'**
  String get adminReactivate;

  /// No description provided for @adminCreateTenantTitle.
  ///
  /// In en, this message translates to:
  /// **'New tenant'**
  String get adminCreateTenantTitle;

  /// No description provided for @adminAuditTitle.
  ///
  /// In en, this message translates to:
  /// **'Audit log'**
  String get adminAuditTitle;

  /// No description provided for @adminStatusTitle.
  ///
  /// In en, this message translates to:
  /// **'System status'**
  String get adminStatusTitle;

  /// No description provided for @adminMembershipsTitle.
  ///
  /// In en, this message translates to:
  /// **'Memberships'**
  String get adminMembershipsTitle;

  /// No description provided for @adminTenantStatusChanged.
  ///
  /// In en, this message translates to:
  /// **'Tenant updated.'**
  String get adminTenantStatusChanged;

  /// No description provided for @adminLoadMore.
  ///
  /// In en, this message translates to:
  /// **'Load more'**
  String get adminLoadMore;

  /// No description provided for @adminCreateTenantHint.
  ///
  /// In en, this message translates to:
  /// **'The code is the public store code. It cannot be changed later.'**
  String get adminCreateTenantHint;

  /// No description provided for @adminCreateTenantCode.
  ///
  /// In en, this message translates to:
  /// **'Store code'**
  String get adminCreateTenantCode;

  /// No description provided for @adminCreateTenantName.
  ///
  /// In en, this message translates to:
  /// **'Store name'**
  String get adminCreateTenantName;

  /// No description provided for @adminCreateTenantCodeRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter a store code'**
  String get adminCreateTenantCodeRequired;

  /// No description provided for @adminCreateTenantNameRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter a store name'**
  String get adminCreateTenantNameRequired;

  /// No description provided for @adminCreateTenantDone.
  ///
  /// In en, this message translates to:
  /// **'Tenant created.'**
  String get adminCreateTenantDone;

  /// No description provided for @adminStatusDatabase.
  ///
  /// In en, this message translates to:
  /// **'Database'**
  String get adminStatusDatabase;

  /// No description provided for @adminStatusCanary.
  ///
  /// In en, this message translates to:
  /// **'Row-level security canary'**
  String get adminStatusCanary;

  /// No description provided for @adminStatusMail.
  ///
  /// In en, this message translates to:
  /// **'Email sending'**
  String get adminStatusMail;

  /// No description provided for @adminStatusUp.
  ///
  /// In en, this message translates to:
  /// **'Up'**
  String get adminStatusUp;

  /// No description provided for @adminStatusDown.
  ///
  /// In en, this message translates to:
  /// **'Down'**
  String get adminStatusDown;

  /// No description provided for @adminStatusCanaryOk.
  ///
  /// In en, this message translates to:
  /// **'Passed'**
  String get adminStatusCanaryOk;

  /// No description provided for @adminStatusCanaryFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed'**
  String get adminStatusCanaryFailed;

  /// No description provided for @adminStatusCanaryUnknown.
  ///
  /// In en, this message translates to:
  /// **'Unknown'**
  String get adminStatusCanaryUnknown;

  /// No description provided for @adminStatusMailOk.
  ///
  /// In en, this message translates to:
  /// **'Working'**
  String get adminStatusMailOk;

  /// No description provided for @adminStatusMailDegraded.
  ///
  /// In en, this message translates to:
  /// **'Degraded'**
  String get adminStatusMailDegraded;

  /// No description provided for @adminRefresh.
  ///
  /// In en, this message translates to:
  /// **'Refresh'**
  String get adminRefresh;

  /// No description provided for @adminMembershipUserId.
  ///
  /// In en, this message translates to:
  /// **'User id'**
  String get adminMembershipUserId;

  /// No description provided for @adminMembershipUserIdRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter the user id'**
  String get adminMembershipUserIdRequired;

  /// No description provided for @adminMembershipUserIdInvalid.
  ///
  /// In en, this message translates to:
  /// **'A user id is a UUID'**
  String get adminMembershipUserIdInvalid;

  /// No description provided for @adminMembershipGrant.
  ///
  /// In en, this message translates to:
  /// **'Grant Merchant access'**
  String get adminMembershipGrant;

  /// No description provided for @adminMembershipRevoke.
  ///
  /// In en, this message translates to:
  /// **'Revoke Merchant access'**
  String get adminMembershipRevoke;

  /// No description provided for @adminMembershipGranted.
  ///
  /// In en, this message translates to:
  /// **'Membership granted.'**
  String get adminMembershipGranted;

  /// No description provided for @adminMembershipRevoked.
  ///
  /// In en, this message translates to:
  /// **'Membership revoked.'**
  String get adminMembershipRevoked;

  /// No description provided for @adminAuditOutcome.
  ///
  /// In en, this message translates to:
  /// **'Outcome'**
  String get adminAuditOutcome;

  /// No description provided for @adminAuditAll.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get adminAuditAll;

  /// No description provided for @adminAuditAllowed.
  ///
  /// In en, this message translates to:
  /// **'Allowed'**
  String get adminAuditAllowed;

  /// No description provided for @adminAuditRejected.
  ///
  /// In en, this message translates to:
  /// **'Rejected'**
  String get adminAuditRejected;

  /// No description provided for @adminAuditFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed'**
  String get adminAuditFailed;

  /// No description provided for @adminAuditEmpty.
  ///
  /// In en, this message translates to:
  /// **'No audit entries match.'**
  String get adminAuditEmpty;

  /// No description provided for @adminAuditActor.
  ///
  /// In en, this message translates to:
  /// **'Actor'**
  String get adminAuditActor;

  /// No description provided for @adminOpenArea.
  ///
  /// In en, this message translates to:
  /// **'Administration'**
  String get adminOpenArea;

  /// No description provided for @profileTitle.
  ///
  /// In en, this message translates to:
  /// **'Profile'**
  String get profileTitle;

  /// No description provided for @profileLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading your profile...'**
  String get profileLoading;

  /// No description provided for @profileRetry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get profileRetry;

  /// No description provided for @profileEmailLabel.
  ///
  /// In en, this message translates to:
  /// **'Email'**
  String get profileEmailLabel;

  /// No description provided for @profileNameLabel.
  ///
  /// In en, this message translates to:
  /// **'Display name'**
  String get profileNameLabel;

  /// No description provided for @profileSave.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get profileSave;

  /// No description provided for @profileClearName.
  ///
  /// In en, this message translates to:
  /// **'Clear name'**
  String get profileClearName;

  /// No description provided for @profileSaved.
  ///
  /// In en, this message translates to:
  /// **'Saved.'**
  String get profileSaved;

  /// No description provided for @profileLanguageLabel.
  ///
  /// In en, this message translates to:
  /// **'App language'**
  String get profileLanguageLabel;

  /// No description provided for @profileLanguageEnglish.
  ///
  /// In en, this message translates to:
  /// **'English'**
  String get profileLanguageEnglish;

  /// No description provided for @profileLanguageArabic.
  ///
  /// In en, this message translates to:
  /// **'Arabic'**
  String get profileLanguageArabic;

  /// No description provided for @profileErrorAuth.
  ///
  /// In en, this message translates to:
  /// **'Your session ended. Sign in again.'**
  String get profileErrorAuth;

  /// No description provided for @profileErrorValidation.
  ///
  /// In en, this message translates to:
  /// **'Enter a name of 80 characters or fewer.'**
  String get profileErrorValidation;

  /// No description provided for @profileErrorNetwork.
  ///
  /// In en, this message translates to:
  /// **'Could not reach the server. Check your connection and try again.'**
  String get profileErrorNetwork;

  /// No description provided for @profileErrorRateLimited.
  ///
  /// In en, this message translates to:
  /// **'Too many attempts. Wait a moment and try again.'**
  String get profileErrorRateLimited;

  /// No description provided for @profileErrorUnexpected.
  ///
  /// In en, this message translates to:
  /// **'Something went wrong. Try again.'**
  String get profileErrorUnexpected;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['ar', 'en'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'ar':
      return AppLocalizationsAr();
    case 'en':
      return AppLocalizationsEn();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
