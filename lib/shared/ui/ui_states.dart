import 'package:flutter/material.dart';
import 'package:tawrid_app/app/theme/app_spacing.dart';
import 'package:tawrid_app/app/theme/app_tokens_ext.dart';
import 'package:tawrid_app/core/network/api_exception.dart';

import 'app_icon.dart';

// حالات موحّدة متكيّفة مع الثيم — مطابقة لقسم «الحالات» في Figma.
//
// كان لهذه الحالات تعريفان: هذا الملف و shared/widgets/app_states.dart.
// دُمجا هنا نحو الأقوى في كل حالة لا نحو الأحدث ملفاً: حالةُ الخطأ
// المميِّزة للشبكة من الخادم جاءت من القديم لأنها تعرف أكثر، والحالةُ
// الفارغة بقيت من الجديد لأنها مواصفة Figma.

// ── التحميل ───────────────────────────────────────────────────────────
// شعار توريد نابض — للانتظار الذي لا يُعرف شكل نتيجته. وحين يُعرف
// (قائمة، تفاصيل) فالهيكل أصدق: AppListSkeleton · AppDetailSkeleton.
//
// النبض بطيء ولطيف (١٢٠٠ مللي ذهاباً وإياباً): حركة تقول «يعمل» بلا أن
// تخطف الانتباه عن المحتوى القادم.
class UiLoading extends StatefulWidget {
  const UiLoading({this.message = 'جارٍ التحميل…', super.key});

  /// نصّ بديل حين يكون سبب الانتظار معروفاً: «جارٍ تجهيز الملف…».
  final String message;

  @override
  State<UiLoading> createState() => _UiLoadingState();
}

class _UiLoadingState extends State<UiLoading>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tk = context.tokens;
    final curve = CurvedAnimation(parent: _controller, curve: Curves.easeInOut);

    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          FadeTransition(
            // لا يختفي تماماً: من ٠٫٤٥ إلى ١ يبقي الشعار حاضراً وهو ينبض.
            opacity: Tween<double>(begin: 0.45, end: 1).animate(curve),
            child: ScaleTransition(
              scale: Tween<double>(begin: 0.94, end: 1).animate(curve),
              child: Image.asset(
                'assets/images/logo.png',
                width: 36,
                fit: BoxFit.fitWidth,
                // غياب الأصل لا يجوز أن يُسقط كل شاشة تُحمِّل.
                errorBuilder: (_, _, _) => AppIcon(
                  AppIcons.pill,
                  size: 48,
                  color: context.colors.primary,
                ),
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            widget.message,
            style: context.text.bodySmall?.copyWith(color: tk.hint),
          ),
        ],
      ),
    );
  }
}

// ── الفارغ ────────────────────────────────────────────────────────────
// حالة فارغة مفيدة (Figma: حالة فارغة): أيقونة قابلة للتبديل + عنوان +
// وصف يقترح الخطوة التالية + زر إجراء واحد. للقوائم الفارغة ونتائج البحث.
class UiEmpty extends StatelessWidget {
  const UiEmpty({
    this.message = 'لا نتائج مطابقة',
    this.description,
    this.icon = AppIcons.inbox,
    this.actionLabel,
    this.onAction,
    super.key,
  });

  final String message;

  // «جرّب تعديل كلمات البحث أو إزالة بعض الفلاتر».
  final String? description;

  /// الصندوق الفارغ افتراضاً، و«بحث» حين يكون الفراغ نتيجةَ بحثٍ لا
  /// قائمةً لم تُملأ بعد. الفرق يقرؤه المستخدم: «لا شيء هنا» غير
  /// «لا شيء يطابق ما طلبت».
  final AppIcons icon;

  // «مسح الفلاتر» — زر الإجراء يظهر فقط مع onAction.
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final cs = context.colors;
    final t = context.tokens;
    return _StateShell(
      discColor: t.brandSurface,
      glyph: AppIcon(icon, size: 34, color: cs.primary),
      title: message,
      description: description,
      action: onAction != null && actionLabel != null
          ? _StateButton(label: actionLabel!, onTap: onAction!, filled: true)
          : null,
    );
  }
}

