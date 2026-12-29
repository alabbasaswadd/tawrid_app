import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:tawrid_app/core/realtime/order_live_refresh.dart';
import 'package:tawrid_app/app/router/routes.dart';
import 'package:tawrid_app/app/theme/app_spacing.dart';
import 'package:tawrid_app/app/theme/app_tokens_ext.dart';
import 'package:tawrid_app/core/network/api_exception.dart';
import 'package:tawrid_app/models/enums.dart';
import 'package:tawrid_app/models/supply_order_models.dart';
import 'package:tawrid_app/repositories/supply_order_repository.dart';
import 'package:tawrid_app/shared/ui/ui.dart';
import 'package:tawrid_app/shared/utils/contact_launcher.dart';
import 'package:tawrid_app/shared/utils/money.dart';
import 'package:tawrid_app/shared/utils/relative_time.dart';

StatusTone orderTone(SupplyOrderStatus s) => switch (s) {
      SupplyOrderStatus.pending => StatusTone.warning,
      SupplyOrderStatus.confirmed => StatusTone.brand,
      SupplyOrderStatus.processing => StatusTone.brand,
      SupplyOrderStatus.shipped => StatusTone.info,
      SupplyOrderStatus.delivered => StatusTone.info,
      SupplyOrderStatus.completed => StatusTone.success,
      SupplyOrderStatus.cancelled => StatusTone.danger,
    };

// تبويبات الصيدلي الثلاثة: «الجارية» تجمع كل ما لم يُغلق بعد، والمكتملة
// والملغاة حالتان نهائيتان. الخادم يفلتر بحالة واحدة فقط (`?status=`)،
// فالتجميع يتم هنا بعد الجلب بدل ثلاث رحلات شبكة.
enum _OrdersTab {
  active('الجارية'),
  completed('المكتملة'),
  cancelled('الملغاة');

  const _OrdersTab(this.label);
  final String label;

  bool matches(SupplyOrderStatus s) => switch (this) {
        _OrdersTab.active =>
          s != SupplyOrderStatus.completed && s != SupplyOrderStatus.cancelled,
        _OrdersTab.completed => s == SupplyOrderStatus.completed,
        _OrdersTab.cancelled => s == SupplyOrderStatus.cancelled,
      };
}

enum _SortMode {
  createdAt('الأحدث إنشاءً أوّلاً'),
  // كان اسمه «حسب آخر تحديث للحالة» وهو يرتّب بتاريخ التسليم المتوقّع:
  // لا حقلَ «آخر تحديث» في SupplyOrderSummary أصلاً. والاسم الكاذب أسوأ
  // من غياب الخيار — المستخدم يبني عليه قراءةً للقائمة لا تصحّ.
  expectedDelivery('الأقرب تسليماً أوّلاً');

  const _SortMode(this.label);
  final String label;
}

// مراحل الطلبية الجارية — ترتيبها من الأقرب إلى يد الصيدلي إلى الأبعد.
//
// تبويب «الجارية» كان قائمةً مسطّحة تخلط ما وصل بما لم يردّ عليه
// المستودع بعد، ولا يفرّق بينها إلا شارةٌ صغيرة في زاوية البطاقة. والسؤال
// الذي يُفتح التبويب لأجله هو «أين كلٌّ منها في طريقها» — فصار جواباً
// يُقرأ بالعناوين لا بقراءة الشارات واحدةً واحدة.
enum _Stage {
  arrived('وصلت وتنتظر إغلاقها', {SupplyOrderStatus.delivered}),
  onTheWay('في الطريق إليك', {SupplyOrderStatus.shipped}),
  // «يُجهّزها المستودع» لا «قيد التجهيز»: الثانية نصُّ شارةِ إحدى
  // الحالتين تحتها حرفاً بحرف، فيتكرّر العنوان في البطاقة الأولى ويبدو
  // أن المرحلة حالةٌ واحدة لا اثنتين. وصيغة الفعل تضمّهما معاً.
  preparing('يُجهّزها المستودع', {
    SupplyOrderStatus.confirmed,
    SupplyOrderStatus.processing,
  }),
  awaiting('بانتظار ردّ المستودع', {SupplyOrderStatus.pending});

