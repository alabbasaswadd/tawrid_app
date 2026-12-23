import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:tawrid_app/app/theme/app_spacing.dart';
import 'package:tawrid_app/app/theme/app_tokens_ext.dart';

import 'app_drawer.dart';
import 'app_icon.dart';
import 'circle_icon_button.dart';

// الشريط العلوي الترحيبي — تحية + اسم الجهة في بداية القراءة، وأزرار
// دائرية في الطرف المقابل (سلّة ثم إشعارات مع نقطة غير المقروء).
//
// سطحُه أخضر يمتدّ خلف شريط حالة النظام: مرساةٌ بصرية تقول «هنا تبدأ
// الصفحة» قبل أن يُقرأ فيها حرف، وتجعل هوية العلامة حاضرةً في الشاشة
// التي تُفتح أولاً. ما دونه فاتحٌ كله، فالتباين وحده يرسم الحدّ بلا خطّ.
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
    final t = context.tokens;

    // الشريط أبيضُ المحتوى على أخضر داكن في الوضعين، فأيقونات نظام التشغيل
    // تُقلب فاتحةً دائماً — لا تتبع سطوع الثيم كبقية الشاشة.
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
      ),
      child: Material(
        // اللون على Material لا على Container: يمتدّ خلف حشوة SafeArea
        // فيبتلع شريط الحالة بدل أن يقف تحته بشريطٍ شاحب.
        color: t.headerSurface,
        child: SafeArea(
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
                    const DrawerMenuButton(onBrand: true),
                    const SizedBox(width: AppSpacing.md),
                  ],
                  Expanded(
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        // خطّ الدفاع الثاني: إن لم يتّسع السطران معاً — لأن
                        // مقياس الخط في شجرة الودجت يخالف مقياس المنصّة —
                        // تُسقَط التحية ويبقى الاسم. سطرٌ ناقص أهون من شريط
                        // أحمر مشطوب.
                        final scaler = MediaQuery.textScalerOf(context);
                        final fits =
                            scaler.scale(_contentHeight) <=
                            constraints.maxHeight;

                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            if (fits)
                              Text(
                                greeting,
                                style: context.text.bodySmall?.copyWith(
                                  color: t.onHeaderMuted,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            // اسم صيدلية طويل يلتفّ سطرين فيفيض الشريط.
                            Text(
                              name,
                              style: context.text.titleLarge?.copyWith(
                                color: t.onHeader,
                              ),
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
                      CircleIconButton(
                        icon: AppIcons.bell,
                        onBrand: true,
                        onTap: onNotificationsTap,
                      ),
                      if (hasUnread)
                        PositionedDirectional(
                          end: 2,
                          top: 2,
                          child: Container(
                            width: 10,
                            height: 10,
                            decoration: BoxDecoration(
                              color: t.danger,
                              shape: BoxShape.circle,
                              // حلقةٌ بلون الشريط تفصل النقطة عن حدّ الزرّ
                              // الأبيض الخافت، وإلا التبس الاثنان.
                              border: Border.all(
                                color: t.headerSurface,
                                width: 1.5,
                              ),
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
    this.actions = const [],
    this.showBack = true,
    this.onDark = false,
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

  /// إجراءات في نهاية القراءة — صفر أو واحد أو اثنان. قائمةٌ لا عنصراً
  /// مفرداً: شاشاتٌ تحمل زرَّين (ترتيب وتحديث)، وصفُّها يدوياً في عنصرٍ
  /// واحد كان يعني فجوةً مختلفة في كل شاشة.
  ///
  /// وما فوق اثنين يُجمَع في ورقةٍ سفلية: شريطٌ بثلاثة أزرار يزاحم العنوان
  /// ويصير حقلَ ألغامٍ على إبهامٍ واحد.
  final List<Widget> actions;

  // يُخفي زرّ الرجوع — لشاشةٍ لا مخرج منها إلا بإتمامها (إعادة تعيين كلمة
  // المرور الإجبارية). زرٌّ معطَّل يبقى دائرةً فارغة تُقرأ عطلاً، وإخفاؤه
  // أصدق — ويبدأ العنوان عندها من هامش الصفحة مباشرةً.
  final bool showBack;

  /// الشريط فوق سطحٍ داكن مملوء — معاينة الكاميرا في ماسح الباركود. نصُّه
  /// أبيض وزرُّه دائرةٌ شفّافة بحدٍّ خافت، على نمط [CircleIconButton.onBrand].
  /// بلا هذا كان الماسح يحتفظ بشريط Material خام لأن الأبيض على الأبيض
  /// لا يُرى — فتبقى شاشةٌ واحدة خارج النظام بسببها.
  final bool onDark;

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
    final tk = context.tokens;
    final fg = onDark ? tk.onHeader : cs.onSurface;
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
                color: onDark ? tk.onHeaderFill : cs.surface,
                shape: CircleBorder(
                  side: BorderSide(
                    color: onDark ? tk.onHeaderOutline : cs.outline,
                  ),
                ),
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
                        color: fg,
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
                      style: context.text.titleMedium?.copyWith(color: fg),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (subtitle != null && subtitle!.isNotEmpty)
                      Text(
                        subtitle!,
                        style: context.text.labelSmall?.copyWith(
                          color: onDark ? tk.onHeaderMuted : tk.hint,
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
            for (final action in actions) ...[
              const SizedBox(width: AppSpacing.sm),
              ConstrainedBox(
                constraints: const BoxConstraints(
                  minWidth: AppSizes.iconButton,
                  minHeight: AppSizes.iconButton,
                ),
                child: Center(widthFactor: 1, child: action),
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
