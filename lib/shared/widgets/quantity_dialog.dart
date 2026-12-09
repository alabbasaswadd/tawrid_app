import 'package:flutter/material.dart';
import 'package:tawrid_app/app/theme/app_spacing.dart';
import 'package:tawrid_app/app/theme/app_tokens_ext.dart';
import 'package:tawrid_app/models/bonus_tier.dart';
import 'package:tawrid_app/shared/ui/ui.dart';
import 'package:tawrid_app/shared/utils/bonus_tiers.dart';
import 'package:tawrid_app/shared/utils/money.dart';

/// ورقة سفلية لتحديد الكمية قبل الإضافة إلى السلّة.
///
/// مشتركة بين «بحث الأسعار» و«كاتالوج المستودعات» وتفاصيل العرض: نسختان
/// منها كانتا تفترقان في الكمية الابتدائية وفي وجود سطر التلميح، والفرق
/// يُقرأ تناقضاً لا تنوّعاً. تُعيد الكمية، أو `null` إن أُلغيت.
///
/// **ورقةٌ لا حوار منبثق**: الحوار يقفز في وسط الشاشة فيقطع السياق خلفه،
/// ومساحته محدودة فيُزاحم الملخّصَ على ما يتّسع. الورقة تخرج من الحافّة
/// التي ضُغط فيها الزرّ، وتتّسع لما يحتاجه القرار، ويدها قريبة من الإبهام.
///
/// **حين يحمل الصنف شرائح بونص** تصير واعيةً بها: تبدأ من أصغر كمية
/// تستحقّ بونصاً، وتقفز بخطوتها لا بواحد، وتعرض ما سيناله مجاناً عند كل
/// كمية. فشريحة ‎(10+2)‎ تبدأ من ‎10‎ وتقفز إلى ‎20‎ — بدل أن تبدأ من واحد
/// فيضغط ‎+‎ تسعاً ليبلغ عتبةً لا يعلم بها.
///
/// وبلا شرائح تعمل كما كانت: تبدأ من [initialQuantity] وتقفز بواحد.
///
/// القراءة مبنيّة على أربعة صناديق لا على عمودٍ من أسطرٍ متجاورة: مَن
/// الصنف، كم الكمية، ماذا تربح، وما خلاصة ما ستضيفه — والأخير جدولٌ
/// صريح: كم تدفع ثمنه، وكم تستلم، وكم تدفع بالمال.
Future<int?> showQuantityDialog(
  BuildContext context, {
  required String medicineName,
  int initialQuantity = 1,
  String? hint,
  int maxQuantity = 9999,
  List<BonusTier> tiers = const [],
  String unit = 'علبة',
  double? unitPrice,
  String? currency,
  String? warehouseName,
}) {
  // أصغر كمية شراء في السلّم: هي عتبة أوّل بونص، وهي خطوة الزيادة.
  final step = quantityStepFor(tiers);

  final start = tiers.isEmpty
      ? initialQuantity.clamp(1, maxQuantity)
      : step.clamp(1, maxQuantity);

  var qty = start;

  return showModalBottomSheet<int>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setS) {
        final tk = ctx.tokens;
        final cs = ctx.colors;
        final free = freeQuantityFor(tiers, qty.toDouble());
        final next = _nextThreshold(tiers, qty);

        return Container(
          // لوحة المفاتيح ترتفع عند كتابة الكمية يدوياً، فترتفع الورقة معها.
          padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
          decoration: BoxDecoration(
            color: cs.surface,
            borderRadius: const BorderRadius.vertical(
              top: Radius.circular(AppSpacing.x2l),
            ),
            border: Border(top: BorderSide(color: cs.outline)),
          ),
          child: SafeArea(
            top: false,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(ctx).height * 0.88,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // مقبض السحب — علامةٌ أن الورقة تُسحَب لا تُغلق بزرٍّ فقط.
                  Padding(
                    padding: const EdgeInsets.only(top: AppSpacing.sm),
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: cs.outline,
                        borderRadius: BorderRadius.circular(AppRadius.full),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.lg,
                      AppSpacing.md,
                      AppSpacing.lg,
                      0,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            'إضافة إلى السلّة',
                            style: ctx.text.titleMedium,
                          ),
                        ),
                        CircleIconButton(
                          icon: AppIcons.x,
                          size: 18,
                          tooltip: 'إغلاق',
                          onTap: () => Navigator.pop(ctx),
                        ),
                      ],
                    ),
                  ),

                  Flexible(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.lg,
                        AppSpacing.md,
                        AppSpacing.lg,
                        AppSpacing.md,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          // ١ — مَن الصنف: الاسم عنواناً، والمستودع والتلميح
                          // سطراً خافتاً تحته. محاذاةً لبداية القراءة لا
                          // توسيطاً: الأسماء العربية الطويلة تُقرأ أسرع من
                          // حافّةٍ ثابتة.
                          Text(
                            medicineName,
                            style: ctx.text.titleSmall,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          if (warehouseName != null || hint != null) ...[
                            const SizedBox(height: 2),
                            Text(
                              [?warehouseName, ?hint].join(' · '),
                              style: ctx.text.labelSmall?.copyWith(
                                color: tk.hint,
                              ),
                              maxLines: 2,
                            ),
                          ],

                          const SizedBox(height: AppSpacing.md),

                          // ٢ — كم الكمية: التسمية في بداية السطر والمِعداد
                          // في نهايته، داخل إطارٍ يفصله عمّا حوله.
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: AppSpacing.md,
                              vertical: AppSpacing.sm,
                            ),
                            decoration: BoxDecoration(
                              color: cs.surface,
                              borderRadius: BorderRadius.circular(AppRadius.md),
                              border: Border.all(color: cs.outline),
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text('الكمية',
                                          style: ctx.text.bodyMedium),
                                      if (step > 1)
                                        Text(
                                          'تزيد وتنقص بـ $step',
                                          style: ctx.text.labelSmall?.copyWith(
                                            color: tk.hint,
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: AppSpacing.sm),
                                QuantityStepper(
                                  value: '$qty',
                                  onDecrement: qty > 1
                                      ? () => setS(() {
                                          // النزول بالخطوة نفسها، وأدناه
                                          // واحد لا صفر.
                                          qty = (qty - step)
                                              .clamp(1, maxQuantity);
                                        })
                                      : null,
                                  onIncrement: qty < maxQuantity
                                      ? () => setS(() {
                                          qty = (qty + step)
                                              .clamp(1, maxQuantity);
                                        })
                                      : null,
                                  // الكتابة اليدوية تبقى حرّة: الخطوة
                                  // اقتراحٌ لا قيد.
                                  onValueChanged: (v) =>
                                      setS(() => qty = v.clamp(1, maxQuantity)),
                                  onLiveChanged: (v) =>
                                      setS(() => qty = v.clamp(1, maxQuantity)),
                                ),
                              ],
                            ),
                          ),

                          // ٣ — ماذا تربح: كلّ ما يخصّ البونص في صندوقٍ
                          // ذهبيّ واحد — المستحقّ الآن، والعتبة التالية،
                          // ثمّ سلّم العرض كاملاً.
                          if (tiers.isNotEmpty) ...[
                            const SizedBox(height: AppSpacing.sm),
                            Container(
                              padding: const EdgeInsets.all(AppSpacing.md),
                              decoration: BoxDecoration(
                                color: tk.goldSurface,
                                borderRadius:
                                    BorderRadius.circular(AppRadius.md),
                                border: Border.all(color: tk.gold),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      AppIcon(
                                        AppIcons.gift,
                                        size: 18,
                                        color:
                                            free > 0 ? tk.goldStrong : tk.hint,
                                      ),
                                      const SizedBox(width: AppSpacing.sm),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            // محسوبٌ بنفس حاسبة الخادم، فلا
                                            // يختلف الموعود عن المسلَّم.
                                            Text(
                                              free > 0
                                                  ? 'تحصل على '
                                                      '${formatQuantityWithUnit(free, unit)} '
                                                      'مجاناً'
                                                  : 'لا بونص عند هذه الكمية',
                                              style:
                                                  ctx.text.titleSmall?.copyWith(
                                                color: free > 0
                                                    ? tk.goldStrong
                                                    : tk.hint,
                                              ),
                                            ),
                                            if (next != null)
                                              Text(
                                                'أضف ${next - qty} لتبلغ $next '
                                                'فتحصل على '
                                                '${formatQuantity(freeQuantityFor(tiers, next.toDouble()))}',
                                                style: ctx.text.labelSmall
                                                    ?.copyWith(
                                                  color: tk.goldStrong,
                                                ),
                                              ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: AppSpacing.sm),
                                  Divider(height: 1, color: tk.gold),
                                  const SizedBox(height: AppSpacing.sm),
                                  Text(
                                    'سلّم العرض',
                                    style: ctx.text.labelSmall
                                        ?.copyWith(color: tk.hint),
                                  ),
                                  const SizedBox(height: AppSpacing.xs),
                                  // السلّم كاملاً — ليقرّر الصيدلي عن علم.
                                  Wrap(
                                    spacing: AppSpacing.xs,
                                    runSpacing: AppSpacing.xs,
                                    children: [
                                      for (final t in tiers)
                                        BonusBadge(
                                            label: t.label, compact: true),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ],

                          // ٤ — ملخّص الإضافة: آخر ما يُقرأ قبل الضغط. جدولٌ
                          // صريح لا سطرُ إجماليٍّ وحيد — «تستلم ١٢ وتدفع ثمن
                          // ١٠» هو بيت القصيد في عرض بونص، وتركُه ضمنياً
                          // يجعل الصيدلي يحسبه في رأسه.
                          const SizedBox(height: AppSpacing.md),
                          _Summary(
                            qty: qty,
                            free: free,
                            unit: unit,
                            unitPrice: unitPrice,
                            currency: currency,
                          ),
                        ],
                      ),
                    ),
                  ),

                  // الإجراءان ثابتان أسفل الورقة — لا يهربان مع التمرير.
                  Container(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.lg,
                      AppSpacing.md,
                      AppSpacing.lg,
                      AppSpacing.lg,
                    ),
                    decoration: BoxDecoration(
                      border: Border(top: BorderSide(color: cs.outline)),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: AppButton(
                            label: 'إلغاء',
                            variant: AppButtonVariant.outline,
                            onPressed: () => Navigator.pop(ctx),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          flex: 2,
                          child: AppButton(
                            label: 'أضف للسلة',
                            onPressed: () => Navigator.pop(ctx, qty),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    ),
  );
}

