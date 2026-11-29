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
}
