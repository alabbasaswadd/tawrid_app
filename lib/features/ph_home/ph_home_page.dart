import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:tawrid_app/app/feature_flags.dart';
import 'package:tawrid_app/app/router/routes.dart';
import 'package:tawrid_app/app/theme/app_spacing.dart';
import 'package:tawrid_app/app/theme/app_tokens_ext.dart';
import 'package:tawrid_app/core/cart/cart_controller.dart';
import 'package:tawrid_app/models/enums.dart';
import 'package:tawrid_app/models/sales_offer_models.dart';
import 'package:tawrid_app/models/supply_order_models.dart';
import 'package:tawrid_app/repositories/notification_repository.dart';
import 'package:tawrid_app/repositories/pharmacy_profile_repository.dart';
import 'package:tawrid_app/repositories/sales_offer_repository.dart';
import 'package:tawrid_app/repositories/supply_order_repository.dart';
import 'package:tawrid_app/shared/ui/ui.dart';
import 'package:tawrid_app/shared/widgets/offer_summary_card.dart';

// الحالات الجارية: من بانتظار الموافقة إلى جاري الشحن (لا مكتملة ولا ملغاة).
const _activeStatuses = {
  SupplyOrderStatus.pending,
  SupplyOrderStatus.confirmed,
  SupplyOrderStatus.processing,
  SupplyOrderStatus.shipped,
};

// الرئيسية (الصيدلي).
//
// مرتَّبة بحسب ما يفعله الصيدلي لا بحسب ما يملكه التطبيق من شاشات:
//   ١ ابحث عن دواء        — شريط بحث يفتح البحث المقارن بالنصّ أو بالباركود
//   ٢ ما الذي ينتظرك الآن — شريط تنبيه واحد: سلّة لم تُتمَّ، أو طلب قيد التوصيل
//   ٣ ابدأ عملاً جديداً    — إجراء رئيسي واحد بارز، ثم إجراءان ثانويان
//   ٤ صيدلي إلى صيدلي والتقارير — ميزات ثانوية أسفل الصفحة
//
// الطلبيات الجارية لها تبويبها المستقل، فلا تُكرَّر هنا. تبقى قائمتها
// محمَّلة لغرض واحد: شريط «طلبك قيد التوصيل». الشاشة تُرسَم فوراً ولا
// تنتظر تلك الشبكة.
class PhHomePage extends ConsumerStatefulWidget {
  const PhHomePage({super.key});

  @override
  ConsumerState<PhHomePage> createState() => _PhHomePageState();
}

class _PhHomePageState extends ConsumerState<PhHomePage> {
  List<SupplyOrderSummary> _activeOrders = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  // ── عروض المستودعات في الرئيسية ──────────────────────────────────────
  // عيّنةٌ لا قائمةٌ كاملة: الرئيسية نافذةٌ على السوق لا شاشةُ تصفّحه،
  // و«عرض الكل» يفتح الشاشة المخصّصة.
  static const int _homeOffersCount = 10;

  List<SalesOfferSummary>? _offers;
  bool _offersLoading = true;

  /// يُجلب أكثر من المعروض ثم يُخلَط ويُقتطع: الجلب بالحدّ نفسه يعيد أحدث
  /// عشرةٍ ثابتة في كل فتح، فلا يرى الصيدليّ إلا ما رآه أمس.
  Future<void> _loadOffers() async {
    if (mounted) setState(() => _offersLoading = true);
    try {
      final list = await ref
          .read(salesOfferRepositoryProvider)
          .getAvailableOffers(limit: _homeOffersCount * 3);
      if (!mounted) return;
      final shuffled = [...list]..shuffle();
      setState(() {
        _offers = shuffled.take(_homeOffersCount).toList();
        _offersLoading = false;
      });
    } catch (_) {
      // القسم زينةٌ مفيدة لا عمود الشاشة: فشل قراءته يُخفيه ولا يُسقط
      // الرئيسية. الخطأ نفسه يظهر في تبويب العروض حيث يَهُمّ.
      if (!mounted) return;
      setState(() {
        _offers = const [];
        _offersLoading = false;
      });
    }
  }

