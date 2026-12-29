import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:printing/printing.dart';
import 'package:tawrid_app/shared/widgets/order_proposal_card.dart';
import 'package:tawrid_app/core/realtime/order_live_refresh.dart';
import 'package:tawrid_app/app/theme/app_spacing.dart';
import 'package:tawrid_app/app/theme/app_tokens_ext.dart';
import 'package:go_router/go_router.dart';
import 'package:tawrid_app/app/router/routes.dart';
import 'package:tawrid_app/core/network/api_exception.dart';
import 'package:tawrid_app/models/enums.dart';
import 'package:tawrid_app/models/supply_order_models.dart';
import 'package:tawrid_app/repositories/conversation_repository.dart';
import 'package:tawrid_app/repositories/supply_order_repository.dart';
import 'package:tawrid_app/shared/pdf/order_invoice_pdf.dart';
import 'package:tawrid_app/shared/ui/ui.dart';
import 'package:tawrid_app/shared/utils/money.dart';
import 'package:tawrid_app/shared/utils/relative_time.dart';
import 'wh_orders_page.dart' show whOrderTone;

// تفاصيل الطلب الوارد عند المستودع (Figma: المستودع / تفاصيل الطلب).
//
// شاشة قرار: من طلب، وماذا طلب بالضبط، وكم قيمته — ثم قبول أو رفض.
// الإجراءات تتبع ما يسمح به الخادم من انتقالات الحالة، لا أكثر.
class WhOrderDetailPage extends ConsumerStatefulWidget {
  const WhOrderDetailPage({required this.orderId, super.key});

  final String orderId;

  @override
  ConsumerState<WhOrderDetailPage> createState() => _WhOrderDetailPageState();
}

