import 'package:flutter/material.dart';
import 'package:tawrid_app/app/theme/app_spacing.dart';
import 'package:tawrid_app/app/theme/app_tokens_ext.dart';
import 'package:tawrid_app/models/supply_order_models.dart';
import 'package:tawrid_app/shared/ui/ui.dart';
import 'package:tawrid_app/shared/utils/money.dart';

enum OrderDiffKind { added, removed, changed }

/// سطرٌ واحد في ملخّص التعديل: ما الصنف وما الذي تغيّر فيه.
typedef OrderDiff = ({OrderDiffKind kind, String name, String detail});

/// الفرق بين أصناف الطلبية وما اقترحه المستودع. ما لم يتغيّر لا يُذكر:
/// الصيدلي يقرّر في الفرق لا في عشرين سطراً يعرفها.
List<OrderDiff> diffOrderItems(
  List<SupplyOrderItem> current,
  List<SupplyOrderItem> proposed,
  String currency,
) {
  bool same(SupplyOrderItem a, SupplyOrderItem b) =>
      a.medicineName == b.medicineName && a.catalogItemId == b.catalogItemId;
  String qty(SupplyOrderItem i) => '${formatQuantity(i.quantity)} ${i.unit}';
  String price(SupplyOrderItem i) => i.agreedUnitPrice == null
      ? 'بلا سعر'
      : formatMoneyWith(i.agreedUnitPrice!, currency);
  String percent(SupplyOrderItem i) =>
      '${formatQuantity(i.discountPercentage ?? 0)}٪';

  final rest = [...proposed];
  final diffs = <OrderDiff>[];
  for (final old in current) {
    final at = rest.indexWhere((i) => same(i, old));
    if (at == -1) {
      diffs.add((
        kind: OrderDiffKind.removed,
        name: old.medicineName,
        detail: 'حُذف (${qty(old)})',
      ));
      continue;
    }
    final now = rest.removeAt(at);
    final changes = [
      if (old.quantity != now.quantity || old.unit != now.unit)
        'الكمية: ${qty(old)} ← ${qty(now)}',
      if (old.freeUnits != now.freeUnits)
        'البونص: ${formatQuantity(old.freeUnits)} ← ${formatQuantity(now.freeUnits)}',
      if (old.agreedUnitPrice != now.agreedUnitPrice)
        'السعر: ${price(old)} ← ${price(now)}',
      if ((old.discountPercentage ?? 0) != (now.discountPercentage ?? 0))
        'الحسم: ${percent(old)} ← ${percent(now)}',
    ];
    if (changes.isEmpty) continue;
    diffs.add((
      kind: OrderDiffKind.changed,
      name: now.medicineName,
      detail: changes.join(' · '),
    ));
  }
  for (final i in rest) {
    diffs.add((
      kind: OrderDiffKind.added,
      name: i.medicineName,
      detail: [
        qty(i),
        price(i),
        if (i.freeUnits > 0) 'بونص ${formatQuantity(i.freeUnits)}',
        if ((i.discountPercentage ?? 0) > 0) 'حسم ${percent(i)}',
      ].join(' · '),
    ));
  }
  return diffs;
}

/// بطاقة التعديل المقترح — للصيدلي بزرَّي القرار، وللمستودع بزرّ السحب.
class OrderProposalCard extends StatelessWidget {
  const OrderProposalCard({
    required this.order,
    this.onAccept,
    this.onReject,
    this.onWithdraw,
    this.busy = false,
    super.key,
  });

  final SupplyOrderDetail order;
  final VoidCallback? onAccept;
  final VoidCallback? onReject;
  final VoidCallback? onWithdraw;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final proposal = order.pendingProposal;
    if (proposal == null) return const SizedBox.shrink();

    final cs = context.colors;
    final tk = context.tokens;
    final forPharmacy = onAccept != null;

    return AppCard(
      color: tk.warningSurface,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            forPharmacy
                ? 'المستودع يقترح تعديلاً على طلبيتك'
                : 'تعديلك بانتظار موافقة الصيدلية',
            style: context.text.titleSmall?.copyWith(color: tk.warning),
          ),
          if (proposal.note != null && proposal.note!.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.xs),
            Text(proposal.note!, style: context.text.bodyMedium),
          ],
          const SizedBox(height: AppSpacing.sm),
          for (final d in diffOrderItems(
            order.items,
            proposal.items,
            order.currency,
          ))
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.sm),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: AppIcon(
                      switch (d.kind) {
                        OrderDiffKind.added => AppIcons.plus,
                        OrderDiffKind.removed => AppIcons.trash,
                        OrderDiffKind.changed => AppIcons.pencil,
                      },
                      size: 15,
                      color: switch (d.kind) {
                        OrderDiffKind.added => tk.success,
                        OrderDiffKind.removed => tk.danger,
                        OrderDiffKind.changed => cs.onSurfaceVariant,
                      },
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(d.name, style: context.text.bodyMedium),
                        Text(d.detail, style: context.text.bodySmall),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          Divider(color: cs.outline),
          Row(
            children: [
              Expanded(
                child: Text(
                  'الإجمالي بعد التعديل',
                  style: context.text.titleSmall,
                ),
              ),
              Text(
                formatMoneyWith(orderNetTotal(proposal.items), order.currency),
                style: context.priceBrandStyle,
              ),
            ],
          ),
          Text(
            'كان ${formatMoneyWith(order.netTotal, order.currency)}',
            style: context.text.bodySmall,
            textAlign: TextAlign.end,
          ),
          if (forPharmacy) ...[
            const SizedBox(height: AppSpacing.md),
            Row(
              children: [
                Expanded(
                  child: AppButton(
                    label: 'موافقة',
                    loading: busy,
                    onPressed: busy ? null : onAccept,
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: AppButton(
                    label: 'رفض التعديل',
                    variant: AppButtonVariant.outline,
                    onPressed: busy ? null : onReject,
                  ),
                ),
              ],
            ),
          ] else if (onWithdraw != null) ...[
            const SizedBox(height: AppSpacing.sm),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: AppButton(
                label: 'سحب التعديل',
                variant: AppButtonVariant.outline,
                compact: true,
                fullWidth: false,
                loading: busy,
                onPressed: busy ? null : onWithdraw,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
