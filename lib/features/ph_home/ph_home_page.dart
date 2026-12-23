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
// طبقات تُقرأ من أعلى إلى أسفل، كلٌّ منها تجيب سؤالاً:
//   ١ الشريط الأخضر    — «أين أنا؟» هوية الصيدلية ومدخلا الإشعارات والسلّة
//   ٢ بطاقة الحالة     — «ما الذي ينتظرني الآن؟» خبرٌ واحد لا أكثر،
//                        وتغيب كلّها حين لا طلبية جارية
//   ٣ بانر الإعلانات   — «ما الجديد؟» ما تُديره المنصّة
//   ٤ الأقسام الرئيسية — «إلى أين أذهب؟» شبكةٌ بتشريحٍ واحد تُمسَح بالنظر
//   ٥ من المستودعات    — «ماذا يُعرَض اليوم؟» نافذةٌ على السوق
//
// الترتيب مقصود: الحالة قبل الوجهات لأن مَن ينتظره شيءٌ لا يتصفّح. ومَن
// لا ينتظره شيء تُسلَّم له الشاشة من البانر مباشرةً — لا يُحبَس خلف سطرٍ
// يخبره أن لا خبر.
//
// الطلبيات الجارية لها تبويبها المستقل، فلا تُكرَّر هنا. تبقى قائمتها
// محمَّلة لغرض واحد: بطاقة «طلبك قيد التوصيل». الشاشة تُرسَم فوراً ولا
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
            onBrand: true,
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
        AppSpacing.lg,
        AppSpacing.page,
        AppSpacing.x3l,
      ),
      children: [
        // ١ — ما الذي ينتظرك: خبرٌ واحد لا أكثر، وإلا صار ضجيجاً. وحين
        // لا ينتظرك شيء تغيب البطاقة كلّها ومعها فجوتها — فالصدارة
        // لمن له خبر، لا لسطرٍ يقول إن لا خبر.
        ...?_statusCard(),

        // ٢ — بانر الإعلانات المُدارة من إدارة المنصّة.
        const _AdsBanner(),

        const SizedBox(height: AppSpacing.x2l),

        // ٣ — إلى أين أذهب: شبكةُ وجهاتٍ بتشريحٍ واحد. كانت بلاطتين
        // عريضتين بسطور شرحٍ طويلة تُقرأ فقرةً فقرة؛ والشبكة تُمسَح بالعين
        // في نظرة، فيصل الصيدليّ إلى قسمه دون أن يقرأ ما لا يقصده.
        AppSectionHeader(title: 'الأقسام الرئيسية'),
        const SizedBox(height: AppSpacing.md),
        SectionGrid(tiles: _sections()),

        const SizedBox(height: AppSpacing.x2l),

        // ٤ — نافذةٌ على السوق: عيّنةٌ من عروض المستودعات المتاحة، تتبدّل
        // مع كل فتح. مدخلٌ بالنظر لا بالبحث — الصيدليّ الذي لا يعرف ماذا
        // يطلب يجد هنا ما يذكّره.
        ..._offersSection(),
      ],
    );
  }

  /// وجهات الصيدليّ — بالترتيب الذي يُستعملن به لا بترتيب بنائهنّ.
  /// هذه الشبكة هي خريطة التطبيق الوحيدة: الدرج مبدِّلُ فروعٍ لا أكثر،
  /// فما لا بلاطةَ له هنا لا مدخلَ له إلا من داخل شاشةٍ أخرى.
  List<SectionTile> _sections() => [
    SectionTile(
      icon: AppIcons.search,
      label: 'بحث الأسعار',
      onTap: () => context.push(TRoutes.phPriceSearch),
    ),
    SectionTile(
      icon: AppIcons.warehouse,
      label: 'كاتالوج المستودعات',
      onTap: () => context.push(TRoutes.phWarehouseCatalog),
    ),
    SectionTile(
      icon: AppIcons.tag,
      label: 'العروض',
      onTap: () => context.go(TRoutes.phOffers),
    ),
    SectionTile(
      icon: AppIcons.pill,
      label: 'كتالوج الأدوية',
      onTap: () => context.push(TRoutes.phMedicineSearch),
    ),
    SectionTile(
      icon: AppIcons.clipboardList,
      label: 'طلبياتي',
      onTap: () => context.go(TRoutes.phOrders),
    ),
    // سوقٌ بين الزملاء لا بين صيدليةٍ ومستودع. مدخلها هنا وحده منذ صار
    // الدرج مبدِّلَ فروعٍ لا خريطة.
    SectionTile(
      icon: AppIcons.megaphone,
      label: 'إعلانات الصيادلة',
      onTap: () => context.push(TRoutes.phListings),
    ),
    // المخفيّتان بمفتاح ميزة تبقيان خارج الشبكة حتى تُفتحا: بلاطةٌ تظهر
    // وتغيب تكسر ثبات الشبكة الذي هو فائدتها كلّها.
    // الوجهة قائمةُ الطلبات لا شاشةُ الإنشاء: البلاطة مدخلُ قسمٍ كبقيّة
    // أخواتها، والإنشاء زرٌّ عائم داخل القائمة.
    if (FeatureFlags.tenders)
      SectionTile(
        icon: AppIcons.fileText,
        label: 'طلبات التسعير',
        onTap: () => context.push(TRoutes.phTenders),
      ),
    if (FeatureFlags.purchaseReports)
      SectionTile(
        icon: AppIcons.barChart,
        label: 'تقرير مشترياتي',
        onTap: () => context.push(TRoutes.phReports),
      ),
    SectionTile(
      icon: AppIcons.messageSquare,
      label: 'الرسائل',
      onTap: () => context.go(TRoutes.phConversations),
    ),
  ];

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
        trailing: SeeAllLink(onTap: () => context.go(TRoutes.phOffers)),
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

  /// بطاقة الحالة — خبرٌ واحد بأولويةٍ صارمة: ما يتحرّك الآن أوّلاً، ثم ما
  /// ينتظر المتابعة. وتغيب كلّها حين لا طلبية جارية.
  ///
  /// كانت لها حالةٌ ثالثة ساكنة («صيدليتك جاهزة») تملأ الموضع بسطرٍ يقول
  /// إن لا شيء يقال. وموضعُ الصدارة تحت الشريط الأخضر أغلى من أن يُنفَق
  /// على نفي: مَن لا ينتظره شيء يريد أن يبدأ، فتُسلَّم له الشاشة مباشرةً
  /// إلى البانر والأقسام بدل أن يُقرأ أوّلاً خبرَ انعدام الخبر.
  ///
  /// تُعيد قائمةً لا ودجت: الغياب يُسقط البطاقة وفجوتَها معاً، وفجوةٌ
  /// يتيمة تحت الشريط تُقرأ خللاً كما كانت البطاقة الفارغة تُقرأ حشواً.
  List<Widget>? _statusCard() {
    final shipping = _activeOrders
        .where((o) => o.status == SupplyOrderStatus.shipped)
        .firstOrNull;
    if (shipping != null) {
      return [
        StatusHeroCard(
          icon: AppIcons.truck,
          title: 'طلبك ${shipping.orderNumber} قيد التوصيل',
          subtitle: 'اضغط لتتبّع مراحل التسليم',
          footnote: 'في الطريق إليك',
          badge: 'يتحرّك',
          tone: StatusHeroTone.good,
          onTap: () => context.push(TRoutes.phOrderDetail(shipping.id)),
        ),
        const SizedBox(height: AppSpacing.xl),
      ];
    }

    final waiting = _activeOrders.length;
    if (waiting > 0) {
      return [
        StatusHeroCard(
          icon: AppIcons.clipboardList,
          title: switch (waiting) {
            1 => 'طلبيةٌ واحدة قيد المتابعة',
            2 => 'طلبيتان قيد المتابعة',
            _ when waiting <= 10 => '$waiting طلبيات قيد المتابعة',
            _ => '$waiting طلبيةً قيد المتابعة',
          },
          subtitle: 'المستودعات تُجهّز ما طلبته',
          footnote: 'تُحدَّث حالتها أوّلاً بأوّل',
          badge: 'قيد التجهيز',
          tone: StatusHeroTone.busy,
          onTap: () => context.go(TRoutes.phOrders),
        ),
        const SizedBox(height: AppSpacing.xl),
      ];
    }

    return null;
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
