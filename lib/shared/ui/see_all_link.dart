import 'package:flutter/material.dart';
import 'package:tawrid_app/app/theme/app_spacing.dart';
import 'package:tawrid_app/app/theme/app_tokens_ext.dart';

import 'app_icon.dart';

// رابط «عرض الكل» — نصٌّ بلون العلامة وشيفرون في نهاية القراءة، يُمرَّر
// في [AppSectionHeader.trailing] حين يكون المعروض عيّنةً من قائمة أطول.
//
// كان معرّفاً أربع مرّات بأربع صياغات تختلف في حجم النصّ والفجوة ومنطقة
// الضغط — والعين تلتقط هذا الاختلاف وإن لم يُسمَّ.
class SeeAllLink extends StatelessWidget {
  const SeeAllLink({required this.onTap, this.label = 'عرض الكل', super.key});

  final VoidCallback onTap;

  /// نصٌّ بديل حين لا يكون المقصود «الكل» («كل الطلبات» مثلاً).
  final String label;

  @override
  Widget build(BuildContext context) {
    final cs = context.colors;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadius.sm),
      child: Padding(
        // حشوةٌ صغيرة تُوسّع منطقة الضغط دون أن تزحزح النصّ عن محاذاته.
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.xs,
          vertical: 2,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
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
