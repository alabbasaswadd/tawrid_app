import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:tawrid_app/core/realtime/order_live_refresh.dart';
import 'package:tawrid_app/app/feature_flags.dart';
import 'package:tawrid_app/app/router/routes.dart';
import 'package:tawrid_app/app/theme/app_spacing.dart';
import 'package:tawrid_app/app/theme/app_tokens_ext.dart';
import 'package:tawrid_app/core/network/api_exception.dart';
import 'package:tawrid_app/models/enums.dart';
import 'package:tawrid_app/models/sales_offer_models.dart';
import 'package:tawrid_app/models/supply_order_models.dart';
import 'package:tawrid_app/repositories/notification_repository.dart';
import 'package:tawrid_app/repositories/sales_offer_repository.dart';
import 'package:tawrid_app/repositories/supply_order_repository.dart';
import 'package:tawrid_app/repositories/warehouse_profile_repository.dart';
import 'package:tawrid_app/shared/ui/ui.dart';
import 'package:tawrid_app/shared/widgets/offer_summary_card.dart';
import 'package:tawrid_app/shared/utils/money.dart';
import 'package:tawrid_app/shared/utils/relative_time.dart';

import 'package:tawrid_app/features/wh_orders/wh_orders_page.dart' show whOrderTone;

// الصفحة الرئيسية للمستودع.
//
// نفس طبقات رئيسية الصيدلية بمحتوى المستودع — الشريط الأخضر، فبطاقة
// الحالة، فشبكة الأقسام، فالطلبات الجديدة. التطابق مقصود: مَن استعمل
// إحدى الواجهتين يعرف الأخرى بلا تعلّم، والفرق في البيانات لا في الشكل.
//
// لوحة عمل لا فيد: بطاقة الحالة تقول ما ينتظر قراراً صباحاً، والطلبات
// الجديدة أسفلها هي ما يُفتح التطبيق لأجله.
class WhHomePage extends ConsumerStatefulWidget {
  const WhHomePage({super.key});

  @override
  ConsumerState<WhHomePage> createState() => _WhHomePageState();
}

