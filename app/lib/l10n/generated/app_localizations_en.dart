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
}
