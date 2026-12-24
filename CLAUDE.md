# قواعد مشروع توريد (tawrid_app)

## القاعدة الذهبية: التقيد بنظام التصميم — لا مكونات جديدة إلا للضرورة

مصدر الحقيقة للتصميم هو ملف Figma «توريد | TAWREED» (fileKey: `WCqmsZnJzP07waVsNSgsZk`)
ومكتبة المكونات المنفذة منه في هذا المشروع. **قبل بناء أي واجهة:**

1. **ابحث أولاً في `lib/shared/ui/ui.dart`** — غالباً المكوّن موجود:
   - ذرّات: `AppIcon` · `AppButton` · `AppTextField` · `StatusBadge` · `BonusBadge` ·
     `AppFilterChip` · `QuantityStepper` · `AppCheckbox`
   - مركّبات: `AppSearchBar` · `AppCard` · `AppSectionHeader` · `SummaryCounter` ·
     `SeeAllLink`
   - بطاقات: `OfferCard` · `OrderCard` · `OfferItemRow` (عرض/تحرير/اختيار) ·
     `WarehouseOfferCard` · `TenderCard` (طلب تسعير)
   - الرئيسية: `StatusHeroCard` (بطاقة الحالة) · `SectionTile` · `SectionGrid`
   - اختيار المناطق: `GovernorateRow` · `CityRow`
   - هيكل: `WelcomeTopBar` · `InnerTopBar` · `AppDrawer` (درج التنقّل —
     وخانته `preferences` تحمل `ThemeModeToggle`: مبدّل المظهر، الوضع
     الافتراضي «النظام») · `DrawerMenuButton`
   - حالات: `UiLoading` · `UiEmpty` · `UiError` (تميّز الشبكة من الخادم من
     الطلب المرفوض — مرّر `UiError.of(exception)` لا نصّاً) · `AppSnackbar` ·
     `OfferCardSkeleton` · هياكل: `AppListSkeleton` · `AppDetailSkeleton`
2. **لا تخترع مكوناً جديداً** إذا أمكن تركيب الشاشة من الموجود — ولو تطلب ذلك
   تمرير بارامترات إضافية لمكوّن قائم فهذا أفضل من مكوّن جديد.
3. **عند الضرورة القصوى فقط**: اسحب مواصفات المكوّن من Figma (get_design_context)،
   ابنه في `lib/shared/ui/`، صدّره من `ui.dart`، وأضف عينة له في معرض
   `/dev/gallery` (`lib/features/dev_gallery/design_gallery_page.dart`).

## الألوان والخطوط والمقاسات — من الثيم فقط

- **ممنوع** أي `Color(0x...)` أو حجم خط صلب في الشاشات.
- الألوان: `context.colors` (ColorScheme) و`context.tokens` (TawridTokens —
  أسطح الحالات والذهبي وأسطح العلامة والظلال `cardShadow`/`navShadow`).
- **الأسطح الخضراء** (الشريط العلوي للرئيسية وبطاقة الحالة) تقرأ من
  `tokens.headerSurface` / `headerElevated` ونصُّها `onHeader` / `onHeaderMuted`
  وحدودها `onHeaderOutline` وتعبئتها `onHeaderFill` — **لا `cs.primary`**: هذا
  الأخير يصير في الوضع الداكن تيلاً فاتحاً لا يصلح شريطاً بعرض الشاشة.
- النصوص: `context.text` (Cairo بتدرّج Figma) +
  `context.priceStyle` / `context.priceBrandStyle` لطراز «سعر وأرقام».
- **ممنوع `FontWeight.*` في الشاشات** — الوزن من الثيم حصراً، كالألوان.
  العريض (w700) محجوز للثيم وحده: عناوين الأقسام والشاشات والأسعار.
  الاستثناء الوحيد تمييزُ حالةٍ يقرؤها المستخدم (غير مقروء، خطوة جارية،
  مقطع نشط) وسقفه `w600`. وما دون ذلك يُميَّز باللون أو السطح أو الحجم.
  (`pw.FontWeight` في توليد PDF خارج القاعدة — ورقٌ لا شاشة.)
- المسافات: `AppSpacing` (xs 4 · sm 8 · md 12 · lg 16 · xl 20 · x2l 24 · x3l 32،
  هامش الصفحة `AppSpacing.page` = 20). الزوايا: `AppRadius` (sm 8 · md 12 · lg 16 · full).
- الأيقونات: `AppIcon(AppIcons.xxx)` حصراً (SVG من Figma في `assets/icons/`) —
  لا `Icons.*` من Material في الواجهات الجديدة.

## اصطلاحات RTL (مثبتة من لقطات Figma)

- التطبيق RTL بالكامل؛ «بداية القراءة» = اليمين.
- الشارات (نقطة الحالة/هدية البونص/إغلاق الشريحة): الأيقونة في بداية القراءة (يمين النص).
- أزرار الإجراء داخل البطاقات (مثل «إضافة للطلبية +»): الأيقونة في نهاية القراءة (يسار النص).
- روابط التفاصيل: شيفرون `chevronForwardRtl` يسار النص.

## عام

- كل مكوّن يجب أن يعمل في الوضعين الفاتح والداكن (اقرأ من الثيم، لا قيم صلبة).
- المصطلح المعتمد حالياً في Figma: «طلب تسعير» بدل «مناقصة».
- بعد أي تعديل: `flutter analyze` نظيف **و**`flutter test` كامل قبل
  الاعتبار منجزاً. القواعد أعلاه (الأيقونات والألوان والأوزان والأحجام
  والشريط العلوي) يحرسها `test/design_system_guard_test.dart` — يسقط عند
  أوّل خرق، ويُقرأ منه الاستثناء وسببه.
