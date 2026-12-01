import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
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
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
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