class _WhOrderDetailPageState extends ConsumerState<WhOrderDetailPage>
    with OrderLiveRefresh {
  @override
  String? get liveOrderId => widget.orderId;

  @override
  Future<void> refreshOrders() => _load(silent: true);

  SupplyOrderDetail? _order;
  List<StatusHistoryItem> _history = const [];
  bool _loading = true;
  bool _busy = false;
  ApiException? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final repo = ref.read(supplyOrderRepositoryProvider);
      final order = await repo.getWarehouseOrderById(widget.orderId);
      List<StatusHistoryItem> history;
      try {
        history = await repo.getWarehouseOrderHistory(widget.orderId);
      } catch (_) {
        // السجلّ تفصيل مساعد: فشله لا يمنع عرض الطلب واتخاذ القرار.
        history = const [];
      }
      if (!mounted) return;
      setState(() {
        _order = order;
        _history = history;
        _loading = false;
      });
    } catch (e) {
      if (!mounted || silent) return;
      setState(() {
        _error = ApiException.from(e);
        _loading = false;
      });
    }
  }

  double get _itemsTotal => _order?.netTotal ?? 0;

  /// عملة أسعار هذه الطلبية — مجمَّدة فيها، لا ثابتَ منصّة.
  String get _currency => _order?.currency ?? 'SYP';

  /// الكمية المجانية: يحسبها الخادم من الشرائح المركَّبة ويُجمّدها
  /// (freeQuantity)؛ والنسبة القديمة احتياطٌ لطلبيات سبقت الشرائح.
  /// هذا ما يُحضِّره المستودع فعلاً مع الطلبية.
  double get _freeUnits {
    final items = _order?.items ?? const <SupplyOrderItem>[];
    return items.fold<double>(
        0,
        (sum, i) => sum +
            (i.freeQuantity > 0
                ? i.freeQuantity
                : i.quantity * ((i.bonusPercentage ?? 0) / 100)));
  }

  Future<void> _move(SupplyOrderStatus next, {String? confirmText}) async {
    if (confirmText != null) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(next.label),
          content: Text(confirmText),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('تراجع')),
            FilledButton(
              style: next == SupplyOrderStatus.cancelled
                  ? FilledButton.styleFrom(backgroundColor: context.colors.error)
                  : null,
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(next == SupplyOrderStatus.cancelled ? 'رفض' : 'تأكيد'),
            ),
          ],
        ),
      );
      if (ok != true) return;
    }

    setState(() => _busy = true);
    try {
      await ref
          .read(supplyOrderRepositoryProvider)
          .updateOrderStatus(widget.orderId, next);
      if (!mounted) return;
      AppSnackbar.success(context, 'حُدّثت حالة الطلب إلى «${next.label}»');
      await _load();
    } catch (e) {
      if (mounted) AppSnackbar.error(context, ApiException.from(e).message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _exportPdf() async {
    final order = _order;
    if (order == null) return;
    try {
      AppSnackbar.show(context, 'جاري إنشاء PDF...');
      final bytes = await buildOrderInvoicePdf(
        order: order,
        history: _history,
        total: order.grossTotal,
        side: InvoiceSide.warehouse,
      );
      await Printing.sharePdf(
          bytes: bytes, filename: 'طلبية-${order.orderNumber}.pdf');
    } catch (e) {
      if (mounted) AppSnackbar.error(context, 'تعذّر إنشاء PDF');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: InnerTopBar(
        title: 'تفاصيل الطلب',
        // أيقونةٌ تُصدّر مباشرةً، بلا ورقةٍ تعرض خيارين أحدهما «قيد
        // التطوير»: نقرتان ورسالةُ اعتذار بدل نقرةٍ تفعل الشيء.
        actions: [
          if (_order != null)
            IconButton(
              tooltip: 'تصدير PDF',
              onPressed: _exportPdf,
              icon: AppIcon(
                AppIcons.fileDown,
                size: 20,
                color: context.colors.onSurface,
              ),
            ),
        ],
      ),
      body: _buildBody(),
      bottomNavigationBar: _order == null ? null : _buildActions(),
    );
  }

  Widget _buildBody() {
    if (_loading) return const AppDetailSkeleton();
    if (_error != null) return UiError.of(_error!, onRetry: _load);

    final o = _order!;
    final cs = context.colors;
    final tk = context.tokens;

    return ListView(
      padding: const EdgeInsets.fromLTRB(
          AppSpacing.page, AppSpacing.sm, AppSpacing.page, AppSpacing.x3l),
      children: [
        // بطاقة الرأس: من طلب وأين يُسلَّم ومتى وصل.
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text('طلب رقم ${o.orderNumber}',
                        style: context.text.titleLarge),
                  ),
                  StatusBadge(label: o.status.label, tone: whOrderTone(o.status)),
                ],
              ),
              const SizedBox(height: 10),
              _Line(
                icon: AppIcons.pill,
                text: [
                  o.pharmacyName ?? 'صيدلية',
                  if ((o.pharmacyCity ?? '').isNotEmpty) o.pharmacyCity!,
                ].join(' — '),
                color: cs.primary,
              ),
              if ((o.pharmacyAddress ?? '').isNotEmpty) ...[
                const SizedBox(height: 6),
                _Line(
                    icon: AppIcons.mapPin,
                    text: 'عنوان التسليم: ${o.pharmacyAddress}'),
              ],
              const SizedBox(height: 6),
              _Line(
                  icon: AppIcons.clock,
                  text: 'وصل ${formatSmartTimestamp(o.createdOn)}'),
              if (o.expectedDeliveryDate != null) ...[
                const SizedBox(height: 6),
                _Line(
                    icon: AppIcons.calendar,
                    text: 'التسليم المتوقع: '
                        '${formatSmartTimestamp(o.expectedDeliveryDate!)}'),
              ],
            ],
          ),
        ),

        const SizedBox(height: AppSpacing.lg),
        if (o.pendingProposal != null) ...[
          OrderProposalCard(order: o),
          const SizedBox(height: AppSpacing.lg),
        ],
        Text('أصناف الطلب (${o.items.length})', style: context.text.titleLarge),
        const SizedBox(height: AppSpacing.sm),

        for (final item in o.items)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.sm),
            child: AppCard(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(item.medicineName, style: context.text.titleSmall),
                        const SizedBox(height: 2),
                        Text(
                          '${item.quantity.toStringAsFixed(0)} ${item.unit}'
                          '${(item.bonusPercentage ?? 0) > 0 ? ' + ${(item.quantity * item.bonusPercentage! / 100).toStringAsFixed(0)} مجاناً (بونص ${item.bonusPercentage!.toStringAsFixed(0)}٪)' : ''}',
                          style: context.text.bodySmall?.copyWith(
                            color: (item.bonusPercentage ?? 0) > 0
                                ? tk.goldStrong
                                : tk.hint,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Text(
                    item.agreedUnitPrice == null
                        ? '—'
                        : formatMoneyWith(item.lineTotal, _currency),
                    style: context.text.bodyMedium,
                  ),
                ],
              ),
            ),
          ),

        const SizedBox(height: AppSpacing.xs),
        AppCard(
          child: Column(
            children: [
              _SummaryRow(
                  label: 'قيمة الأصناف',
                  value: formatMoneyWith(_itemsTotal, _currency)),
              if (_freeUnits > 0) ...[
                const SizedBox(height: 4),
                _SummaryRow(
                  label: 'كميات مجانية (بونص)',
                  value: '${formatQuantity(_freeUnits)} عبوة',
                  valueColor: tk.goldStrong,
                ),
              ],
              const SizedBox(height: AppSpacing.xs),
              Divider(height: 1, color: cs.outline),
              const SizedBox(height: AppSpacing.xs),
              Row(
                children: [
                  Expanded(
                      child: Text('إجمالي الطلب', style: context.text.titleSmall)),
                  Text(formatMoneyWith(_itemsTotal, _currency),
                      style: context.priceBrandStyle),
                ],
              ),
            ],
          ),
        ),

        if (o.notes != null && o.notes!.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.md),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('ملاحظات الصيدلية', style: context.text.titleSmall),
                const SizedBox(height: 2),
                Text(o.notes!,
                    style: context.text.bodySmall?.copyWith(color: tk.hint)),
              ],
            ),
          ),
        ],

        if (_history.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.md),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('مسار الطلب', style: context.text.titleSmall),
                const SizedBox(height: AppSpacing.xs),
                for (final h in _history)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text(
                      '${h.oldStatus.label} ← ${h.newStatus.label} · '
                      '${h.changedByName} · ${formatSmartTimestamp(h.changedAt)}',
                      style: context.text.labelSmall?.copyWith(color: tk.hint),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Future<void> _contactPharmacy() async {
    final order = _order!;
    if (order.pharmacyTenantId == null) return;
    setState(() => _busy = true);
    try {
      final conv = await ref
          .read(whConversationRepositoryProvider)
          .openConversation(otherPartyId: order.pharmacyTenantId!);
      if (!mounted) return;
      context.push(TRoutes.whConversationDetail(
        conv.id,
        conv.otherPartyName,
        partyId: conv.otherPartyId,
        partyType: conv.otherPartyType,
      ));
    } catch (e) {
      if (mounted) AppSnackbar.error(context, ApiException.from(e).message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _showActionsSheet() {
    final o = _order!;
    final next = o.status.nextAllowed;
    final forward =
        next.where((s) => s != SupplyOrderStatus.cancelled).toList();
    final canReject = next.contains(SupplyOrderStatus.cancelled);
    final cs = context.colors;

    showModalBottomSheet<void>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius:
            BorderRadius.vertical(top: Radius.circular(AppRadius.lg)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
              AppSpacing.page, AppSpacing.lg, AppSpacing.page, AppSpacing.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('خيارات الطلب', style: context.text.titleMedium),
              const SizedBox(height: AppSpacing.sm),
              if (o.pharmacyTenantId != null) ...[
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const AppIcon(AppIcons.messageSquare),
                  title: const Text('تواصل مع الصيدلية'),
                  onTap: () {
                    Navigator.pop(ctx);
                    _contactPharmacy();
                  },
                ),
                if (forward.isNotEmpty || canReject) const Divider(height: 1),
              ],
              for (final s in forward) ...[
                if (s != forward.first) const Divider(height: 1),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const AppIcon(AppIcons.check),
                  title: Text(switch (s) {
                    SupplyOrderStatus.confirmed => 'قبول الطلب',
                    SupplyOrderStatus.processing => 'بدء التجهيز',
                    SupplyOrderStatus.shipped => 'تأكيد الشحن',
                    SupplyOrderStatus.delivered => 'تأكيد التسليم',
                    SupplyOrderStatus.completed => 'إغلاق الطلب',
                    _ => s.label,
                  }),
                  onTap: () {
                    Navigator.pop(ctx);
                    _move(s,
                        confirmText: switch (s) {
                          SupplyOrderStatus.confirmed =>
                            'هل تريد قبول هذا الطلب والالتزام بتجهيزه؟',
                          SupplyOrderStatus.processing =>
                            'هل تريد بدء تجهيز هذا الطلب؟',
                          SupplyOrderStatus.shipped =>
                            'هل تريد تأكيد شحن هذا الطلب؟',
                          SupplyOrderStatus.delivered =>
                            'هل تريد تأكيد تسليم الطلب للصيدلية؟',
                          SupplyOrderStatus.completed =>
                            'هل تريد إغلاق هذا الطلب نهائياً؟',
                          _ =>
                            'هل تريد تغيير حالة الطلب إلى «${s.label}»؟',
                        });
                  },
                ),
              ],
              if (canReject) ...[
                if (forward.isNotEmpty) const Divider(height: 1),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: AppIcon(AppIcons.x, color: cs.error),
                  title:
                      Text('رفض الطلب', style: TextStyle(color: cs.error)),
                  onTap: () {
                    Navigator.pop(ctx);
                    _move(SupplyOrderStatus.cancelled,
                        confirmText:
                            'سيُبلَّغ الصيدلية برفض الطلب، ولا يمكن التراجع عنه.');
                  },
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget? _buildActions() {
    final o = _order!;

    // الشريط يبقى ما دام في الورقة ما يُفعَل — والتواصل مع الصيدلية متاح
    // دائماً. كان يختفي كلّياً عند الحالات النهائية (مكتمل/ملغى) فيذهب
    // معه المدخل الوحيد للمحادثة، وهي أحوج ما تكون بعد إغلاق الطلب.
    final hasAnyAction =
        o.status.nextAllowed.isNotEmpty || o.pharmacyTenantId != null;
    if (!hasAnyAction) return null;

    final cs = context.colors;
    final tk = context.tokens;
    return SafeArea(
      top: false,
      child: Container(
        decoration: BoxDecoration(
          color: cs.surface,
          border: Border(top: BorderSide(color: cs.outline)),
          boxShadow: tk.navShadow,
        ),
        padding: const EdgeInsets.fromLTRB(
            AppSpacing.page, AppSpacing.md, AppSpacing.page, AppSpacing.md),
        child: AppButton(
          label: 'خيارات إضافية',
          icon: AppIcons.sliders,
          loading: _busy,
          onPressed: _busy ? null : _showActionsSheet,
        ),
      ),
    );
  }
}

class _SummaryRow extends StatelessWidget {
  const _SummaryRow({required this.label, required this.value, this.valueColor});
  final String label;
  final String value;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    final tk = context.tokens;
    return Row(
      children: [
        Expanded(
            child: Text(label,
                style: context.text.bodySmall?.copyWith(color: tk.hint))),
        Text(value,
            style: context.text.bodyMedium?.copyWith(color: valueColor)),
      ],
    );
  }
}

class _Line extends StatelessWidget {
  const _Line({required this.icon, required this.text, this.color});
  final AppIcons icon;
  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = color ?? context.colors.onSurfaceVariant;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: AppIcon(icon, size: 15, color: c),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Text(text, style: context.text.bodySmall?.copyWith(color: c)),
        ),
      ],
    );
  }
}
