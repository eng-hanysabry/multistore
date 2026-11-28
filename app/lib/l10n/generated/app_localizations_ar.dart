// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Arabic (`ar`).
class AppLocalizationsAr extends AppLocalizations {
  AppLocalizationsAr([String locale = 'ar']) : super(locale);

  @override
  String get appTitle => 'ملتي ستور';

  @override
  String get foundationReady => 'الأساس جاهز';

  @override
  String get storeEntryTitle => 'ادخل متجرًا';

  @override
  String get storeEntryHint => 'كود المتجر';

  @override
  String get storeEntryButton => 'افتح المتجر';

  @override
  String get storeEntryInvalid => 'أدخل كود المتجر';

  @override
  String storeHomeTitle(String tenantCode) {
    return 'متجر $tenantCode';
  }

  @override
  String get categoriesTitle => 'الأقسام';

  @override
  String get categoriesEmpty => 'لا توجد أقسام بعد';

  @override
  String get productsTitle => 'المنتجات';

  @override
  String get productsEmpty => 'لا توجد منتجات بعد';

  @override
  String get searchTitle => 'البحث';

  @override
  String get searchHint => 'ابحث في المنتجات';

  @override
  String get searchIdle => 'اكتب للبحث في هذا المتجر';

  @override
  String get searchEmpty => 'لا توجد منتجات مطابقة';

  @override
  String get storeNotFoundTitle => 'المتجر غير موجود';

  @override
  String get storeNotFoundMessage => 'تحقق من كود المتجر وحاول مرة أخرى.';

  @override
  String get productNotFoundTitle => 'المنتج غير متاح';

  @override
  String get routeNotFoundTitle => 'الصفحة غير موجودة';

  @override
  String get errorGeneric => 'حدث خطأ ما';

  @override
  String get errorConnection => 'لا يوجد اتصال. تحقق من الشبكة وحاول مرة أخرى.';

  @override
  String get errorTimeout => 'انتهت مهلة الطلب. حاول مرة أخرى.';

  @override
  String get rateLimitedTitle => 'طلبات كثيرة جدًا';

  @override
  String rateLimitedWait(int seconds) {
    return 'يمكنك إعادة المحاولة بعد $seconds ثانية';
  }

  @override
  String get retry => 'إعادة المحاولة';

  @override
  String get back => 'رجوع';

  @override
  String get imageUnavailable => 'الصورة غير متاحة';

  @override
  String get priceUnavailable => 'السعر غير متاح';
}
