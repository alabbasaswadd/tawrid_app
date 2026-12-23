import 'package:flutter/material.dart';
import 'package:tawrid_app/app/theme/app_spacing.dart';
import 'package:tawrid_app/app/theme/app_tokens_ext.dart';

import 'app_icon.dart';

// بلاطة قسم — مدخلٌ إلى شاشة، بتشريحٍ واحدٍ لا يتغيّر:
//
//   ┌──────────────────────────┐
//   │  ‹              ▢ أيقونة │   الأيقونة عند بداية القراءة،
//   │                          │   والشيفرون عند نهايتها.
//   │              اسم القسم   │
//   │        سطر شرح اختياري   │
//   └──────────────────────────┘
//
// ثبات التشريح هو الفائدة كلّها: حين تقع الأيقونة في الموضع نفسه من كل
// بلاطة، تتعلّم العين مسحَ الشبكة بالشكل وحده فلا تقرأ إلا ما تبحث عنه.
// ولهذا تُمنَع البلاطة من حمل شارةٍ أو عدّادٍ أو لونٍ خاص: استثناءٌ واحد
// يُبطل القاعدة ويعيد العين إلى القراءة سطراً سطراً.
//
// الأيقونة خضراء على مربّعٍ فاتح لا بيضاء على مربّعٍ أخضر: المربّع الممتلئ
// يسحب الانتباه إلى نفسه، وفي شبكةٍ من ستّ بلاطات تصير ستّ بقعٍ داكنة
// تتزاحم على العين بدل أن تقود إليها.
class SectionTile extends StatelessWidget {
  const SectionTile({
    required this.icon,
    required this.label,
    required this.onTap,
    this.subtitle,
    super.key,
  });

  final AppIcons icon;
  final String label;

  /// سطرٌ يقول ما وراء البلاطة حين لا يكفي اسمها. يُغفَل فتعلو التسمية.
  final String? subtitle;

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = context.colors;
    final tk = context.tokens;

    return Material(
      color: cs.surface,
      borderRadius: BorderRadius.circular(AppRadius.lg),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        child: Ink(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.lg),
            border: Border.all(color: cs.outline),
          ),
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: tk.brandSurface,
                      borderRadius: BorderRadius.circular(AppRadius.md),
                    ),
                    child: Center(
                      child: AppIcon(icon, size: 22, color: cs.primary),
                    ),
                  ),
                  const Spacer(),
                  // شيفرونٌ خافت: علامةُ «هنا طريق» لا زرٌّ يُضغط وحده —
                  // البلاطة كلّها هي منطقة الضغط.
                  AppIcon(
                    AppIcons.chevronForwardRtl,
                    size: 14,
                    color: tk.hint.withValues(alpha: 0.55),
                  ),
                ],
              ),
              const Spacer(),
              const SizedBox(height: AppSpacing.sm),
              Text(
                label,
                style: context.text.titleSmall,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              if (subtitle != null) ...[
                const SizedBox(height: 2),
                Text(
                  subtitle!,
                  style: context.text.labelSmall?.copyWith(
                    color: tk.hint,
                    height: 1.35,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

// شبكة البلاطات — عمودان في الهاتف، وثلاثة حين يتّسع العرض.
//
// تعيش داخل ListView فلا تمرّر بنفسها، ولا تحمل حشوةً أفقية: هامش الصفحة
// من القائمة الحاضنة وحدها كي تستوي حافّتها مع ما فوقها وما تحتها.
class SectionGrid extends StatelessWidget {
  const SectionGrid({required this.tiles, super.key});

  final List<SectionTile> tiles;

  // مقاسات تشريح البلاطة — مصدرٌ واحد يقرأ منه حسابُ الارتفاع وما يُرسَم.
  static const double _iconBox = 44;
  static const double _labelLine = 22; // titleSmall ١٦/٢٢
  static const double _subtitleLine = 18; // labelSmall ١٣/١٨

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        // عمودٌ ثالث لا يُضاف إلا حين يبقى لكل بلاطة عرضٌ معقول: ثلاثة
        // أعمدة في هاتفٍ ضيّق تعني تسمياتٍ مقصوصة.
        final columns = constraints.maxWidth >= 560 ? 3 : 2;
        final width =
            (constraints.maxWidth - AppSpacing.md * (columns - 1)) / columns;

        // الارتفاع يُحسب ولا يُفترض: GridView يفرض نسبةً ثابتة، فبلاطةٌ
        // بنسبةٍ صلبة تفيض بشريطٍ مشطوب أوّلَ ما يكبّر المستخدم خطّ نظامه.
        // الحشو والأيقونة لا يكبران — النصّ وحده هو ما يكبر.
        // سطر الشرح يُحجَز مكانه للشبكة كلّها متى حملَته بلاطةٌ واحدة، وإلا
        // اختلفت الارتفاعات. والأغلب ألّا يُحمَل: التسمية القصيرة وحدها هي
        // ما يجعل الشبكة تُمسَح بنظرة.
        final hasSubtitle = tiles.any((t) => t.subtitle != null);

        final scaler = MediaQuery.textScalerOf(context);
        final height =
            AppSpacing.md * 2 + // الحشو
            _iconBox +
            AppSpacing.sm +
            scaler.scale(_labelLine * 2) + // سطرا التسمية
            (hasSubtitle ? 2 + scaler.scale(_subtitleLine * 2) : 0);

        return GridView.count(
          crossAxisCount: columns,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          padding: EdgeInsets.zero,
          mainAxisSpacing: AppSpacing.md,
          crossAxisSpacing: AppSpacing.md,
          // الارتفاع واحدٌ لكل البلاطات عمداً: شبكةٌ بارتفاعاتٍ مختلفة
          // تُقرأ قائمةً مكسورة لا شبكة.
          childAspectRatio: width / height,
          children: tiles,
        );
      },
    );
  }
}