// ── الخطأ ─────────────────────────────────────────────────────────────
/// حالة العطل — تُميّز انقطاع الشبكة من عطل الخادم من الطلب المرفوض.
///
/// التمييز ليس زينة: الثلاثة تحتاج من المستخدم أفعالاً مختلفة. انقطاع
/// الشبكة يُصلحه هو، وعطل الخادم ينتظره، والطلب المرفوض يحتاج تعديل ما
/// أدخل. وعرضها بوجهٍ واحد يُحمّله ذنب عطلٍ ليس ذنبه، أو يدفعه لتكرار
/// محاولةٍ لن تنجح.
///
/// والعطلان العابران (شبكة/خادم) يُعرضان بحلقةٍ نابضة: حركةٌ تقول «الأمر
/// مؤقّت» قبل أن تُقرأ كلمة. والمرفوض ساكنٌ — سكونه يقول إن شيئاً لن
/// يتغيّر ما لم يتغيّر الطلب.
class UiError extends StatelessWidget {
  /// نصٌّ جاهز — لعطلٍ لا استثناء وراءه (تحقّق محلّي مثلاً).
  const UiError({
    required String message,
    this.onRetry,
    this.retryLabel = 'إعادة المحاولة',
    super.key,
  }) : error = message;

  /// الاستثناء نفسه — يحمل صنفه، فتُختار الصورة والنصّ منه.
  const UiError.of(this.error, {this.onRetry, super.key})
    : retryLabel = 'إعادة المحاولة';

  /// [ApiException] أو نصّ.
  final Object error;
  final VoidCallback? onRetry;
  final String retryLabel;

  @override
  Widget build(BuildContext context) {
    final cs = context.colors;
    final tk = context.tokens;

    final kind = error is ApiException
        ? (error as ApiException).kind
        : ApiErrorKind.request;
    final message = error is ApiException
        ? (error as ApiException).message
        : '$error';

    final (icon, title, tone, surface, hint) = switch (kind) {
      ApiErrorKind.network => (
        AppIcons.wifiOff,
        'لا اتصال بالإنترنت',
        tk.warning,
        tk.warningSurface,
        'تحقّق من الشبكة ثم أعد المحاولة',
      ),
      ApiErrorKind.server => (
        AppIcons.cloudOff,
        'الخدمة غير متاحة مؤقّتاً',
        cs.error,
        tk.dangerSurface,
        'العطل عندنا لا عندك — أعد المحاولة بعد قليل',
      ),
      ApiErrorKind.request => (
        AppIcons.alertTriangle,
        null,
        cs.error,
        tk.dangerSurface,
        null,
      ),
    };

    final transient = kind != ApiErrorKind.request;

    return _StateShell(
      discColor: surface,
      pulseTone: transient ? tone : null,
      glyph: AppIcon(icon, size: 34, color: tone),
      // للعطل العابر عنوانٌ يكفي، والتفصيل تحته أهدأ. وللمرفوض الرسالةُ
      // هي كل ما يملكه المستخدم — فلا عنوان فوقها، وتُعرض بحجمها الكامل
      // لا بخطّ الوصف الخافت: جملةُ تحقّقٍ طويلة لا تصلح عنواناً عريضاً
      // ولا همساً تحت عنوانٍ غائب.
      title: title,
      description: transient ? (hint ?? message) : message,
      action: onRetry != null
          ? _StateButton(
              label: retryLabel,
              onTap: onRetry!,
              filled: false,
              icon: AppIcons.refreshCw,
            )
          : null,
    );
  }
}

// ── التشريح المشترك ───────────────────────────────────────────────────
// قرصٌ ٨٨ ثم عنوان ثم وصف ثم زر — واحدٌ للفارغ وللخطأ. التطابق مقصود:
// الحالتان تقعان في الموضع نفسه من الشاشة، واختلاف مقاس القرص بينهما
// كان يُقرأ اهتزازاً حين تتحوّل إحداهما إلى الأخرى بعد إعادة المحاولة.
class _StateShell extends StatelessWidget {
  const _StateShell({
    required this.discColor,
    required this.glyph,
    required this.title,
    this.description,
    this.action,
    this.pulseTone,
  });

  final Color discColor;
  final Widget glyph;

  /// يُغفَل حين تحمل [description] الرسالةَ كلَّها — فترتفع هي إلى حجم
  /// النصّ الأساسي بدل أن تبقى همساً تحت عنوانٍ غائب.
  final String? title;

  final String? description;
  final Widget? action;