class _WhHomePageState extends ConsumerState<WhHomePage>
    with OrderLiveRefresh {
  @override
  Future<void> refreshOrders() => _load(silent: true);

  List<SupplyOrderSummary> _orders = const [];
  List<SalesOfferSummary> _offers = const [];

  bool _loading = true;
  ApiException? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool silent = false}) async {
    setState(() {
      if (!silent) {
        _loading = true;
        _error = null;
      }
    });
    try {
      // الطلبات هي جوهر الشاشة، فهي وحدها التي يُسقط فشلها الصفحة.
      final orders = await ref
          .read(supplyOrderRepositoryProvider)
          .getWarehouseOrders(limit: 50);

      // العدّادات الجانبية تتحمّل الفشل: عدّادٌ صفر أهون من شاشة خطأ.
      List<SalesOfferSummary> offers;
      try {
        offers = await ref.read(salesOfferRepositoryProvider).getMyOffers(limit: 50);
      } catch (_) {
        offers = const [];
      }

      if (!mounted) return;
      setState(() {
        _orders = orders;
        _offers = offers;
        _loading = false;
        _error = null;
      });
    } catch (e) {
      // تحديثٌ لم يطلبه أحد: فشلُه لا يمحو ما هو معروض.
      if (!mounted || silent) return;
      setState(() {
        _error = ApiException.from(e);
        _loading = false;
      });
    }
  }

  int get _newOrders =>
      _orders.where((o) => o.status == SupplyOrderStatus.pending).length;

  int get _processing => _orders
      .where((o) =>
          o.status == SupplyOrderStatus.confirmed ||
          o.status == SupplyOrderStatus.processing)
      .length;

  List<SalesOfferSummary> get _activeOffers =>
      _offers.where((o) => o.status == SalesOfferStatus.active).toList();

  // «يقارب على الانتهاء» = ثلاثة أيام أو أقل، نفس عتبة بطاقة العرض.
  // العرض الثابت لا يُحتسب هنا: لا مهلة له توشك.
  List<SalesOfferSummary> get _expiringOffers =>
      _activeOffers.where((o) => isOfferExpiringSoon(o.expiresAt)).toList();

  static String _greeting() {
    final h = DateTime.now().hour;
    if (h < 12) return 'صباح الخير،';
    if (h < 17) return 'طاب يومك،';
    return 'مساء الخير،';
  }

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(warehouseMeProvider).value;
    final unread = ref.watch(whUnreadCountProvider).value ?? 0;

    return Scaffold(
      appBar: WelcomeTopBar(
        greeting: _greeting(),
        name: me == null
            ? 'مستودعي'
            : me.city.isEmpty
                ? me.warehouseName
                : '${me.warehouseName} — ${me.city}',
        hasUnread: unread > 0,
        onNotificationsTap: () => context.push(TRoutes.whNotifications),
      ),
      body: RefreshIndicator(onRefresh: _load, child: _buildBody()),
    );
  }

  Widget _buildBody() {
    if (_loading) return const AppDetailSkeleton();
    if (_error != null) return UiError.of(_error!, onRetry: _load);

    final newOrders =
        _orders.where((o) => o.status == SupplyOrderStatus.pending).toList();
    final expiring = _expiringOffers;

    return ListView(
      padding: const EdgeInsets.fromLTRB(
          AppSpacing.page, AppSpacing.lg, AppSpacing.page, AppSpacing.x3l),
      children: [
        // ١ — ما الذي ينتظرك.
        _statusCard(expiring.length),

        const SizedBox(height: AppSpacing.lg),

        // زرّ إنشاء عرض — الإجراء الذي يُفتح التطبيق لأجله حين لا طلب
        // ينتظر، فيبقى بارزاً فوق الشبكة لا بلاطةً فيها.
        AppButton(
          label: 'إنشاء عرض جديد',
          variant: _activeOffers.isEmpty ? AppButtonVariant.filled : AppButtonVariant.outline,
          icon: AppIcons.plus,
          onPressed: () async {
            await context.push(TRoutes.whCreateOffer);
            if (mounted) await _load(silent: true);
          },
        ),

        const SizedBox(height: AppSpacing.x2l),

        // ٢ — إلى أين أذهب.
        AppSectionHeader(title: 'الأقسام الرئيسية'),
        const SizedBox(height: AppSpacing.md),
        SectionGrid(tiles: _sections()),

        const SizedBox(height: AppSpacing.x2l),

        // ٣ — ما يُفتح التطبيق لأجله صباحاً.
        AppSectionHeader(
          title: 'الطلبات الجديدة',
          trailing: SeeAllLink(onTap: () => context.go(TRoutes.whOrders)),
        ),
        const SizedBox(height: AppSpacing.sm),

        if (newOrders.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: AppSpacing.xl),
            child: UiEmpty(
              icon: AppIcons.inbox,
              message: 'لا طلبات جديدة بانتظار قرارك',
            ),
          )
        else
          for (final order in newOrders.take(5))
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.md),
              child: WhOrderCard(
                order: order,
                onTap: () async {
                  await context.push(TRoutes.whOrderDetail(order.id));
                  if (mounted) await _load(silent: true);
                },
              ),
            ),
      ],
    );
  }

  /// بطاقة الحالة — أولويةٌ صارمة: ما ينتظر قراراً أوّلاً، ثم ما يفوت وقته،
  /// ثم ما يجري تجهيزه، ثم السكون. واحدةٌ لا أكثر مهما اجتمعت الأحوال.
  Widget _statusCard(int expiring) {
    if (_newOrders > 0) {
      return StatusHeroCard(
        icon: AppIcons.clipboardList,
        title: switch (_newOrders) {
          1 => 'طلبٌ واحد بانتظار قرارك',
          2 => 'طلبان بانتظار قرارك',
          _ when _newOrders <= 10 => '$_newOrders طلبات بانتظار قرارك',
          _ => '$_newOrders طلباً بانتظار قرارك',
        },
        subtitle: 'اضغط لمراجعتها وتسعيرها',
        footnote: 'الصيدليات تنتظر ردّك',
        badge: 'يحتاج قراراً',
        tone: StatusHeroTone.busy,
        onTap: () => context.go(TRoutes.whOrders),
      );
    }

    // تنبيهٌ لا يُؤجَّل: العرض المنتهي يسقط من السوق بلا إشعار.
    if (expiring > 0) {
      return StatusHeroCard(
        icon: AppIcons.clock,
        title: '$expiring ${expiring == 1 ? 'عرض يقارب' : 'عروض تقارب'} '
            'على الانتهاء',
        subtitle: 'جدّد مدّتها قبل أن تسقط من السوق',
        footnote: 'ثلاثة أيام أو أقل',
        badge: 'يفوت وقته',
        tone: StatusHeroTone.urgent,
        onTap: () => context.push(TRoutes.whOffers),
      );
    }

    if (_processing > 0) {
      return StatusHeroCard(
        icon: AppIcons.package,
        title: switch (_processing) {
          1 => 'طلبٌ واحد قيد التجهيز',
          2 => 'طلبان قيد التجهيز',
          _ when _processing <= 10 => '$_processing طلبات قيد التجهيز',
          _ => '$_processing طلباً قيد التجهيز',
        },
        subtitle: 'اضغط لمتابعة ما بقي منها',
        footnote: 'لا جديد ينتظر قرارك',
        badge: 'يجري العمل',
        tone: StatusHeroTone.good,
        onTap: () => context.go(TRoutes.whOrders),
      );
    }

    return StatusHeroCard(
      icon: AppIcons.warehouse,
      title: 'مستودعك هادئ',
      subtitle: '${_activeOffers.length} '
          '${_activeOffers.length == 1 ? 'عرضٌ سارٍ' : 'عرضاً سارياً'} '
          'في السوق الآن',
      footnote: 'لا طلب ينتظر قرارك',
      badge: 'مستقر',
      actionIcon: AppIcons.tag,
      onActionTap: () => context.push(TRoutes.whOffers),
    );
  }

  /// وجهات المستودع — هذه الشبكة هي خريطة التطبيق الوحيدة: الدرج
  /// مبدِّلُ فروعٍ لا أكثر، فما لا بلاطةَ له هنا لا مدخلَ له.
  List<SectionTile> _sections() => [
    SectionTile(
      icon: AppIcons.clipboardList,
      label: 'الطلبات',
      onTap: () => context.go(TRoutes.whOrders),
    ),
    SectionTile(
      icon: AppIcons.tag,
      label: 'عروضي',
      onTap: () => context.push(TRoutes.whOffers),
    ),
    SectionTile(
      icon: AppIcons.package,
      label: 'أدويتي',
      onTap: () => context.go(TRoutes.whMedicines),
    ),
    // مدخلٌ في الرئيسية لا في الدرج وحده: هو أوّل ما يفعله مستودعٌ جديد،
    // ومن دونه «أدويتي» فارغة فلا عرضَ يُنشأ.
    SectionTile(
      icon: AppIcons.fileUp,
      label: 'استيراد المخزون',
      onTap: () async {
        await context.push(TRoutes.whImportInventory);
        if (mounted) await _load(silent: true);
      },
    ),
    SectionTile(
      icon: AppIcons.bookOpen,
      label: 'الكتالوج العام',
      onTap: () => context.push(TRoutes.whMedicineCatalog),
    ),
    SectionTile(
      icon: AppIcons.megaphone,
      label: 'إعلانات الخصم',
      onTap: () => context.push(TRoutes.whAnnouncements),
    ),
    // مخفيّةٌ بمفتاح ميزة: بلاطةٌ تظهر وتغيب تكسر ثبات الشبكة الذي هو
    // فائدتها كلّها، فتبقى خارجها حتى تُفتح.
    if (FeatureFlags.tenders)
      SectionTile(
        icon: AppIcons.fileText,
        label: 'طلبات التسعير',
        onTap: () => context.push(TRoutes.whTenders),
      ),
    SectionTile(
      icon: AppIcons.messageSquare,
      label: 'الرسائل',
      onTap: () => context.go(TRoutes.whConversations),
    ),
  ];
}