  Future<void> _load() async {
    // القائمتان مستقلّتان: فشل إحداهما لا يُسقط الأخرى.
    unawaited(_loadOffers());
    try {
      final orders = await ref
          .read(supplyOrderRepositoryProvider)
          .getMyOrders(limit: 100);
      if (!mounted) return;
      setState(() {
        _activeOrders = orders
            .where((o) => _activeStatuses.contains(o.status))
            .toList();
      });
    } catch (_) {
      // شريط «قيد التوصيل» زينةٌ مفيدة لا عمود الشاشة: فشل قراءته يُخفيه
      // ولا يُسقط الرئيسية. الخطأ نفسه يظهر في تبويب الطلبيات حيث يَهُمّ.
      if (mounted) setState(() => _activeOrders = const []);
    }
  }

  static String _greeting() {
    final h = DateTime.now().hour;
    if (h < 12) return 'صباح الخير،';
    if (h < 17) return 'طاب يومك،';
    return 'مساء الخير،';
  }

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(pharmacyMeProvider);
    final unread = ref.watch(phUnreadCountProvider).value ?? 0;

    return Scaffold(
      appBar: WelcomeTopBar(
        greeting: _greeting(),
        name: me.value?.pharmacyName ?? 'صيدليتي',
        hasUnread: unread > 0,
        onNotificationsTap: () => context.push(TRoutes.phNotifications),
        actions: [
          CartButton(
            count: ref.watch(cartCountProvider),
            onTap: () => context.push(TRoutes.phCart),
          ),
        ],
      ),
      body: RefreshIndicator(onRefresh: _load, child: _buildBody()),
    );
  }

  Widget _buildBody() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.page,
        AppSpacing.md,
        AppSpacing.page,
        AppSpacing.x3l,
      ),
      children: [
        // ١ — ما الذي ينتظرك: تنبيه واحد لا أكثر، وإلا صار ضجيجاً.
        ..._alertStrip(),

        const SizedBox(height: AppSpacing.xl),

        // ٢ — بانر الإعلانات المُدارة من إدارة المنصّة.
        const _AdsBanner(),

        const SizedBox(height: AppSpacing.xl),

        // ٣ — ابدأ عملاً جديداً. الكتالوجان صنوان يُقارَن أحدهما بالآخر
        // («أيّهما يُشترى منه وأيّهما مرجع؟»)، فصفٌّ واحد يضعهما أمام
        // العين معاً ويختصر طول الصفحة. وكلٌّ يحمل سطر شرحٍ وسطرَ فعلٍ
        // بشيفرون، فلا تُقرأ البلاطة لوحةَ عنوانٍ بل زرّاً يُضغط.
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: _ActionTile(
                  icon: AppIcons.warehouse,
                  label: 'كاتالوج المستودعات',
                  subtitle: 'ما تعرضه مستودعات منطقتك وعروض البونص',
                  action: 'تصفّح واشترِ',
                  compact: true,
                  onTap: () => context.push(TRoutes.phWarehouseCatalog),
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: _ActionTile(
                  icon: AppIcons.search,
                  label: 'بحث الأسعار',
                  subtitle: 'قارن سعر الدواء عبر المستودعات',
                  action: 'قارن واشترِ',
                  compact: true,
                  onTap: () => context.push(TRoutes.phPriceSearch),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        // «طلبية جديدة» وحدها في سطرها: هي الإجراء البارز (primary)، ولو
        // قاسمت الصفَّ غيرَها لصارت نظيرةً لما هي أهمّ منه.
        _ActionTile(
          icon: AppIcons.package,
          label: 'طلبية جديدة',
          subtitle: 'ابحث عن دواء، قارن أسعار المستودعات، وأضفه إلى السلّة',
          primary: true,
          onTap: () => context.push(TRoutes.phPriceSearch),
        ),

        // بلاطة «طلب تسعير» — مخفيّة بمفتاح الميزة، والمسار والشاشات
        // باقية كما هي (تُفتح من الإشعارات).
        if (FeatureFlags.tenders) ...[
          const SizedBox(height: AppSpacing.md),
          _ActionTile(
            icon: AppIcons.fileText,
            label: 'طلب تسعير',
            subtitle: 'اطلب أسعاراً من عدّة مستودعات دفعةً واحدة، ثمّ قارِن',
            onTap: () => context.push(TRoutes.phCreateTender),
          ),
        ],

        const SizedBox(height: AppSpacing.x2l),

        // ٤ — نافذةٌ على السوق: عيّنةٌ من عروض المستودعات المتاحة، تتبدّل
        // مع كل فتح. مدخلٌ بالنظر لا بالبحث — الصيدليّ الذي لا يعرف ماذا
        // يطلب يجد هنا ما يذكّره.
        ..._offersSection(),

        // بانر «صيدلي إلى صيدلي» حُذف من الرئيسية: شرحُه فقرةٌ كاملة فوق
        // زرٍّ واحد، والمدخل نفسه حاضرٌ في الدرج تحت «إعلانات الصيادلة».
        if (FeatureFlags.purchaseReports)
          _ActionTile(
            icon: AppIcons.clipboardList,
            label: 'تقرير مشترياتي',
            subtitle: 'ماذا اشتريت ومن أيّ مستودع، وكم أنفقت خلال مدّة تختارها',
            onTap: () => context.push(TRoutes.phReports),
          ),
      ],
    );
  }

  /// قسم عروض المستودعات — يغيب كلّه حين لا عرض: عنوانٌ فوق فراغٍ يُقرأ
  /// عطلاً، وترك القسم بلا محتوى أسوأ من ألّا يكون.
  List<Widget> _offersSection() {
    if (_offersLoading) {
      return [
        AppSectionHeader(title: 'من المستودعات'),
        const SizedBox(height: AppSpacing.sm),
        const AppListSkeleton(
          variant: SkeletonVariant.card,
          count: 2,
          shrinkWrap: true,
        ),
        const SizedBox(height: AppSpacing.x2l),
      ];
    }

    final offers = _offers ?? const <SalesOfferSummary>[];
    if (offers.isEmpty) return const [];

    return [
      AppSectionHeader(
        title: 'من المستودعات',
        trailing: _SeeAllLink(onTap: () => context.push(TRoutes.phOffers)),
      ),
      const SizedBox(height: AppSpacing.sm),
      for (final offer in offers)
        Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.md),
          child: OfferSummaryCard(
            offer: offer,
            onDetails: () => context.push(TRoutes.phOfferDetail(offer.id)),
          ),
        ),
      const SizedBox(height: AppSpacing.md),
    ];
  }

  /// تنبيه واحد: طلبٌ قيد التوصيل — ما ينتظره الصيدليّ منّا. السلّة لا
  /// تنبيه لها: زرّها في الشريط العلوي يحمل عددها، فالشريط كان تكراراً.
  List<Widget> _alertStrip() {
    final shipping = _activeOrders
        .where((o) => o.status == SupplyOrderStatus.shipped)
        .firstOrNull;
    if (shipping != null) {
      return [
        const SizedBox(height: AppSpacing.md),
        _AlertStrip(
          icon: AppIcons.truck,
          title: 'طلبك ${shipping.orderNumber} قيد التوصيل',
          subtitle: 'اضغط لتتبّع مراحل التسليم',
          tone: _AlertTone.info,
          onTap: () => context.push(TRoutes.phOrderDetail(shipping.id)),
        ),
      ];
    }

    return const [];
  }
}