  /// لون الحلقة النابضة حول القرص — تُغفَل فيسكن القرص.
  final Color? pulseTone;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.xl,
          vertical: AppSpacing.x2l,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _Disc(color: discColor, pulseTone: pulseTone, child: glyph),
            if (title != null) ...[
              const SizedBox(height: 10),
              Text(
                title!,
                textAlign: TextAlign.center,
                style: context.text.titleMedium,
              ),
            ],
            if (description != null) ...[
              const SizedBox(height: 10),
              SizedBox(
                width: 280,
                child: Text(
                  description!,
                  textAlign: TextAlign.center,
                  style: title == null
                      ? context.text.bodyMedium
                      : context.text.bodySmall,
                ),
              ),
            ],
            if (action != null) ...[const SizedBox(height: 10), action!],
          ],
        ),
      ),
    );
  }
}

/// القرص، وحوله حلقةٌ تتمدّد وتخفت حين يكون العطل عابراً.
class _Disc extends StatefulWidget {
  const _Disc({required this.color, required this.child, this.pulseTone});

  final Color color;
  final Widget child;
  final Color? pulseTone;

  @override
  State<_Disc> createState() => _DiscState();
}

class _DiscState extends State<_Disc> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1800),
  );

  @override
  void initState() {
    super.initState();
    if (widget.pulseTone != null) _controller.repeat();
  }

  @override
  void didUpdateWidget(_Disc old) {
    super.didUpdateWidget(old);
    // الحالة قد تتبدّل في مكانها (شبكة ← طلب مرفوض) دون إعادة بناء.
    if (widget.pulseTone != null && !_controller.isAnimating) {
      _controller.repeat();
    } else if (widget.pulseTone == null && _controller.isAnimating) {
      _controller.stop();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final disc = Container(
      width: 88,
      height: 88,
      decoration: BoxDecoration(color: widget.color, shape: BoxShape.circle),
      child: Center(child: widget.child),
    );

    final tone = widget.pulseTone;
    if (tone == null) return disc;

    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        final t = Curves.easeOut.transform(_controller.value);
        return Stack(
          alignment: Alignment.center,
          children: [
            // الحلقة تتمدّد إلى ١٫٦ وتتلاشى — موجةٌ واحدة تتكرّر، لا دوران
            // يوحي بأن شيئاً يُحمَّل الآن.
            Transform.scale(
              scale: 1 + (t * 0.6),
              child: Container(
                width: 88,
                height: 88,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: tone.withValues(alpha: 0.35 * (1 - t)),
                    width: 2,
                  ),
                ),
              ),
            ),
            child!,
          ],
        );
      },
      child: disc,
    );
  }
}

// زر الحالة المصغّر: ممتلئ (أساسي) أو بحد أخضر (ثانوي) — px18 py9 زاوية 10.
class _StateButton extends StatelessWidget {
  const _StateButton({
    required this.label,
    required this.onTap,
    required this.filled,
    this.icon,
  });

  final String label;
  final VoidCallback onTap;
  final bool filled;
  final AppIcons? icon;

  @override
  Widget build(BuildContext context) {
    final cs = context.colors;
    final fg = filled ? cs.onPrimary : cs.primary;
    return Material(
      color: filled ? cs.primary : cs.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: filled
            ? BorderSide.none
            : BorderSide(color: cs.primary, width: 1.5),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 9),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                AppIcon(icon!, size: 16, color: fg),
                const SizedBox(width: 6),
              ],
              Text(label, style: context.text.bodySmall?.copyWith(color: fg)),
            ],
          ),
        ),
      ),
    );
  }
}

// هيكل تحميل بشكل بطاقة العرض (Figma: هيكل تحميل/بطاقة عرض) —
// يُكرر أثناء جلب القوائم بدل مؤشر دوار وحيد.
class OfferCardSkeleton extends StatelessWidget {
  const OfferCardSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final cs = context.colors;
    Widget block(double w, double h, double r) => Container(
      width: w,
      height: h,
      decoration: BoxDecoration(
        color: cs.outline,
        borderRadius: BorderRadius.circular(r),
      ),
    );

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: 14,
      ),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: cs.outline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [block(150, 14, 6), block(72, 22, AppRadius.full)],
          ),
          const SizedBox(height: 10),
          Row(children: [block(210, 10, 6)]),
          const SizedBox(height: 10),
          Row(children: [block(160, 10, 6)]),
          const SizedBox(height: AppSpacing.lg),
          Row(
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  block(60, 9, 6),
                  const SizedBox(height: 5),
                  block(90, 14, 6),
                ],
              ),
              const Spacer(),
              block(110, 32, 10),
            ],
          ),
        ],
      ),
    );
  }
}