// بطاقة الطلب الوارد (Figma: بطاقة طلب) — مشتركة بين الرئيسية وشاشة
// الطلبات، فالتصميم واحد والسلوك واحد.
class WhOrderCard extends StatelessWidget {
  const WhOrderCard({required this.order, required this.onTap, super.key});

  final SupplyOrderSummary order;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = context.colors;
    final tk = context.tokens;

    return AppCard(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('طلب رقم ${order.orderNumber}',
                        style: context.text.titleMedium,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis),
                    const SizedBox(height: 3),
                    // اسم الصيدلية ومدينتها — المستودع يعرف عملاءه بالاسم.
                    Text('${order.counterpartName} — ${order.counterpartCity}',
                        style: context.text.bodySmall?.copyWith(color: tk.hint),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              StatusBadge(
                  label: order.status.label, tone: whOrderTone(order.status)),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            '${formatSmartTimestamp(order.createdOn)} · '
            '${order.itemCount} ${order.itemCount == 1 ? 'صنف' : 'أصناف'}',
            style: context.text.labelSmall?.copyWith(color: tk.hint),
          ),
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: [
              if (order.totalAmount != null)
                Text(formatMoneyWith(order.totalAmount!, order.currency),
                    style: context.priceBrandStyle)
              else
                Text('بانتظار التسعير',
                    style: context.text.bodySmall?.copyWith(color: tk.hint)),
              const Spacer(),
              Text('عرض التفاصيل',
                  style: context.text.bodySmall?.copyWith(color: cs.primary)),
              const SizedBox(width: 2),
              AppIcon(AppIcons.chevronForwardRtl, size: 14, color: cs.primary),
            ],
          ),
        ],
      ),
    );
  }
}