// ملخّص ما سيُضاف: ثلاثة أسطر كمية ثم سطر مال. يسقط سطر البونص حين لا
// بونص، ويسقط سطر المال حين لا سعر وحدة — فلا يبقى سطرٌ بقيمةٍ صفرية
// يُقرأ خطأً في الحساب.
class _Summary extends StatelessWidget {
  const _Summary({
    required this.qty,
    required this.free,
    required this.unit,
    this.unitPrice,
    this.currency,
  });

  final int qty;
  final double free;
  final String unit;
  final double? unitPrice;
  final String? currency;

  @override
  Widget build(BuildContext context) {
    final cs = context.colors;
    final tk = context.tokens;
    final hasBonus = free > 0;
    final hasPrice = unitPrice != null && currency != null;

    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: tk.surfaceAlt,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: cs.outline),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: Text(
              'ملخّص الإضافة',
              style: context.text.labelMedium?.copyWith(color: tk.hint),
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          _row(context, 'تدفع ثمن', formatQuantityWithUnit(qty, unit)),
          if (hasBonus) ...[
            const SizedBox(height: AppSpacing.xs),
            _row(
              context,
              'بونص مجاني',
              formatQuantityWithUnit(free, unit),
              color: tk.goldStrong,
            ),
            const SizedBox(height: AppSpacing.xs),
            _row(
              context,
              'تستلم فعلياً',
              formatQuantityWithUnit(qty + free, unit),
              strong: true,
            ),
          ],
          if (hasPrice) ...[
            const SizedBox(height: AppSpacing.sm),
            Divider(height: 1, color: cs.outline),
            const SizedBox(height: AppSpacing.sm),
            Row(
              children: [
                Expanded(
                  child: Text('الإجمالي', style: context.text.titleSmall),
                ),
                Text(
                  formatMoneyWith(unitPrice! * qty, currency!),
                  style: context.priceBrandStyle,
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _row(
    BuildContext context,
    String label,
    String value, {
    Color? color,
    bool strong = false,
  }) {
    final tk = context.tokens;
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: context.text.bodySmall?.copyWith(color: tk.hint),
          ),
        ),
        Text(
          value,
          style: strong
              ? context.text.titleSmall?.copyWith(color: color)
              : context.text.bodyMedium?.copyWith(color: color),
        ),
      ],
    );
  }
}

/// أقرب كمية أعلى يزيد عندها البونص — أو `null` إن لم تعد الزيادة تنفع.
///
/// تُفحَص الكميات صعوداً بخطوةٍ واحدة حتى حدٍّ معقول: السلالم الحقيقية
/// عتباتُها صغيرة، والبحث بلا حدّ يجمّد الواجهة على سلّمٍ شاذّ.
int? _nextThreshold(List<BonusTier> tiers, int qty) {
  if (tiers.isEmpty) return null;

  final current = freeQuantityFor(tiers, qty.toDouble());
  final biggest = tiers
      .map((t) => t.buyQuantity.round())
      .fold<int>(1, (a, b) => a > b ? a : b);

  for (var q = qty + 1; q <= qty + biggest; q++) {
    if (freeQuantityFor(tiers, q.toDouble()) > current) return q;
  }
  return null;
}
