import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:tawrid_app/app/theme/app_spacing.dart';
import 'package:tawrid_app/app/theme/app_tokens_ext.dart';

import 'app_drawer.dart';
import 'app_icon.dart';

// الشريط العلوي الترحيبي (Figma: شريط علوي/ترحيب) — تحية + اسم الجهة في
// بداية القراءة، وزر إشعارات دائري في الطرف المقابل مع نقطة غير المقروء.
class WelcomeTopBar extends StatelessWidget implements PreferredSizeWidget {
  const WelcomeTopBar({
    required this.greeting,
    required this.name,
    this.onNotificationsTap,
    this.hasUnread = false,
    this.actions = const [],
    this.trailingAction,
    super.key,
  });

  final String greeting;
  final String name;
  final VoidCallback? onNotificationsTap;
  final bool hasUnread;

  /// إجراءات تسبق زرّ الإشعارات (السلّة وما شابهها).
  final List<Widget> actions;

  /// عنصر يظهر بعد زرّ الإشعارات — أقصى اليسار في RTL (مثل زر المحادثات).
  final Widget? trailingAction;

  /// سطرا الشريط بمقياس الخط الافتراضي: «نص مساعد» ١٤/٢٠ فوق «عنوان قسم»
  /// ٢٠/٢٨ = ٤٨، وحشوٌ رأسي ١٢ من الطرفين — مجموعها ٧٢.
  static const double _contentHeight = 20 + 28;
  static const double _verticalPadding = AppSpacing.md;

  // الارتفاع يتبع تكبير خطّ النظام. تثبيته على ٦٨ كان يعني صفر هامش عند
  // المقياس الافتراضي، فأي تكبير — ومنه إعداد حجم الخط في المتصفح —
  // يُفيض السطرين. والحشوة لا تكبر: النصّ وحده هو ما يكبر.
  @override
  Size get preferredSize {
    final view = WidgetsBinding.instance.platformDispatcher.views.firstOrNull;
    final scaler = view == null
        ? TextScaler.noScaling
        : MediaQueryData.fromView(view).textScaler;
    return Size.fromHeight(scaler.scale(_contentHeight) + _verticalPadding * 2);
  }

  @override
  Widget build(BuildContext context) {
    final cs = context.colors;
    final t = context.tokens;
    return SafeArea(
      bottom: false,
      // سقفٌ للتكبير: فوق ١٫٦ لا يتّسع السطر الواحد للاسم مهما فعلنا،
      // والشريط عنصر هيكلٍ ثابت الارتفاع لا نصّ مقروء طويلاً.
      child: MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.6,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.page,
            vertical: _verticalPadding,
          ),
          child: Row(
            children: [
            if (AppDrawerScope.isAvailable(context)) ...[
              const DrawerMenuButton(),
              const SizedBox(width: AppSpacing.md),
            ],
              Expanded(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    // خطّ الدفاع الثاني: إن لم يتّسع السطران معاً — لأن مقياس
                    // الخط في شجرة الودجت يخالف مقياس المنصّة — تُسقَط التحية
                    // ويبقى الاسم. سطرٌ ناقص أهون من شريط أحمر مشطوب.
                    final scaler = MediaQuery.textScalerOf(context);
                    final fits =
                        scaler.scale(_contentHeight) <= constraints.maxHeight;

                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        if (fits)
                          Text(
                            greeting,
                            style: context.text.bodySmall,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        // اسم صيدلية طويل يلتفّ سطرين فيفيض الشريط ارتفاعاً.
                        Text(
                          name,
                          style: context.text.titleLarge,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    );
                  },
                ),
              ),
              for (final action in actions) ...[
                action,
                const SizedBox(width: AppSpacing.sm),
              ],
              Stack(
                children: [
                  Material(
                    color: cs.surface,
                    shape: const CircleBorder(),
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: onNotificationsTap,
                      child: SizedBox(
                        width: 40,
                        height: 40,
                        child: Center(
                          child: AppIcon(
                            AppIcons.bell,
                            size: 20,
                            color: cs.onSurface,
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (hasUnread)
                    PositionedDirectional(
                      end: 2,
                      top: 2,
                      child: Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: t.danger,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                ],
              ),
              if (trailingAction != null) ...[
                const SizedBox(width: AppSpacing.sm),
                trailingAction!,
              ],
            ],
          ),
        ),
      ),
    );
  }
}

// الشريط العلوي للشاشات الداخلية (Figma: شريط علوي/داخلي) —
// زر رجوع دائري في بداية القراءة وعنوان في الوسط وموازن في الطرف الآخر.
class InnerTopBar extends StatelessWidget implements PreferredSizeWidget {
  const InnerTopBar({
    required this.title,
    this.subtitle,
    this.onBack,
    this.leading,
    this.onTitleTap,
    this.trailing,
    this.showBack = true,
    super.key,
  });

