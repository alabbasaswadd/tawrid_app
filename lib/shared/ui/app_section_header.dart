import 'package:flutter/material.dart';
import 'package:tawrid_app/app/theme/app_spacing.dart';
import 'package:tawrid_app/app/theme/app_tokens_ext.dart';

import 'app_icon.dart';

// ترويسة قسم موحّدة — شريط ذهبي قصير في بداية القراءة، ثم العنوان،
// وإجراء جانبي اختياري في نهايتها.
//
// الشريط ليس زينة: العناوين في صفحةٍ طويلة تذوب بين البطاقات لأن وزنها
// وحده يميّزها، فيمرّ القارئ عليها دون أن يرى أين انتهى قسمٌ وبدأ آخر.
// علامةٌ لونية صغيرة عند حافّة النصّ تُرى قبل أن يُقرأ الحرف، فتصير
// الصفحة أقساماً بالنظر لا بالقراءة.
class AppSectionHeader extends StatelessWidget {
  const AppSectionHeader({
    required this.title,
    this.icon,
    this.trailing,
    this.subtitle,
    super.key,
  });

  final String title;

  /// أيقونة تسبق العنوان — تُغني عن الشريط حين تُمرَّر.
  final AppIcons? icon;

  final Widget? trailing;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final tk = context.tokens;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            if (icon != null) ...[
              AppIcon(icon!, size: 18, color: context.colors.primary),
              const SizedBox(width: AppSpacing.sm),
            ] else ...[
              Container(
                width: 3,
                height: 16,
                decoration: BoxDecoration(
                  color: tk.gold,
                  borderRadius: BorderRadius.circular(AppRadius.full),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
            ],
            Expanded(child: Text(title, style: context.text.titleSmall)),
            ?trailing,
          ],
        ),
        if (subtitle != null) ...[
          const SizedBox(height: 2),
          // يُزاح بعرض الشريط وفجوته فيبدأ تحت العنوان لا تحت العلامة.
          Padding(
            padding: const EdgeInsetsDirectional.only(start: 3 + AppSpacing.sm),
            child: Text(subtitle!, style: context.text.bodySmall),
          ),
        ],
      ],
    );
  }
}
