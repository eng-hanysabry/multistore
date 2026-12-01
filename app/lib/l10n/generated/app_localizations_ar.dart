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

  @override
  String get authSignIn => 'تسجيل الدخول';

  @override
  String get authSignOut => 'تسجيل الخروج';

  @override
  String get authRegisterTitle => 'إنشاء حساب';

  @override
  String get authEmailHint => 'البريد الإلكتروني';

  @override
  String get authPasswordHint => 'كلمة المرور';

  @override
  String get authNewPasswordHint => 'كلمة المرور الجديدة';

  @override
  String get authEmailInvalid => 'أدخلي بريدًا إلكترونيًا صحيحًا';

  @override
  String get authPasswordTooShort => 'كلمة المرور يجب ألا تقل عن 8 أحرف';

  @override
  String get authCodeHint => 'الرمز المكوّن من 6 أرقام';

  @override
  String get authCodeInvalid => 'أدخلي الرمز المكوّن من 6 أرقام من البريد';

  @override
  String get authRegisterButton => 'إنشاء الحساب';

  @override
  String get authRegisterSuccess =>
      'إذا كان هذا البريد يمكن تسجيله، فقد أرسلنا رمز التحقق.';

  @override
  String get authVerifyTitle => 'تفعيل البريد الإلكتروني';

  @override
  String authVerifyMessage(String email) {
    return 'أدخلي الرمز المكوّن من 6 أرقام المرسل إلى $email.';
  }

  @override
  String get authVerifyButton => 'تفعيل';

  @override
  String get authVerifySuccess => 'تم تفعيل البريد. أهلًا بك!';

  @override
  String get authResendButton => 'إعادة إرسال الرمز';

  @override
  String authResendCooldown(int seconds) {
    return 'يمكنك إعادة الإرسال بعد $seconds ثانية';
  }

  @override
  String get authLoginTitle => 'تسجيل الدخول';

  @override
  String get authLoginButton => 'تسجيل الدخول';

  @override
  String get authInvalidCredentials =>
      'البريد الإلكتروني أو كلمة المرور غير صحيحة.';

  @override
  String get authEmailNotVerified => 'فعّلي بريدك الإلكتروني قبل تسجيل الدخول.';

  @override
  String get authCodeInvalidError => 'الرمز غير صالح.';

  @override
  String get authCodeExpired => 'انتهت صلاحية الرمز.';

  @override
  String get authCodeTooManyAttempts =>
      'محاولات كثيرة جدًا. اطلبي رمزًا جديدًا.';

  @override
  String get authDailyCodeCap => 'طلبات الرموز اليومية تجاوزت الحد.';

  @override
  String get authSessionPersistError =>
      'تعذر إبقاء تسجيل دخولك على هذا الجهاز. يمكنك تسجيل الدخول يدويًا.';

  @override
  String get authResetRequestTitle => 'إعادة تعيين كلمة المرور';

  @override
  String get authResetRequestButton => 'إرسال رمز إعادة التعيين';

  @override
  String get authResetRequestSuccess =>
      'إذا كان هذا البريد مسجلًا، فقد أرسلنا رمز إعادة التعيين.';

  @override
  String get authResetConfirmTitle => 'اختيار كلمة مرور جديدة';

  @override
  String get authResetConfirmButton => 'إعادة تعيين كلمة المرور';

  @override
  String get authResetConfirmSuccess =>
      'تم تحديث كلمة المرور. يمكنك تسجيل الدخول الآن.';

  @override
  String get authForgotPassword => 'نسيتِ كلمة المرور؟';

  @override
  String get authNoAccount => 'لا يوجد حساب؟ أنشئي واحدًا';

  @override
  String get authHaveAccount => 'لديك حساب بالفعل؟ سجّلي الدخول';

  @override
  String get authGoToVerify => 'تفعيل البريد';

  @override
  String get authSignedInAs => 'تم تسجيل الدخول';

  @override
  String get favoritesTitle => 'المفضلة';

  @override
  String get favoritesEmpty => 'لا توجد عناصر مفضلة بعد';

  @override
  String get favoritesLoginPrompt => 'سجّلي الدخول لاستخدام المفضلة';

  @override
  String get favoriteAdd => 'أضيفي إلى المفضلة';

  @override
  String get favoriteRemove => 'إزالة من المفضلة';

  @override
  String get contactStoreTitle => 'تواصل مع المتجر';

  @override
  String get contactStoreEmpty => 'لا توجد قنوات تواصل منشورة بعد';

  @override
  String get contactPhone => 'الهاتف';

  @override
  String get contactWhatsapp => 'واتساب';

  @override
  String get contactEmail => 'البريد الإلكتروني';

  @override
  String get contactOpenUnsupported => 'تعذّر فتح قناة التواصل على جهازك';

  @override
  String get merchantLoginTitle => 'تسجيل دخول التاجر';

  @override
  String get merchantLoginHint => 'سجّل الدخول بحساب التاجر لإدارة متاجرك.';

  @override
  String get merchantStoresTitle => 'متاجرك';

  @override
  String get merchantStoresHint => 'اختر متجرًا لإدارته.';

  @override
  String merchantStoreCode(String tenantCode) {
    return 'رمز المتجر: $tenantCode';
  }

  @override
  String get merchantStoresEmptyTitle => 'لا توجد متاجر متاحة';

  @override
  String get merchantStoresEmptyMessage =>
      'لا يملك هذا الحساب صلاحية نشطة على أي متجر.';

  @override
  String get merchantAccessDeniedTitle => 'الوصول مرفوض';

  @override
  String get merchantAccessDeniedMessage =>
      'هذه المنطقة متاحة لحسابات التجار فقط.';

  @override
  String get merchantAccessDeniedBack => 'رجوع';

  @override
  String get merchantAccessRevokedMessage =>
      'لم تعد لديك صلاحية الوصول إلى هذا المتجر.';

  @override
  String get merchantStoreNotFoundTitle => 'المتجر غير متاح';

  @override
  String get merchantStoreNotFoundMessage => 'هذا المتجر غير متاح لحسابك.';

  @override
  String get merchantBackToStores => 'العودة إلى المتاجر';

  @override
  String get merchantSessionExpired => 'انتهت جلستك. سجّل الدخول مرة أخرى.';

  @override
  String get merchantLoading => 'جارٍ تحميل متاجرك';

  @override
  String get merchantErrorNetwork =>
      'لا يوجد اتصال. تحقق من الشبكة وحاول مرة أخرى.';

  @override
  String get merchantErrorAuth => 'تعذّر التحقق من صلاحيات التاجر.';

  @override
  String get merchantErrorInvalid => 'أرسل الخادم استجابة لا يمكن قراءتها.';

  @override
  String get merchantErrorUnexpected => 'حدث خطأ ما. حاول مرة أخرى.';

  @override
  String get merchantLogout => 'تسجيل الخروج';

  @override
  String get merchantLogoutConfirmTitle => 'تسجيل الخروج؟';

  @override
  String get merchantLogoutConfirmMessage =>
      'ستحتاج إلى تسجيل الدخول مرة أخرى لإدارة متاجرك.';

  @override
  String get merchantLogoutCancel => 'إلغاء';

  @override
  String get merchantSwitchStore => 'تبديل المتجر';

  @override
  String merchantDashboardGreeting(String storeName) {
    return 'مرحبًا، $storeName';
  }

  @override
  String get merchantNavTitle => 'أدوات المتجر';

  @override
  String get merchantTileCategories => 'التصنيفات';

  @override
  String get merchantTileProducts => 'المنتجات';

  @override
  String get merchantTileMedia => 'صور المنتجات';

  @override
  String get merchantTileBranding => 'الهوية البصرية';

  @override
  String get merchantTileContact => 'التواصل';

  @override
  String get merchantTileLogo => 'شعار المتجر';

  @override
  String get merchantFeatureSoon => 'قريبًا';

  @override
  String get merchantCategoriesTitle => 'التصنيفات';

  @override
  String get merchantCategoriesLoading => 'جارٍ تحميل التصنيفات';

  @override
  String get merchantCategoriesEmptyTitle => 'لا توجد تصنيفات بعد';

  @override
  String get merchantCategoriesEmptyMessage => 'أنشئ أول تصنيف لتنظيم منتجاتك.';

  @override
  String get merchantCategoriesPublishedSection => 'المنشورة';

  @override
  String get merchantCategoriesDraftsSection => 'المسودات';

  @override
  String get merchantCategoryStatusPublished => 'منشور';

  @override
  String get merchantCategoryStatusDraft => 'مسودة';

  @override
  String get merchantCategoryCreate => 'تصنيف جديد';

  @override
  String get merchantCategoryCreateTitle => 'تصنيف جديد';

  @override
  String get merchantCategoryCreateSubmit => 'إنشاء';

  @override
  String get merchantCategoryRenameTitle => 'إعادة تسمية التصنيف';

  @override
  String get merchantCategoryRename => 'إعادة التسمية';

  @override
  String get merchantCategoryRenameSubmit => 'حفظ';

  @override
  String get merchantCategoryNameLabel => 'اسم التصنيف';

  @override
  String get merchantCategoryNameEmpty => 'أدخل اسم التصنيف.';

  @override
  String merchantCategoryNameTooLong(int max) {
    return 'يجب ألا يزيد الاسم عن $max حرفًا.';
  }

  @override
  String get merchantCategoryCancel => 'إلغاء';

  @override
  String get merchantCategoryPublish => 'نشر';

  @override
  String get merchantCategoryUnpublish => 'إلغاء النشر';

  @override
  String get merchantCategoryDelete => 'حذف';

  @override
  String get merchantCategoryActions => 'إجراءات التصنيف';

  @override
  String get merchantCategoryUnpublishConfirmTitle => 'إلغاء نشر التصنيف؟';

  @override
  String merchantCategoryUnpublishConfirmMessage(String name) {
    return 'لن يظهر التصنيف \"$name\" للعملاء بعد الآن.';
  }

  @override
  String get merchantCategoryDeleteConfirmTitle => 'حذف التصنيف؟';

  @override
  String merchantCategoryDeleteConfirmMessage(String name) {
    return 'سيتم حذف التصنيف \"$name\" نهائيًا. لا يمكن التراجع عن ذلك.';
  }

  @override
  String get merchantCategoryCreated => 'تم إنشاء التصنيف كمسودة.';

  @override
  String get merchantCategoryRenamed => 'تمت إعادة تسمية التصنيف.';

  @override
  String get merchantCategoryPublished => 'تم نشر التصنيف.';

  @override
  String get merchantCategoryUnpublished => 'تم إلغاء نشر التصنيف.';

  @override
  String get merchantCategoryDeleted => 'تم حذف التصنيف.';

  @override
  String get merchantCategoriesStale =>
      'تم حفظ آخر تغيير، لكن تعذر تحديث القائمة وقد تكون قديمة.';

  @override
  String get merchantCategoriesRefresh => 'تحديث';

  @override
  String get merchantCategoryErrorValidation =>
      'تم رفض اسم التصنيف. راجعه وحاول مرة أخرى.';

  @override
  String get merchantCategoryErrorInvalidState =>
      'التصنيف ليس في حالة تسمح بهذا الإجراء. تم تحديث القائمة.';

  @override
  String get merchantCategoryErrorInUse =>
      'ما زالت هناك منتجات في هذا التصنيف. انقلها منه قبل الحذف.';

  @override
  String get merchantCategoryErrorHasPublishedProducts =>
      'يحتوي هذا التصنيف على منتجات منشورة. ألغِ نشر هذه المنتجات أولًا.';

  @override
  String get merchantCategoryErrorNotFound =>
      'لم يعد هذا التصنيف موجودًا. تم تحديث القائمة.';

  @override
  String get merchantCategoryErrorIdempotencyConflict =>
      'يتعارض هذا الطلب مع طلب سابق. حاول مرة أخرى.';

  @override
  String get merchantCategoryErrorNetwork =>
      'لا يوجد اتصال. لم نتمكن من تأكيد التغيير، لذا راجع القائمة قبل المحاولة مرة أخرى.';

  @override
  String get merchantCategoryErrorRateLimited =>
      'طلبات كثيرة جدًا. انتظر قليلًا ثم حاول مرة أخرى.';

  @override
  String get merchantCategoryErrorUnauthorized =>
      'تعذر التحقق من جلستك. سجّل الدخول مرة أخرى.';

  @override
  String get merchantCategoryErrorInvalid =>
      'أرسل الخادم استجابة لم نتمكن من قراءتها. حدّث القائمة قبل المحاولة مرة أخرى.';

  @override
  String get merchantCategoryErrorUnexpected => 'حدث خطأ ما. حاول مرة أخرى.';
}