  const _Stage(this.label, this.statuses);
  final String label;
  final Set<SupplyOrderStatus> statuses;
}

// طلبات التوريد عند الصيدلي (Figma: الصيدلي / الطلبات).
class PhOrdersPage extends ConsumerStatefulWidget {
  const PhOrdersPage({super.key});

  @override
  ConsumerState<PhOrdersPage> createState() => _PhOrdersPageState();
}

class _PhOrdersPageState extends ConsumerState<PhOrdersPage>
    with OrderLiveRefresh {
  @override
  Future<void> refreshOrders() => _load(silent: true);

  List<SupplyOrderSummary>? _orders;
  bool _loading = true;
  ApiException? _error;
  _OrdersTab _tab = _OrdersTab.active;

  @override
  void initState() {
    super.initState();
    _load();
  }

  /// [silent] يُحدّث البيانات بلا إظهار مؤشّر التحميل، فتبقى القائمة
  /// ظاهرة ويبقى موضع التمرير كما هو. يُستخدم عند العودة من التفاصيل:
  /// استبدال القائمة بمؤشّر دوّار لمجرّد الرجوع يبدو كإعادة تحميل كاملة.
  Future<void> _load({bool silent = false}) async {
    setState(() {
      if (!silent) {
        _loading = true;
        _error = null;
      }
    });
    try {
      final list = await ref.read(supplyOrderRepositoryProvider).getMyOrders(limit: 50);
      if (!mounted) return;
      setState(() {
        _orders = list;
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

  Future<void> _openDetails(SupplyOrderSummary order) async {
    await context.push(TRoutes.phOrderDetail(order.id));
    // العودة من التفاصيل قد تحمل إلغاءً أو فاتورةً مولَّدة، فالقائمة
    // تُحدَّث — لكن بصمت: لا مؤشّر ولا قفزة في موضع التمرير.
    if (mounted) await _load(silent: true);
  }

  _SortMode _sortMode = _SortMode.createdAt;

  /// الترتيب داخل القائمة (أو داخل كل مرحلة حين تُجمَّع).
  ///
  /// «الأقرب تسليماً» تصاعديّ لا تنازليّ — كان يضع الأبعد موعداً في
  /// الصدارة. وما لا موعد له يذهب إلى الذيل بدل أن يُقحَم بتاريخ إنشائه
  /// في سُلّم مواعيد التسليم: مقياسان مختلفان لا يُرتَّبان معاً.
  int _compare(SupplyOrderSummary a, SupplyOrderSummary b) =>
      switch (_sortMode) {
        _SortMode.createdAt => b.createdOn.compareTo(a.createdOn),
        _SortMode.expectedDelivery => switch ((
          a.expectedDeliveryDate,
          b.expectedDeliveryDate,
        )) {
          (null, null) => b.createdOn.compareTo(a.createdOn),
          (null, _) => 1,
          (_, null) => -1,
          (final x?, final y?) => x.compareTo(y),
        },
      };

  void _showSortSheet() {
    showModalBottomSheet<void>(
      context: context,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.lg))),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
              AppSpacing.page, AppSpacing.lg, AppSpacing.page, AppSpacing.lg),
          // الاختيار على المجموعة لا على كل شريحة — الشريحة تعرف قيمتها
          // وحدها، والمجموعة تعرف المختار منها.
          child: RadioGroup<_SortMode>(
            groupValue: _sortMode,
            onChanged: (v) {
              if (v == null) return;
              setState(() => _sortMode = v);
              Navigator.pop(ctx);
            },
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('ترتيب الطلبيات', style: context.text.titleMedium),
                const SizedBox(height: AppSpacing.lg),
                for (final mode in _SortMode.values)
                  RadioListTile<_SortMode>(
                    value: mode,
                    title: Text(mode.label, style: context.text.bodyMedium),
                    contentPadding: EdgeInsets.zero,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: InnerTopBar(
        title: 'طلبات التوريد',
        leading: const DrawerMenuButton(bordered: true),
        actions: [
          IconButton(
            icon: const AppIcon(AppIcons.arrowUpDown, size: 20),
            tooltip: 'ترتيب',
            onPressed: _showSortSheet,
          ),
          IconButton(
            icon: const AppIcon(AppIcons.refreshCw, size: 20),
            tooltip: 'تحديث',
            onPressed: _loading ? null : _load,
          ),
        ],
      ),
      body: RefreshIndicator(onRefresh: _load, child: _buildBody()),
    );
  }

  Widget _buildBody() {
    if (_loading) return const AppListSkeleton();
    if (_error != null) return UiError.of(_error!, onRetry: _load);

    final all = _orders ?? const <SupplyOrderSummary>[];
    final shown = all.where((o) => _tab.matches(o.status)).toList()
      ..sort(_compare);

    return Column(
      children: [
        // شرائح الحالة (Figma): الشريحة النشطة مملوءة بلون العلامة،
        // وعلى كلٍّ عددها. كان تحتها سطرٌ منفصل يقول «٣ طلبيات جارية»
        // — خبرٌ عن الشريحة المختارة وحدها، يُقرأ بعد الاختيار لا قبله.
        // والعدد على الشريحة يُغني عنه ويقول عن الثلاث معاً.
        Padding(
          padding: const EdgeInsets.fromLTRB(
              AppSpacing.page, AppSpacing.sm, AppSpacing.page, AppSpacing.md),
          child: Row(
            children: [
              for (final t in _OrdersTab.values)
                Padding(
                  padding: const EdgeInsets.only(left: AppSpacing.sm),
                  child: AppFilterChip(
                    label: t.label,
                    count: all.where((o) => t.matches(o.status)).length,
                    selected: _tab == t,
                    onTap: () => setState(() => _tab = t),
                  ),
                ),
            ],
          ),
        ),

        Expanded(
          child: shown.isEmpty
              ? ListView(
                  // ListView لا Center، ليبقى السحب للتحديث عاملاً وهي فارغة
                  children: [
                    const SizedBox(height: AppSpacing.x3l),
                    UiEmpty(
                      icon: AppIcons.truck,
                      message: switch (_tab) {
                        _OrdersTab.active =>
                          'لا طلبيات جارية — تصفّح العروض وأضف ما تحتاجه',
                        _OrdersTab.completed =>
                          'لا طلبيات مكتملة بعد — منها تُولَّد فاتورة الشراء',
                        _OrdersTab.cancelled => 'لم تُلغَ أي طلبية',
                      },
                    ),
                  ],
                )
              : ListView(
                  padding: const EdgeInsets.fromLTRB(
                      AppSpacing.page, 0, AppSpacing.page, 96),
                  children: _tab == _OrdersTab.active
                      ? _stagedChildren(shown)
                      : _flatChildren(shown),
                ),
        ),
      ],
    );
  }

  /// قائمة مسطّحة — للمكتملة والملغاة: حالتان نهائيتان لا مراحل فيهما،
  /// وعنوانٌ فوقهما يكرّر ما تقوله الشريحة المختارة.
  List<Widget> _flatChildren(List<SupplyOrderSummary> orders) => [
    for (var i = 0; i < orders.length; i++) ...[
      if (i > 0) const SizedBox(height: AppSpacing.md),
      _OrderCard(order: orders[i], onTap: () => _openDetails(orders[i])),
    ],
  ];

  /// قائمة مُجمَّعة بالمرحلة — للجارية وحدها. المرحلة الخالية تغيب
  /// بعنوانها: عنوانٌ فوق فراغٍ يُقرأ عطلاً.
  List<Widget> _stagedChildren(List<SupplyOrderSummary> orders) {
    final out = <Widget>[];
    for (final stage in _Stage.values) {
      final inStage = orders
          .where((o) => stage.statuses.contains(o.status))
          .toList();
      if (inStage.isEmpty) continue;

      if (out.isNotEmpty) out.add(const SizedBox(height: AppSpacing.xl));
      out.add(
        AppSectionHeader(
          title: stage.label,
          trailing: Text(
            '${inStage.length}',
            style: context.text.labelMedium?.copyWith(
              color: context.tokens.hint,
            ),
          ),
        ),
      );
      out.add(const SizedBox(height: AppSpacing.sm));
      for (var i = 0; i < inStage.length; i++) {
        if (i > 0) out.add(const SizedBox(height: AppSpacing.md));
        out.add(
          _OrderCard(order: inStage[i], onTap: () => _openDetails(inStage[i])),
        );
      }
    }
    return out;
  }
}

// بطاقة الطلب (Figma: بطاقة طلب) — رقم الطلب والحالة، الجهة، سطر البيانات،
// القيمة، ورابط التفاصيل. شريط جانبي بلون الحالة يجعل القائمة تُقرأ لمحةً.
class _OrderCard extends StatelessWidget {
  const _OrderCard({required this.order, required this.onTap});

  final SupplyOrderSummary order;
  final VoidCallback onTap;

  Color _stripeColor(BuildContext context) {
    final t = context.tokens;
    return switch (order.status) {
      SupplyOrderStatus.pending => t.warning,
      SupplyOrderStatus.cancelled => context.colors.error,
      SupplyOrderStatus.completed => t.success,
      _ => context.colors.primary,
    };
  }

  @override
  Widget build(BuildContext context) {
    final cs = context.colors;
    final tk = context.tokens;

    // الشريط الجانبي طبقةٌ في Stack لا حدٌّ ولا عمود في Row:
    //  • حدّ غير منتظم مع زاوية مستديرة يرفضه Flutter عند الرسم
    //    («A borderRadius can only be given for borders with uniform colors»)
    //    فتُرسم البطاقة بيضاء بلا محتوى.
    //  • وصفٌّ بـ`stretch` داخل ListView يطلب ارتفاعاً لا نهائياً.
    // أمّا `PositionedDirectional` بـ top و bottom معاً فيمتدّ بارتفاع
    // الطبقة غير المموضعة (المحتوى) بلا قياس داخلي ولا قيود مفتوحة.
    return AppCard(
      onTap: onTap,
      padding: EdgeInsets.zero,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppSpacing.cardRadius),
        child: Stack(
          children: [
            Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.lg, vertical: 14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text('طلب رقم ${order.orderNumber}',
                                  style: context.text.titleMedium,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis),
                            ),
                            StatusBadge(
                              label: order.status.label,
                              tone: orderTone(order.status),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text('${order.warehouseName} — ${order.warehouseCity}',
                            style: context.text.bodySmall?.copyWith(color: tk.hint),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis),
                        const SizedBox(height: 6),
                        Text(
                          'أُنشئ ${formatSmartTimestamp(order.createdOn)} · '
                          '${order.itemCount} ${order.itemCount == 1 ? 'صنف' : 'أصناف'}',
                          style: context.text.labelSmall?.copyWith(color: tk.hint),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            // القيمة تُخفى إن لم يُسعَّر شيء بعد — صفرٌ هنا كذب.
                            if (order.totalAmount != null)
                              Text(formatMoneyWith(order.totalAmount!, order.currency),
                                  style: context.priceBrandStyle)
                            else
                              Text('بانتظار التسعير',
                                  style: context.text.bodySmall
                                      ?.copyWith(color: tk.hint)),
                            const Spacer(),
                            // التواصل من القائمة مباشرةً — الهاتف صار ضمن
                            // ملخّص الطلبية فلا يلزم فتح التفاصيل لمراسلة
                            // المستودع. يختفي إن لم يكن الرقم صالحاً.
                            if (whatsAppNumber(order.warehousePhone) != null)
                              InkWell(
                                onTap: () => openWhatsApp(
                                  order.warehousePhone,
                                  message: 'مرحباً، بخصوص طلبية التوريد رقم '
                                      '${order.orderNumber}',
                                ),
                                borderRadius: BorderRadius.circular(AppRadius.sm),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 6, vertical: 2),
                                  child: AppIcon(AppIcons.messageSquare,
                                      size: 18, color: cs.primary),
                                ),
                              ),
                            const SizedBox(width: AppSpacing.xs),
                            Text('عرض التفاصيل',
                                style: context.text.bodySmall
                                    ?.copyWith(color: cs.primary)),
                            const SizedBox(width: 2),
                            AppIcon(AppIcons.chevronForwardRtl,
                                size: 14, color: cs.primary),
                          ],
                        ),
                      ],
                    ),
            ),
            PositionedDirectional(
              end: 0,
              top: 0,
              bottom: 0,
              child: Container(width: 4, color: _stripeColor(context)),
            ),
          ],
        ),
      ),
    );
  }
}
