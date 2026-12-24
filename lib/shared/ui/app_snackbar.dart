import 'package:flutter/material.dart';
import 'package:tawrid_app/app/theme/app_spacing.dart';
import 'package:tawrid_app/app/theme/app_tokens_ext.dart';

import 'app_icon.dart';

// رسائل النجاح والخطأ — شريطٌ صغير في الزاوية السفلية من جهة نهاية
// القراءة (اليسار في RTL)، لا لوحٌ بعرض الشاشة.
//
// الشريط الكامل كان يحجب أسفل الشاشة كلّه: زرّ الإجراء العائم، وآخر
// بطاقةٍ في القائمة، وشريط الإجراءات الثابت في شاشات التفاصيل — ثلاث
// ثوانٍ لا يرى فيها المستخدم ما فعلته رسالتُه به. والرسالة إخبارٌ
// عابر لا حوارٌ يُنتظر، فيكفيها ركنٌ يُلمح.
class AppSnackbar {
  /// سقفٌ لا قياس: الشريط يأخذ قدر نصّه، وهذا حدّه الأعلى قبل أن يلتفّ.
  static const double _maxWidth = 320;

  static void show(
    BuildContext context,
    String message, {
    bool isError = false,
  }) {
    final messenger = ScaffoldMessenger.of(context);
    final bg = isError ? context.colors.error : context.tokens.success;

    // لون السطح لا الأبيض: أخضر الوضع الداكن وأحمره فاتحان يبتلعان نصّاً أبيض.
    final fg = context.colors.surface;

    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        // الشريط نفسه شفّافٌ بلا حشو، والحبّة في داخله هي ما يُرى.
        //
        // SnackBar يملأ ما بين هامشيه مهما قصُر نصّه، فرسالة «نُشر العرض»
        // كانت تمدّ لوحاً أخضر فارغاً إلى منتصف الشاشة. ومحاذاة حبّةٍ
        // بقياس محتواها داخل شريطٍ شفّاف هي السبيل الوحيد إلى عرضٍ يتبع
        // النصّ — لا خيارَ عرضٍ في SnackBar يفعلها.
        backgroundColor: Colors.transparent,
        elevation: 0,
        padding: EdgeInsets.zero,
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.all(AppSpacing.md),
        content: Align(
          // نهاية القراءة — اليسار في RTL.
          alignment: AlignmentDirectional.centerEnd,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: _maxWidth),
            child: Material(
              color: bg,
              elevation: 2,
              borderRadius: BorderRadius.circular(AppRadius.md),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.md,
                  vertical: AppSpacing.sm,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AppIcon(
                      isError ? AppIcons.alertTriangle : AppIcons.check,
                      color: fg,
                      size: 18,
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Flexible(
                      child: Text(
                        message,
                        style: context.text.bodySmall?.copyWith(
                          color: fg,
                        ),
                        maxLines: 3,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        duration: const Duration(seconds: 3),
      ),
    );
  }

  static void success(BuildContext context, String message) =>
      show(context, message);
  static void error(BuildContext context, String message) =>
      show(context, message, isError: true);
}