// ── شريط التنبيه ─────────────────────────────────────────────────────────
enum _AlertTone { brand, info }

// سطر واحد يقول «هذا ما ينتظرك»: أيقونة في بداية القراءة، عنوان وسطر
// إرشاد، وشيفرون في نهايتها.
class _AlertStrip extends StatelessWidget {
  const _AlertStrip({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.tone,
    required this.onTap,
  });

  final AppIcons icon;
  final String title;
  final String subtitle;
  final _AlertTone tone;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = context.colors;
    final tk = context.tokens;

    final (Color surface, Color accent) = switch (tone) {
      _AlertTone.brand => (tk.brandSurface, cs.primary),
      _AlertTone.info => (tk.successSurface, tk.success),
    };

    return Material(
      color: surface,
      borderRadius: BorderRadius.circular(AppRadius.md),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.md),
        child: Ink(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.md),
            border: Border.all(color: accent.withValues(alpha: 0.2)),
          ),
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: 10,
          ),
          child: Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: Center(child: AppIcon(icon, size: 18, color: accent)),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      style: context.text.titleSmall?.copyWith(color: accent),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      subtitle,
                      style: context.text.labelSmall?.copyWith(color: tk.hint),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              AppIcon(AppIcons.chevronForwardRtl, size: 16, color: accent),
            ],
          ),
        ),
      ),
    );
  }
}

