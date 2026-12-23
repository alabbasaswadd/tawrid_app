import 'package:flutter/material.dart';
import 'package:tawrid_app/app/theme/app_spacing.dart';
import 'package:tawrid_app/app/theme/app_tokens_ext.dart';

import 'app_icon.dart';

// بطاقة الحالة — السطر الأول الذي تقع عليه العين تحت الشريط العلوي.
//
// تجيب سؤالاً واحداً: «ما الذي ينتظرني الآن؟». سطحٌ أخضر يُكمل الشريط
// فوقه فيُقرآن كتلةً واحدة، وما تحتها فاتحٌ كله — فلا يحتاج المستخدم أن
// يقرأ ليعرف من أين يبدأ.
//
// بطاقةٌ واحدة لا أكثر في الشاشة: ثلاث بطاقات حالة تساوي صفراً، إذ تعود
// العين تمسح من جديد بحثاً عن الأهمّ. وحين لا شيء ينتظر، تقول ذلك صراحةً
// ([tone] الهادئة) بدل أن تغيب فتترك فجوةً تُقرأ عطلاً.
//
// تحلّ محلّ ثلاثة مكوّنات كانت تؤدّي المعنى نفسه بثلاثة أشكال: شريط
// تنبيه الصيدلية، وشريحة «قيد التجهيز» وتنبيه انتهاء العروض في المستودع.
class StatusHeroCard extends StatelessWidget {
  const StatusHeroCard({
    required this.icon,
    required this.title,
    this.subtitle,
    this.footnote,
    this.badge,
    this.tone = StatusHeroTone.calm,
    this.progress,
    this.actionIcon,
    this.onActionTap,
    this.onTap,
    super.key,
  });

  /// أيقونة الموضوع — في مربّعها عند بداية القراءة.
  final AppIcons icon;

  final String title;

  /// سطرٌ يشرح العنوان — «اضغط لتتبّع مراحل التسليم» وما شابه.
  final String? subtitle;

  /// سطر القاع عند بداية القراءة، تسبقه نقطة الحالة الملوّنة.
  final String? footnote;

  /// شارة القاع عند نهاية القراءة — كلمةٌ واحدة تلخّص الحالة.
  final String? badge;

  /// لون نقطة الحالة والشارة. لا يغيّر لون البطاقة نفسها: الخضرةُ هي
  /// الهوية، والحالةُ نقطةٌ فيها لا صبغةٌ لها.
  final StatusHeroTone tone;

  /// شريط تقدّم ذهبي بين الرأس والقاع — من ٠ إلى ١، ويُغفَل حين null.
  final double? progress;

  /// أيقونة الزرّ الدائري عند نهاية القراءة أعلى البطاقة (تحديث مثلاً).
  final AppIcons? actionIcon;
  final VoidCallback? onActionTap;

  /// وجهةُ البطاقة كلّها عند الضغط. تُغفَل فتصير البطاقة لوحةَ حالةٍ تُقرأ.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final tk = context.tokens;

    final card = Ink(
      decoration: BoxDecoration(
        color: tk.headerElevated,
        borderRadius: BorderRadius.circular(AppRadius.lg),
      ),
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: tk.onHeaderFill,
                  borderRadius: BorderRadius.circular(AppRadius.md),
                ),
                child: Center(
                  child: AppIcon(icon, size: 22, color: tk.onHeader),
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      style: context.text.titleMedium?.copyWith(
                        color: tk.onHeader,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        subtitle!,
                        style: context.text.labelSmall?.copyWith(
                          color: tk.onHeaderMuted,
                          height: 1.4,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ],
                ),
              ),
              if (actionIcon != null) ...[
                const SizedBox(width: AppSpacing.sm),
                _HeroCircleButton(icon: actionIcon!, onTap: onActionTap),
              ],
            ],
          ),

          if (progress != null) ...[
            const SizedBox(height: AppSpacing.lg),
            ClipRRect(
              borderRadius: BorderRadius.circular(AppRadius.full),
              child: LinearProgressIndicator(
                value: progress!.clamp(0.0, 1.0),
                minHeight: 6,
                backgroundColor: tk.onHeaderFill,
                // الذهبي لا يظهر إلا هنا وفي شارة البونص: لمعةٌ واحدة في
                // الشاشة تبقى لمعة، واثنتان تصيران زخرفة.
                valueColor: AlwaysStoppedAnimation(tk.gold),
              ),
            ),
          ],

          if (footnote != null || badge != null) ...[
            const SizedBox(height: AppSpacing.md),
            Row(
              children: [
                if (footnote != null) ...[
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: _toneColor(context),
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Text(
                      footnote!,
                      style: context.text.labelSmall?.copyWith(
                        color: tk.onHeaderMuted,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ] else
                  const Spacer(),
                if (badge != null) ...[
                  const SizedBox(width: AppSpacing.sm),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.md,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: tk.onHeaderFill,
                      borderRadius: BorderRadius.circular(AppRadius.full),
                    ),
                    child: Text(
                      badge!,
                      style: context.text.labelSmall?.copyWith(
                        color: tk.onHeader,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ],
      ),
    );

    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(AppRadius.lg),
      child: onTap == null
          ? card
          : InkWell(
              onTap: onTap,
              borderRadius: BorderRadius.circular(AppRadius.lg),
              child: card,
            ),
    );
  }

  Color _toneColor(BuildContext context) {
    final tk = context.tokens;
    return switch (tone) {
      StatusHeroTone.calm => tk.onHeaderMuted,
      StatusHeroTone.good => tk.onHeaderGood,
      StatusHeroTone.busy => tk.onHeaderBusy,
      StatusHeroTone.urgent => tk.onHeaderUrgent,
    };
  }
}

/// حالة البطاقة — تُلوّن نقطة القاع وحدها.
enum StatusHeroTone {
  /// لا شيء ينتظر.
  calm,

  /// كل شيء يسير كما يجب (طلبٌ في طريقه).
  good,

  /// عملٌ ينتظر قراراً.
  busy,

  /// ما يفوت وقته إن أُهمل.
  urgent,
}

// زرٌّ دائري داخل البطاقة الخضراء — ٣٦ لا ٤٠ كي لا يزاحم مربّع الأيقونة
// في الطرف المقابل على ارتفاع السطر نفسه.
class _HeroCircleButton extends StatelessWidget {
  const _HeroCircleButton({required this.icon, this.onTap});

  final AppIcons icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final tk = context.tokens;
    return Material(
      color: tk.onHeaderFill,
      shape: CircleBorder(side: BorderSide(color: tk.onHeaderOutline)),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(
          width: 36,
          height: 36,
          child: Center(child: AppIcon(icon, size: 18, color: tk.onHeader)),
        ),
      ),
    );
  }
}
