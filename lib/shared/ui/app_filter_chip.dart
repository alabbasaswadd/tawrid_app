import 'package:flutter/material.dart';
import 'package:tawrid_app/app/theme/app_spacing.dart';
import 'package:tawrid_app/app/theme/app_tokens_ext.dart';

import 'app_icon.dart';

// شريحة تصفية سريعة (Figma: شريحة فلتر): غير محددة بسطح أبيض وحد رمادي،
// محددة بتعبئة خضراء، وقابلة للإزالة عبر onRemoved (تضيف أيقونة إغلاق).
class AppFilterChip extends StatelessWidget {
  const AppFilterChip({
    required this.label,
    this.selected = false,
    this.count,
    this.onTap,
    this.onRemoved,
    super.key,
  });

  final String label;
  final bool selected;

  /// عدد العناصر تحت هذه الشريحة — حبّةٌ صغيرة بعد التسمية.
  ///
  /// بدونه يضطرّ المستخدم إلى تبديل الشرائح واحدةً واحدة ليعرف أين
  /// يقع ما يبحث عنه، أو يقرأ سطر عدّادٍ منفصلاً تحتها يقول ما كانت
  /// الشريحة أولى بقوله. والصفر يُعرض ولا يُخفى: «الملغاة ٠» خبرٌ
  /// يمنع الضغطة، وغيابه يدعو إليها.
  final int? count;

  final VoidCallback? onTap;

  // عند تمريره تُعرض الشريحة محددةً مع أيقونة إزالة.
  final VoidCallback? onRemoved;

  @override
  Widget build(BuildContext context) {
    final cs = context.colors;
    final removable = onRemoved != null;
    final filled = selected || removable;
    final fg = filled ? cs.onPrimary : cs.onSurfaceVariant;

    return Material(
      color: filled ? cs.primary : cs.surface,
      shape: StadiumBorder(
        side: filled ? BorderSide.none : BorderSide(color: cs.outline),
      ),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (removable) ...[
                GestureDetector(
                  onTap: onRemoved,
                  child: AppIcon(AppIcons.x, size: AppSpacing.md, color: fg),
                ),
                const SizedBox(width: 6),
              ],
              Text(label, style: context.text.bodySmall?.copyWith(color: fg)),
              if (count != null) ...[
                const SizedBox(width: 6),
                Container(
                  constraints: const BoxConstraints(minWidth: 18),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 5,
                    vertical: 1,
                  ),
                  decoration: BoxDecoration(
                    // على الشريحة المملوءة: بياضٌ شفّاف يُقرأ طبقةً فوق
                    // الأخضر. وعلى الفارغة: سطح الصفحة نفسه — رماديٌّ على
                    // أبيض يفصل الرقم عن التسمية بلا أن يصير شارةَ تنبيه.
                    color: filled
                        ? cs.onPrimary.withValues(alpha: 0.18)
                        : Theme.of(context).scaffoldBackgroundColor,
                    borderRadius: BorderRadius.circular(AppRadius.full),
                  ),
                  child: Text(
                    '$count',
                    textAlign: TextAlign.center,
                    style: context.text.labelSmall?.copyWith(color: fg),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