  final String title;

  /// سطر ثانٍ خافت تحت العنوان — لسياقٍ يُكمل العنوان ولا يُزاحمه
  /// (المستودع تحت اسم العرض مثلاً). يُغفَل حين يكون null.
  final String? subtitle;

  // الافتراضي: رجوعٌ خطوةً واحدة، وإن لم يكن في المكدّس ما يُرجع إليه
  // (دخولٌ مباشر برابطٍ أو إشعار) فإلى جذر التطبيق — زرٌّ لا يفعل شيئاً
  // أسوأ من زرٍّ غائب.
  final VoidCallback? onBack;

  /// عنصر يحلّ محلّ زرّ الرجوع في بداية القراءة — زرّ القائمة في التبويبات
  /// التي تستعمل هذا الشريط ولا رجوع فيها.
  final Widget? leading;

  /// يجعل العنوان مدخلاً إلى صاحبه — اسم المستودع في رأس المحادثة يفتح
  /// ملفه مثلاً. يُغفَل حين يكون null فيبقى العنوان نصّاً.
  final VoidCallback? onTitleTap;

  // عنصر اختياري مكان الموازن (مثل زر إجراء).
  final Widget? trailing;

  // يُخفي زرّ الرجوع — لشاشةٍ لا مخرج منها إلا بإتمامها (إعادة تعيين كلمة
  // المرور الإجبارية). زرٌّ معطَّل يبقى دائرةً فارغة تُقرأ عطلاً، وإخفاؤه
  // أصدق — ويبدأ العنوان عندها من هامش الصفحة مباشرةً.
  final bool showBack;

  // ٦٠ تكفي سطرَ عنوانٍ وحده: حشوٌ رأسيّ ٢٠ يترك ٤٠ للمحتوى، والعنوان
  // ٢٦. ومع سطرٍ فرعي (١٨) يصير المطلوب ٤٤ فيفيض الشريط بشريطٍ مشطوب —
  // فيرتفع إلى ٧٢ متى وُجد السطر الثاني.
  @override
  Size get preferredSize =>
      Size.fromHeight(subtitle != null && subtitle!.isNotEmpty ? 72 : 60);

  // الجذر '/' يعيد توجيهه الموجِّه إلى رئيسية الجهة حسب الجلسة، فلا يحتاج
  // هذا المكوّن أن يعرف أصيدليةٌ هي أم مستودع.
  static void _back(BuildContext context) =>
      context.canPop() ? context.pop() : context.go('/');

  @override
  Widget build(BuildContext context) {
    final cs = context.colors;
    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.lg,
          vertical: 10,
        ),
        child: Row(
          children: [
            // الزرّ في بداية القراءة، والعنوان ملاصقٌ له — لا موازنَ في
            // الطرف الآخر ولا توسيط: العين تبدأ من حيث يبدأ السطر.
            if (leading != null) ...[
              leading!,
              const SizedBox(width: AppSpacing.md),
            ] else if (showBack) ...[
              Material(
                color: cs.surface,
                shape: CircleBorder(side: BorderSide(color: cs.outline)),
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: onBack ?? () => _back(context),
                  child: SizedBox(
                    width: AppSizes.iconButton,
                    height: AppSizes.iconButton,
                    child: Center(
                      child: AppIcon(
                        AppIcons.chevronBackRtl,
                        size: 20,
                        color: cs.onSurface,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.md),
            ],
            Expanded(
              child: _TappableTitle(
                onTap: onTitleTap,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      style: context.text.titleMedium,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (subtitle != null && subtitle!.isNotEmpty)
                      Text(
                        subtitle!,
                        style: context.text.labelSmall?.copyWith(
                          color: context.tokens.hint,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                  ],
                ),
              ),
            ),
            // لا موازن: الخانة تظهر حين تحمل عنصراً فقط، وتتّسع لنصٍّ
            // («التعليقات») بدل أن تقصّه.
            if (trailing != null) ...[
              const SizedBox(width: AppSpacing.sm),
              ConstrainedBox(
                constraints: const BoxConstraints(
                  minWidth: AppSizes.iconButton,
                  minHeight: AppSizes.iconButton,
                ),
                child: Center(widthFactor: 1, child: trailing),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// يلفّ العنوان بمنطقة ضغط حين يكون له وجهة، ويُمرّره كما هو حين لا وجهة
// له — فلا يُضاف أثر ضغطٍ لعنوانٍ لا يستجيب.
class _TappableTitle extends StatelessWidget {
  const _TappableTitle({required this.child, this.onTap});

  final Widget child;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    if (onTap == null) return child;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadius.sm),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
        child: child,
      ),
    );
  }
}