// ── بلاطة إجراء ──────────────────────────────────────────────────────────
// نمطان من مكوّن واحد: [primary] إجراء الشاشة الرئيسي — بعرض كامل وبلون
// العلامة وشيفرون؛ والعادي بلاطة هادئة تُصفّ جنب أختها.
class _ActionTile extends StatelessWidget {
  const _ActionTile({
    required this.icon,
    required this.label,
    required this.onTap,
    this.subtitle,
    this.action,
    this.primary = false,
    this.compact = false,
  });

  final AppIcons icon;
  final String label;
  final String? subtitle;

  /// سطر الفعل أسفل البلاطة («تصفّح واشترِ») بشيفرون — يقول ما يحدث عند
  /// الضغط، فتُقرأ البلاطة زرّاً لا بطاقةَ عنوان.
  final String? action;

  final bool primary;

  /// وضعٌ رأسيّ ضيّق: بلاطتان في صفٍّ واحد بدل بلاطةٍ بعرض الصفحة.
  final bool compact;

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = context.colors;
    final tk = context.tokens;

    final fg = primary ? cs.onPrimary : cs.onSurface;
    final iconBg = primary ? cs.onPrimary.withValues(alpha: 0.16) : cs.primary;
    final iconFg = primary ? cs.onPrimary : cs.onPrimary;

    if (compact) return _buildCompact(context, cs, tk, fg, iconBg, iconFg);

