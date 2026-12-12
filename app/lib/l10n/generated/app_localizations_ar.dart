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

  @override
  String get merchantProductsTitle => 'المنتجات';

  @override
  String get merchantProductsLoading => 'جارٍ تحميل المنتجات';

  @override
  String get merchantProductsEmptyTitle => 'لا توجد منتجات بعد';

  @override
  String get merchantProductsEmptyMessage => 'أنشئ أول منتج لك. يبدأ كمسودة.';

  @override
  String get merchantProductsNoMatches =>
      'لا توجد منتجات تطابق البحث أو التصفية.';

  @override
  String get merchantProductsSearchHint => 'ابحث في المنتجات';

  @override
  String get merchantProductsFilterAll => 'الكل';

  @override
  String get merchantProductsFilterDraft => 'المسودات';

  @override
  String get merchantProductsFilterPublished => 'المنشورة';

  @override
  String get merchantProductStatusDraft => 'مسودة';

  @override
  String get merchantProductStatusPublished => 'منشور';

  @override
  String get merchantProductCreate => 'منتج جديد';

  @override
  String get merchantProductCreateTitle => 'منتج جديد';

  @override
  String get merchantProductEditTitle => 'تعديل المنتج';

  @override
  String get merchantProductDetailsTitle => 'المنتج';

  @override
  String get merchantProductDetailsLoading => 'جارٍ تحميل المنتج';

  @override
  String get merchantProductCreateSubmit => 'إنشاء';

  @override
  String get merchantProductSaveSubmit => 'حفظ';

  @override
  String get merchantProductEdit => 'تعديل';

  @override
  String get merchantProductDelete => 'حذف';

  @override
  String get merchantProductPublish => 'نشر';

  @override
  String get merchantProductUnpublish => 'إلغاء النشر';

  @override
  String get merchantProductCancel => 'إلغاء';

  @override
  String get merchantProductNameLabel => 'اسم المنتج';

  @override
  String get merchantProductDescriptionLabel => 'الوصف (اختياري)';

  @override
  String get merchantProductCategoryLabel => 'التصنيف (اختياري)';

  @override
  String get merchantProductCategoryNone => 'بدون تصنيف';

  @override
  String merchantProductCategoryDraftOption(String name) {
    return '$name (مسودة)';
  }

  @override
  String get merchantProductCategoriesUnavailable =>
      'تعذر تحميل التصنيفات. يبقى التصنيف الحالي كما هو.';

  @override
  String get merchantProductPriceLabel => 'السعر (اختياري)';

  @override
  String get merchantProductCurrencyLabel => 'العملة (3 أحرف)';

  @override
  String get merchantProductNameEmpty => 'أدخل اسم المنتج.';

  @override
  String merchantProductNameTooLong(int max) {
    return 'يجب ألا يزيد الاسم عن $max حرفًا.';
  }

  @override
  String merchantProductDescriptionTooLong(int max) {
    return 'يجب ألا يزيد الوصف عن $max حرفًا.';
  }

  @override
  String get merchantProductCategoryInvalid => 'اختر تصنيفًا من القائمة.';

  @override
  String get merchantProductPriceInvalid => 'أدخل السعر كرقم، مثل 10 أو 10.50.';

  @override
  String get merchantProductPriceNegative => 'لا يمكن أن يكون السعر سالبًا.';

  @override
  String get merchantProductPriceTooManyDecimals =>
      'يمكن أن يحتوي السعر على 3 خانات عشرية كحد أقصى.';

  @override
  String get merchantProductPriceTooLarge => 'السعر كبير جدًا.';

  @override
  String get merchantProductPriceNeedsCurrency => 'أدخل عملة لهذا السعر.';

  @override
  String get merchantProductCurrencyNeedsPrice =>
      'أدخل سعرًا لهذه العملة، أو امسح العملة.';

  @override
  String get merchantProductCurrencyInvalid =>
      'استخدم 3 أحرف بالضبط، مثل EGP. يتم التحقق من شكل الرمز فقط وليس من قائمة ISO 4217.';

  @override
  String get merchantProductCannotClear =>
      'مسح هذا الحقل غير متاح حاليًا. أدخل قيمة جديدة أو أبقِ القيمة الحالية.';

  @override
  String get merchantProductNoChanges => 'لم يتم تغيير أي شيء.';

  @override
  String get merchantProductDetailsDescription => 'الوصف';

  @override
  String get merchantProductDetailsCategory => 'التصنيف';

  @override
  String get merchantProductDetailsPrice => 'السعر';

  @override
  String get merchantProductDetailsStatus => 'الحالة';

  @override
  String get merchantProductDetailsCreated => 'تاريخ الإنشاء';

  @override
  String get merchantProductDetailsUpdated => 'آخر تحديث';

  @override
  String get merchantProductDetailsPublished => 'تاريخ النشر';

  @override
  String get merchantProductNoDescription => 'بدون وصف';

  @override
  String get merchantProductNoPrice => 'بدون سعر';

  @override
  String get merchantProductNoCategory => 'بدون تصنيف';

  @override
  String get merchantProductCategoryUnknown => 'تصنيف (الاسم غير متاح)';

  @override
  String merchantProductPriceValue(String amount, String currency) {
    return '$amount $currency';
  }

  @override
  String get merchantProductDeleteConfirmTitle => 'حذف المنتج؟';

  @override
  String merchantProductDeleteConfirmMessage(String name) {
    return 'سيتم حذف \"$name\" نهائيًا. لا يمكن التراجع عن ذلك.';
  }

  @override
  String get merchantProductUnpublishConfirmTitle => 'إلغاء نشر المنتج؟';

  @override
  String merchantProductUnpublishConfirmMessage(String name) {
    return 'لن يكون \"$name\" ظاهرًا للعملاء بعد الآن.';
  }

  @override
  String get merchantProductCreated => 'تم إنشاء المنتج كمسودة.';

  @override
  String get merchantProductUpdated => 'تم تحديث المنتج.';

  @override
  String get merchantProductDeleted => 'تم حذف المنتج.';

  @override
  String get merchantProductPublished => 'تم نشر المنتج.';

  @override
  String get merchantProductUnpublished => 'تم إلغاء نشر المنتج.';

  @override
  String get merchantProductErrorValidation =>
      'رفض الخادم بيانات المنتج. راجعها وحاول مرة أخرى.';

  @override
  String get merchantProductErrorInvalidState =>
      'المنتج ليس في حالة تسمح بهذا الإجراء. تم تحديثه.';

  @override
  String get merchantProductErrorNotFound =>
      'هذا المنتج أو التصنيف المختار لم يعد موجودًا.';

  @override
  String get merchantProductErrorCategoryNotPublished =>
      'تصنيف المنتج غير منشور. انشر التصنيف أولًا ثم انشر المنتج.';

  @override
  String get merchantProductErrorImageRequired =>
      'أضف صورة واحدة نشطة على الأقل للمنتج قبل النشر.';

  @override
  String get merchantProductErrorHasMedia =>
      'لدى هذا المنتج وسائط ولا يمكن حذفه.';

  @override
  String get merchantProductErrorIdempotencyConflict =>
      'يتعارض هذا الطلب مع طلب سابق. حاول مرة أخرى.';

  @override
  String get merchantProductErrorNetwork =>
      'لا يوجد اتصال. تعذر تأكيد التغيير، لذا تحقق من المنتج قبل المحاولة مرة أخرى.';

  @override
  String get merchantProductErrorRateLimited =>
      'طلبات كثيرة جدًا. انتظر قليلًا ثم حاول مرة أخرى.';

  @override
  String get merchantProductErrorUnauthorized =>
      'تعذر التحقق من جلستك. سجّل الدخول مرة أخرى.';

  @override
  String get merchantProductErrorInvalid =>
      'أرسل الخادم ردًا لم نتمكن من قراءته. حدّث قبل المحاولة مرة أخرى.';

  @override
  String get merchantProductErrorUnexpected => 'حدث خطأ ما. حاول مرة أخرى.';

  @override
  String get merchantMediaTitle => 'الصور';

  @override
  String get merchantMediaLoading => 'جارٍ تحميل الصور';

  @override
  String get merchantMediaEmpty =>
      'لا توجد صور بعد. أضف صورة واحدة على الأقل قبل النشر.';

  @override
  String get merchantMediaReadOnly => 'ألغِ نشر المنتج لتتمكن من تغيير صوره.';

  @override
  String get merchantMediaAdd => 'إضافة صورة';

  @override
  String get merchantMediaReplace => 'استبدال';

  @override
  String get merchantMediaDelete => 'حذف';

  @override
  String get merchantMediaUpload => 'رفع';

  @override
  String get merchantMediaDiscard => 'تجاهل';

  @override
  String get merchantMediaCancelUpload => 'إلغاء الرفع';

  @override
  String get merchantMediaPendingTitle => 'الصورة المحددة (لم تُرفع بعد)';

  @override
  String get merchantMediaPendingReplaceTitle =>
      'الصورة البديلة المحددة (لم تُرفع بعد)';

  @override
  String get merchantMediaUploading => 'جارٍ رفع الصورة';

  @override
  String get merchantMediaReplacing => 'جارٍ استبدال الصورة';

  @override
  String get merchantMediaDeleting => 'جارٍ حذف الصورة';

  @override
  String get merchantMediaImageLabel => 'صورة المنتج';

  @override
  String get merchantMediaImageUnavailable => 'تعذّر تحميل هذه الصورة.';

  @override
  String get merchantMediaUploaded => 'تم رفع الصورة.';

  @override
  String get merchantMediaReplaced => 'تم استبدال الصورة.';

  @override
  String get merchantMediaDeleted => 'تم حذف الصورة.';

  @override
  String get merchantMediaDeleteConfirmTitle => 'حذف هذه الصورة؟';

  @override
  String get merchantMediaDeleteConfirmMessage =>
      'ستُزال الصورة من المنتج. لا يمكن التراجع عن ذلك.';

  @override
  String get merchantMediaIssueEmpty => 'الملف المحدد فارغ.';

  @override
  String get merchantMediaIssueTooLarge =>
      'حجم الصورة أكبر من 5 ميغابايت. اختر صورة أصغر.';

  @override
  String get merchantMediaIssueUnsupported =>
      'الصيغ المدعومة فقط: JPEG وPNG وWebP.';

  @override
  String get merchantMediaPickerUnavailable => 'تعذّر فتح منتقي الصور.';

  @override
  String get merchantMediaRecoveredNotice =>
      'أُعيد تشغيل التطبيق أثناء اختيارك للصورة، وتمت استعادتها. افتح المنتج لرفعها.';

  @override
  String get merchantMediaRecoveredOpen => 'فتح المنتج';

  @override
  String get merchantMediaRecoveryFailed =>
      'أُعيد تشغيل التطبيق أثناء اختيارك للصورة وتعذّرت استعادتها. اخترها مرة أخرى.';

  @override
  String get merchantMediaErrorValidation =>
      'طلب الصورة غير صالح. اختر الصورة مرة أخرى.';

  @override
  String get merchantMediaErrorInvalidImage =>
      'تعذّر على الخادم قراءة هذا الملف كصورة. اختر صورة أخرى.';

  @override
  String get merchantMediaErrorUnsupportedType =>
      'الخادم لا يقبل صيغة هذه الصورة. استخدم JPEG أو PNG أو WebP.';

  @override
  String get merchantMediaErrorTooLarge =>
      'رفض الخادم الصورة لأن حجمها أكبر من 5 ميغابايت.';

  @override
  String get merchantMediaErrorDimensions =>
      'عرض الصورة أو ارتفاعها أكبر من 4000 بكسل. اختر صورة أصغر.';

  @override
  String get merchantMediaErrorPublished =>
      'لا يمكن تغيير الصور أثناء نشر المنتج. ألغِ نشره أولاً. تم تحديث المنتج.';

  @override
  String get merchantMediaErrorIdempotency =>
      'يتعارض هذا الطلب مع طلب سابق. اختر الصورة مرة أخرى.';

  @override
  String get merchantMediaErrorStorage =>
      'تعذّر تخزين الصورة. لم يُحفظ شيء. حاول مرة أخرى.';

  @override
  String get merchantMediaErrorNotFound =>
      'هذه الصورة أو هذا المنتج لم يعد موجوداً. تم تحديث القائمة.';

  @override
  String get merchantMediaErrorNetwork =>
      'لا يوجد اتصال. تعذّر تأكيد التغيير. الصورة المحددة محفوظة؛ أعد المحاولة أو راجع القائمة أولاً.';

  @override
  String get merchantMediaErrorRateLimited =>
      'طلبات كثيرة. انتظر قليلاً ثم حاول مرة أخرى. الصورة المحددة محفوظة.';

  @override
  String get merchantMediaErrorUnauthorized =>
      'تعذّر التحقق من جلستك. سجّل الدخول مرة أخرى.';

  @override
  String get merchantMediaErrorInvalid =>
      'أرسل الخادم ردّاً لم نتمكن من قراءته. تم تحديث القائمة.';

  @override
  String get merchantMediaErrorCancelled =>
      'تم الإلغاء. جرى تحديث القائمة للتحقق مما حفظه الخادم. الصورة المحددة محفوظة.';

  @override
  String get merchantMediaErrorUnexpected => 'حدث خطأ ما. حاول مرة أخرى.';

  @override
  String get merchantProductPublishNeedsImage =>
      'أضف صورة واحدة على الأقل قبل النشر.';

  @override
  String get merchantBrandingTitle => 'هوية المتجر';

  @override
  String get merchantBrandingLoading => 'جارٍ تحميل الهوية';

  @override
  String get merchantBrandingNameLabel => 'اسم المتجر';

  @override
  String get merchantBrandingNameEmpty => 'أدخل اسم المتجر.';

  @override
  String merchantBrandingNameTooLong(int max) {
    return 'يجب ألا يزيد اسم المتجر على $max حرف.';
  }

  @override
  String get merchantBrandingPrimaryLabel => 'اللون الأساسي';

  @override
  String get merchantBrandingSecondaryLabel => 'اللون الثانوي (اختياري)';

  @override
  String get merchantBrandingColorHint => '#RRGGBB';

  @override
  String get merchantBrandingColorEmpty => 'أدخل اللون بصيغة #RRGGBB.';

  @override
  String get merchantBrandingColorInvalid =>
      'استخدم الصيغة #RRGGBB، مثل #1A73E8.';

  @override
  String merchantBrandingPickColor(String color) {
    return 'اختيار $color';
  }

  @override
  String get merchantBrandingClearSecondary => 'بدون لون ثانوي';

  @override
  String get merchantBrandingPreview => 'معاينة';

  @override
  String get merchantBrandingContrastGood => 'النص على هذا اللون سهل القراءة.';

  @override
  String get merchantBrandingContrastLow => 'قد يصعب قراءة النص على هذا اللون.';

  @override
  String get merchantBrandingNoRecord =>
      'لا توجد هوية لهذا المتجر بعد. املأ الحقول ثم احفظ.';

  @override
  String get merchantBrandingSave => 'حفظ';

  @override
  String get merchantBrandingSaving => 'جارٍ الحفظ';

  @override
  String get merchantBrandingSaved => 'تم حفظ الهوية.';

  @override
  String get merchantBrandingErrorValidation =>
      'رفض الخادم هذه القيم. راجعها وحاول مرة أخرى.';

  @override
  String get merchantBrandingErrorNetwork =>
      'لا يوجد اتصال. لم نتمكن من تأكيد الحفظ، أعد التحميل قبل المحاولة مرة أخرى. تم الاحتفاظ بما أدخلته.';

  @override
  String get merchantBrandingErrorRateLimited =>
      'طلبات كثيرة. انتظر قليلاً وحاول مرة أخرى. تم الاحتفاظ بما أدخلته.';

  @override
  String get merchantBrandingErrorUnauthorized =>
      'تعذر التحقق من جلستك. سجّل الدخول مرة أخرى.';

  @override
  String get merchantBrandingErrorInvalid =>
      'أرسل الخادم استجابة لم نتمكن من قراءتها. أعد التحميل للتحقق مما تم حفظه.';

  @override
  String get merchantBrandingErrorUnexpected =>
      'حدث خطأ ما. حاول مرة أخرى. تم الاحتفاظ بما أدخلته.';

  @override
  String get merchantBrandingReload => 'إعادة التحميل';

  @override
  String get merchantContactTitle => 'بيانات التواصل';

  @override
  String get merchantContactLoading => 'جارٍ تحميل بيانات التواصل';

  @override
  String get merchantContactPhoneLabel => 'الهاتف';

  @override
  String get merchantContactWhatsappLabel => 'واتساب';

  @override
  String get merchantContactEmailLabel => 'البريد الإلكتروني';

  @override
  String get merchantContactPhoneInvalid =>
      'استخدم من 8 إلى 15 رقمًا مع علامة + اختيارية في البداية، بدون مسافات أو شرطات.';

  @override
  String get merchantContactEmailInvalid =>
      'أدخل عنوان بريد إلكتروني واحدًا، مثل name@example.com.';

  @override
  String merchantContactEmailTooLong(int max) {
    return 'يمكن أن يتكون البريد الإلكتروني من $max حرفًا على الأكثر.';
  }

  @override
  String get merchantContactClearPhone => 'إزالة الهاتف';

  @override
  String get merchantContactClearWhatsapp => 'إزالة واتساب';

  @override
  String get merchantContactClearEmail => 'إزالة البريد الإلكتروني';

  @override
  String get merchantContactNoRecord =>
      'لا توجد بيانات تواصل لهذا المتجر بعد. املأ أيًا من الحقول واحفظ.';

  @override
  String get merchantContactSave => 'حفظ';

  @override
  String get merchantContactSaving => 'جارٍ الحفظ';

  @override
  String get merchantContactSaved => 'تم حفظ بيانات التواصل.';

  @override
  String get merchantContactErrorValidation =>
      'رفض الخادم هذه القيم. راجعها وحاول مرة أخرى.';

  @override
  String get merchantContactErrorNetwork =>
      'لا يوجد اتصال. لم نتمكن من تأكيد الحفظ، لذا أعد التحميل قبل المحاولة مرة أخرى. تم الاحتفاظ بما أدخلته.';

  @override
  String get merchantContactErrorRateLimited =>
      'طلبات كثيرة جدًا. انتظر قليلًا وحاول مرة أخرى. تم الاحتفاظ بما أدخلته.';

  @override
  String get merchantContactErrorUnauthorized =>
      'تعذر التحقق من جلستك. سجّل الدخول مرة أخرى.';

  @override
  String get merchantContactErrorInvalid =>
      'أرسل الخادم ردًا لم نتمكن من قراءته. أعد التحميل لمعرفة ما تم حفظه.';

  @override
  String get merchantContactErrorUnexpected =>
      'حدث خطأ ما. حاول مرة أخرى. تم الاحتفاظ بما أدخلته.';

  @override
  String get merchantContactReload => 'إعادة التحميل';

  @override
  String get merchantMediaErrorBrandingRequired =>
      'احفظ هوية المتجر أولاً، ثم أضف الشعار.';

  @override
  String get merchantLogoTitle => 'شعار المتجر';

  @override
  String get merchantLogoNeedsBranding =>
      'احفظ هوية المتجر أدناه أولاً، ثم يمكنك إضافة الشعار.';

  @override
  String get merchantLogoEmpty => 'لا يوجد شعار بعد.';

  @override
  String get merchantLogoPendingTitle => 'شعار جديد (لم يُرفع بعد)';

  @override
  String get merchantLogoPendingReplaceTitle => 'شعار بديل (لم يُرفع بعد)';

  @override
  String get merchantLogoAdd => 'إضافة شعار';

  @override
  String get merchantLogoReplace => 'استبدال الشعار';

  @override
  String get merchantLogoUpload => 'رفع الشعار';

  @override
  String get merchantLogoUploading => 'جارٍ رفع الشعار...';

  @override
  String get merchantLogoRemoving => 'جارٍ إزالة الشعار...';

  @override
  String get merchantLogoRemove => 'إزالة الشعار';

  @override
  String get merchantLogoRemoveConfirmTitle => 'إزالة الشعار؟';

  @override
  String get merchantLogoRemoveConfirmMessage =>
      'سيبقى المتجر بلا شعار حتى ترفع شعاراً جديداً.';

  @override
  String get merchantLogoUploaded => 'تم رفع الشعار.';

  @override
  String get merchantLogoRemoved => 'تمت إزالة الشعار.';

  @override
  String get merchantLogoImageLabel => 'شعار المتجر الحالي';

  @override
  String get adminLoginTitle => 'تسجيل دخول المشرف العام';

  @override
  String get adminLoginHint =>
      'سجّل الدخول بالحساب المسؤول عن تشغيل هذا النظام.';

  @override
  String get adminLoginNotAdmin => 'هذا الحساب ليس مشرفًا عامًا.';

  @override
  String get adminCancel => 'إلغاء';

  @override
  String get adminAccessDeniedTitle => 'تم رفض الوصول';

  @override
  String get adminAccessDeniedMessage =>
      'هذا الحساب لا يستطيع فتح منطقة الإدارة.';

  @override
  String get adminStepUpTitle => 'أكّد كلمة المرور';

  @override
  String get adminStepUpHint =>
      'تغيير متجر أو عضوية يحتاج كلمة المرور مرة أخرى.';

  @override
  String get adminStepUpPassword => 'كلمة المرور';

  @override
  String get adminStepUpPasswordRequired => 'أدخل كلمة المرور';

  @override
  String get adminStepUpSubmit => 'تأكيد';

  @override
  String get adminErrorUnauthenticated => 'انتهت جلستك. سجّل الدخول مرة أخرى.';

  @override
  String get adminErrorForbidden => 'هذا الحساب غير مسموح له بعمليات الإدارة.';

  @override
  String get adminErrorStepUp => 'أكّد كلمة المرور ثم حاول مرة أخرى.';

  @override
  String get adminErrorNotFound => 'لم يعد هذا السجل موجودًا.';

  @override
  String get adminErrorValidation => 'راجع القيم التي أدخلتها.';

  @override
  String get adminErrorConflict => 'هذا السجل موجود بالفعل.';

  @override
  String get adminErrorInvalidState => 'لا يمكن تغيير حالة هذا السجل الآن.';

  @override
  String get adminErrorUnavailable => 'قاعدة بيانات الإدارة غير متاحة الآن.';

  @override
  String get adminErrorNetwork => 'لا يوجد اتصال. لم يتم تأكيد أي شيء.';

  @override
  String get adminErrorRateLimited =>
      'طلبات كثيرة. انتظر قليلًا ثم حاول مرة أخرى.';

  @override
  String get adminErrorInvalidData => 'لم يتم فهم رد الخادم.';

  @override
  String get adminErrorUnexpected => 'حدث خطأ. حاول مرة أخرى.';

  @override
  String get adminTenantsTitle => 'المتاجر';

  @override
  String get adminTenantsEmpty => 'لا توجد متاجر بعد.';

  @override
  String get adminTenantActive => 'نشط';

  @override
  String get adminTenantSuspended => 'موقوف';

  @override
  String get adminSuspend => 'إيقاف';

  @override
  String get adminReactivate => 'إعادة التفعيل';

  @override
  String get adminCreateTenantTitle => 'متجر جديد';

  @override
  String get adminAuditTitle => 'سجل التدقيق';

  @override
  String get adminStatusTitle => 'حالة النظام';

  @override
  String get adminMembershipsTitle => 'العضويات';

  @override
  String get adminTenantStatusChanged => 'تم تحديث المتجر.';

  @override
  String get adminLoadMore => 'تحميل المزيد';

  @override
  String get adminCreateTenantHint =>
      'الرمز هو رمز المتجر العام. لا يمكن تغييره لاحقًا.';

  @override
  String get adminCreateTenantCode => 'رمز المتجر';

  @override
  String get adminCreateTenantName => 'اسم المتجر';

  @override
  String get adminCreateTenantCodeRequired => 'أدخل رمز المتجر';

  @override
  String get adminCreateTenantNameRequired => 'أدخل اسم المتجر';

  @override
  String get adminCreateTenantDone => 'تم إنشاء المتجر.';

  @override
  String get adminStatusDatabase => 'قاعدة البيانات';

  @override
  String get adminStatusCanary => 'فحص أمان الصفوف';

  @override
  String get adminStatusMail => 'إرسال البريد';

  @override
  String get adminStatusUp => 'تعمل';

  @override
  String get adminStatusDown => 'متوقفة';

  @override
  String get adminStatusCanaryOk => 'ناجح';

  @override
  String get adminStatusCanaryFailed => 'فاشل';

  @override
  String get adminStatusCanaryUnknown => 'غير معروف';

  @override
  String get adminStatusMailOk => 'تعمل';

  @override
  String get adminStatusMailDegraded => 'متدهورة';

  @override
  String get adminRefresh => 'تحديث';

  @override
  String get adminMembershipUserId => 'معرّف المستخدم';

  @override
  String get adminMembershipUserIdRequired => 'أدخل معرّف المستخدم';

  @override
  String get adminMembershipUserIdInvalid => 'معرّف المستخدم يجب أن يكون UUID';

  @override
  String get adminMembershipGrant => 'منح وصول التاجر';

  @override
  String get adminMembershipRevoke => 'سحب وصول التاجر';

  @override
  String get adminMembershipGranted => 'تم منح العضوية.';

  @override
  String get adminMembershipRevoked => 'تم سحب العضوية.';

  @override
  String get adminAuditOutcome => 'النتيجة';

  @override
  String get adminAuditAll => 'الكل';

  @override
  String get adminAuditAllowed => 'مسموح';

  @override
  String get adminAuditRejected => 'مرفوض';

  @override
  String get adminAuditFailed => 'فاشل';

  @override
  String get adminAuditEmpty => 'لا توجد سجلات مطابقة.';

  @override
  String get adminAuditActor => 'المنفّذ';

  @override
  String get adminOpenArea => 'الإدارة';

  @override
  String get profileTitle => 'الملف الشخصي';

  @override
  String get profileLoading => 'جارٍ تحميل ملفك الشخصي...';

  @override
  String get profileRetry => 'إعادة المحاولة';

  @override
  String get profileEmailLabel => 'البريد الإلكتروني';

  @override
  String get profileNameLabel => 'الاسم الظاهر';

  @override
  String get profileSave => 'حفظ';

  @override
  String get profileClearName => 'مسح الاسم';

  @override
  String get profileSaved => 'تم الحفظ.';

  @override
  String get profileLanguageLabel => 'لغة التطبيق';

  @override
  String get profileLanguageEnglish => 'الإنجليزية';

  @override
  String get profileLanguageArabic => 'العربية';

  @override
  String get profileErrorAuth => 'انتهت الجلسة. سجّل الدخول من جديد.';

  @override
  String get profileErrorValidation => 'اكتب اسمًا لا يزيد على ٨٠ حرفًا.';

  @override
  String get profileErrorNetwork =>
      'تعذّر الوصول إلى الخادم. تحقّق من الاتصال وحاول مرة أخرى.';

  @override
  String get profileErrorRateLimited =>
      'محاولات كثيرة. انتظر قليلًا ثم حاول مرة أخرى.';

  @override
  String get profileErrorUnexpected => 'حدث خطأ غير متوقع. حاول مرة أخرى.';
}
