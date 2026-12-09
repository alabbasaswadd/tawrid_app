import 'package:flutter/material.dart';
import 'package:tawrid_app/app/theme/app_spacing.dart';
import 'package:tawrid_app/app/theme/app_tokens_ext.dart';
import 'package:tawrid_app/shared/ui/ui.dart';

// قائمة مناطق التغطية — مطويّةٌ افتراضياً.
//
// مستودعٌ يخدم مئتي منطقة يملأ بأسمائها نصف الشاشة، فيُدفع ما بعدها —
// الأصناف والسعر، وهي سبب فتح الشاشة — تحت الطيّة. ثلاثةٌ تكفي للدلالة
// على النطاق، والبقية خلف سطرٍ يُضغط لمن يريد التحقّق من منطقته.
//
// مشتركة بين تفاصيل العرض عند الصيدلي وعند المستودع: البيانات واحدة
// والمشكلة واحدة، ويختلفان في البادئة وحدها.
class CoverageText extends StatefulWidget {
  const CoverageText({
    required this.labels,
    required this.prefix,
    this.emptyText,
    this.style,
    super.key,
  });

  final List<String> labels;

  /// ما يسبق الأسماء — «يغطي: » أو «المناطق المستهدفة: ».
  final String prefix;

  /// نصٌّ بديل حين لا مناطق محدّدة. يُغفَل فلا يُعرض شيء.
  final String? emptyText;

  /// طراز النصّ. الافتراضي «نص مساعد» بلون ثانوي.
  final TextStyle? style;

  /// ما يُعرض مطوياً — ثلاثة أسماء تدلّ على النطاق بلا أن تَحجب.
  static const int _collapsedCount = 3;

  @override
  State<CoverageText> createState() => _CoverageTextState();
}

class _CoverageTextState extends State<CoverageText> {
  bool _expanded = false;

  /// «ومنطقة أخرى» · «ومنطقتان أخريان» · «و٥ مناطق أخرى» · «و١٢ منطقة أخرى»
  /// — الرقم وحده بلا تمييزٍ صحيح يُقرأ ركيكاً في سطرٍ عربي.
  static String _moreLabel(int n) => switch (n) {
    1 => 'ومنطقة أخرى',
    2 => 'ومنطقتان أخريان',
    _ when n <= 10 => 'و$n مناطق أخرى',
    _ => 'و$n منطقة أخرى',
  };

  @override
  Widget build(BuildContext context) {
    final cs = context.colors;
    final tk = context.tokens;
    final base =
        widget.style ?? context.text.bodySmall?.copyWith(color: tk.hint);

    final all = widget.labels;
    if (all.isEmpty) {
      final empty = widget.emptyText;
      return empty == null
          ? const SizedBox.shrink()
          : Text(empty, style: base);
    }

    final hidden = all.length - CoverageText._collapsedCount;
    final shown =
        _expanded ? all : all.take(CoverageText._collapsedCount).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('${widget.prefix}${shown.join(' · ')}', style: base),
        if (hidden > 0) ...[
          const SizedBox(height: AppSpacing.xs),
          InkWell(
            onTap: () => setState(() => _expanded = !_expanded),
            borderRadius: BorderRadius.circular(AppRadius.sm),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    _expanded ? 'إخفاء المناطق' : _moreLabel(hidden),
                    style: context.text.labelSmall?.copyWith(
                      color: cs.primary,
                    ),
                  ),
                  const SizedBox(width: 2),
                  AppIcon(
                    _expanded ? AppIcons.chevronUp : AppIcons.chevronDown,
                    size: 14,
                    color: cs.primary,
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}