    return Material(
      color: primary ? cs.primary : cs.surface,
      borderRadius: BorderRadius.circular(AppRadius.md),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.md),
        child: Ink(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.md),
            border: Border.all(color: primary ? cs.primary : cs.outline),
            boxShadow: tk.cardShadow,
          ),
          padding: EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: primary ? 14 : AppSpacing.md,
          ),
          child: Row(
            children: [
              Container(
                width: primary ? 40 : 32,
                height: primary ? 40 : 32,
                decoration: BoxDecoration(
                  color: iconBg,
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                ),
                child: Center(
                  child: AppIcon(icon, size: primary ? 20 : 16, color: iconFg),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      label,
                      style:
                          (primary
                                  ? context.text.titleMedium
                                  : context.text.titleSmall)
                              ?.copyWith(color: fg),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        subtitle!,
                        style: context.text.labelSmall?.copyWith(
                          color: primary ? fg.withValues(alpha: 0.78) : tk.hint,
                          height: 1.35,
                        ),
                        maxLines: 2,
                      ),
                    ],
                  ],
                ),
              ),
              if (primary) ...[
                const SizedBox(width: AppSpacing.sm),
                AppIcon(AppIcons.chevronForwardRtl, size: 16, color: fg),
              ],
            ],
          ),
        ),
      ),
    );
  }

  // الوضع المضغوط: الأيقونة فوق، ثم الاسم، ثم الشرح، وسطر الفعل في قاع
  // البلاطة — موضعٌ واحد في البلاطتين مهما اختلف طول الشرح.
  Widget _buildCompact(
    BuildContext context,
    ColorScheme cs,
    TawridTokens tk,
    Color fg,
    Color iconBg,
    Color iconFg,
  ) {
    return Material(
      color: cs.surface,
      borderRadius: BorderRadius.circular(AppRadius.md),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.md),
        child: Ink(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.md),
            border: Border.all(color: cs.outline),
          ),
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: iconBg,
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                ),
                child: Center(child: AppIcon(icon, size: 18, color: iconFg)),
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                label,
                style: context.text.titleSmall?.copyWith(color: fg),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              if (subtitle != null) ...[
                const SizedBox(height: 2),
                Text(
                  subtitle!,
                  style: context.text.labelSmall?.copyWith(
                    color: tk.hint,
                    height: 1.35,
                  ),
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
              // يدفع سطر الفعل إلى القاع فتستوي البلاطتان ارتفاعاً.
              const Spacer(),
              const SizedBox(height: AppSpacing.sm),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      action ?? 'افتح',
                      style:
                          context.text.labelMedium?.copyWith(color: cs.primary),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  AppIcon(
                    AppIcons.chevronForwardRtl,
                    size: 14,
                    color: cs.primary,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// رابط «عرض الكل» — نصّ بلون العلامة وشيفرون في نهاية القراءة.
class _SeeAllLink extends StatelessWidget {
  const _SeeAllLink({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = context.colors;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadius.sm),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.xs,
          vertical: 2,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'عرض الكل',
              style: context.text.labelMedium?.copyWith(color: cs.primary),
            ),
            const SizedBox(width: 2),
            AppIcon(AppIcons.chevronForwardRtl, size: 14, color: cs.primary),
          ],
        ),
      ),
    );
  }
}

// ── بانر الإعلانات ────────────────────────────────────────────────────────
class _AdsBanner extends StatefulWidget {
  const _AdsBanner();

  @override
  State<_AdsBanner> createState() => _AdsBannerState();
}

class _AdsBannerState extends State<_AdsBanner> {
  static const _demos = [
    _AdData(
      title: 'خصم 15% على أدوية القلب والضغط',
      subtitle: 'مستودع الشفاء — ساري حتى نهاية الشهر',
      icon: AppIcons.tag,
    ),
    _AdData(
      title: 'بونص 1+1 على المضادات الحيوية',
      subtitle: 'مستودع النور الطبي — اطّلع على الشروط',
      icon: AppIcons.gift,
    ),
    _AdData(
      title: 'الكتالوج الجديد متاح الآن',
      subtitle: 'تحقّق من تحديثات أسعار الأدوية المزمنة',
      icon: AppIcons.fileText,
    ),
  ];

  /// مهلة بقاء الإعلان الواحد — طويلة بما يكفي لقراءة سطرين، وقصيرة بما
  /// يكفي لئلّا يبقى إعلانٌ واحد هو كلّ ما يراه من لا يسحب البانر.
  static const _rotateEvery = Duration(seconds: 5);

  late final PageController _pageCtrl;
  Timer? _rotateTimer;
  int _page = 0;

  @override
  void initState() {
    super.initState();
    _pageCtrl = PageController();
    _startRotation();
  }

  @override
  void dispose() {
    _rotateTimer?.cancel();
    _pageCtrl.dispose();
    super.dispose();
  }

  void _startRotation() {
    _rotateTimer?.cancel();
    if (_demos.length < 2) return;
    _rotateTimer = Timer.periodic(_rotateEvery, (_) {
      // hasClients: البانر قد يكون خارج الشجرة (تبويب آخر) والمؤقّت حيّ.
      if (!mounted || !_pageCtrl.hasClients) return;
      _pageCtrl.animateToPage(
        (_page + 1) % _demos.length,
        duration: const Duration(milliseconds: 450),
        curve: Curves.easeInOut,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        SizedBox(
          height: 130,
          // السحب اليدوي يُعيد تشغيل المؤقّت من الصفر: مَن تصفّح بنفسه
          // لا يصحّ أن يُقفَز به بعد جزء من ثانية لأن دورة قديمة حان وقتها.
          child: NotificationListener<ScrollStartNotification>(
            onNotification: (n) {
              if (n.dragDetails != null) _startRotation();
              return false;
            },
            child: PageView.builder(
              controller: _pageCtrl,
              itemCount: _demos.length,
              onPageChanged: (i) => setState(() => _page = i),
              itemBuilder: (_, i) => _AdCard(data: _demos[i]),
            ),
          ),
        ),
        // نقاط المؤشر داخل البانر في أسفل اليمين
        PositionedDirectional(
          bottom: 10,
          start: AppSpacing.lg,
          child: Row(
            children: List.generate(_demos.length, (i) {
              final active = i == _page;
              return AnimatedContainer(
                duration: const Duration(milliseconds: 280),
                margin: const EdgeInsets.only(left: 4),
                width: active ? 18 : 5,
                height: 5,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: active ? 0.95 : 0.4),
                  borderRadius: BorderRadius.circular(3),
                ),
              );
            }),
          ),
        ),
      ],
    );
  }
}

class _AdData {
  const _AdData({
    required this.title,
    required this.subtitle,
    required this.icon,
  });

  final String title;
  final String subtitle;
  final AppIcons icon;
}

class _AdCard extends StatelessWidget {
  const _AdCard({required this.data});

  final _AdData data;

  @override
  Widget build(BuildContext context) {
    final cs = context.colors;
    final darker = Color.lerp(cs.primary, Colors.black, 0.22)!;

    return ClipRRect(
      borderRadius: BorderRadius.circular(AppRadius.lg),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () {},
          child: Ink(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [cs.primary, darker],
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
              ),
            ),
            child: Stack(
              children: [
                // دائرة زخرفية كبيرة أسفل اليسار
                PositionedDirectional(
                  bottom: -28,
                  end: -18,
                  child: Container(
                    width: 110,
                    height: 110,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Colors.white.withValues(alpha: 0.07),
                    ),
                  ),
                ),
                // دائرة زخرفية صغيرة أعلى اليمين
                PositionedDirectional(
                  top: -22,
                  start: 50,
                  child: Container(
                    width: 70,
                    height: 70,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Colors.white.withValues(alpha: 0.05),
                    ),
                  ),
                ),
                // المحتوى
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.lg,
                    AppSpacing.md,
                    AppSpacing.lg,
                    AppSpacing.md,
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      // أيقونة في دائرة
                      Container(
                        width: 50,
                        height: 50,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.white.withValues(alpha: 0.15),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.25),
                          ),
                        ),
                        child: Center(
                          child: AppIcon(
                            data.icon,
                            size: 22,
                            color: Colors.white,
                          ),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.md),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.center,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            // شارة «إعلان»
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: AppSpacing.sm,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.18),
                                borderRadius: BorderRadius.circular(
                                  AppRadius.full,
                                ),
                              ),
                              child: Text(
                                'إعلان',
                                style: context.text.labelSmall?.copyWith(
                                  color: Colors.white.withValues(alpha: 0.9),
                                  letterSpacing: 0.4,
                                ),
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              data.title,
                              style: context.text.titleSmall?.copyWith(
                                color: Colors.white,
                                fontWeight: FontWeight.w600,
                                height: 1.3,
                              ),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 3),
                            Text(
                              data.subtitle,
                              style: context.text.labelSmall?.copyWith(
                                color: Colors.white.withValues(alpha: 0.72),
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
