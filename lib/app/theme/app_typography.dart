import 'package:flutter/material.dart';

// مقياس نصّي واحد — المصدر الوحيد للخطوط، مطابق للتدرّج الطباعي في Figma
// (الهوية · الخطوط والمقاسات — خط Cairo) مع زيادة ٢px على كل مستوى:
//   عنوان رئيسي  SemiBold 24 / 34  → displayMedium
//   عنوان قسم    SemiBold 20 / 28  → titleLarge
//   عنوان عنصر (عنوان البطاقة)  SemiBold 18 / 26 → titleMedium
//   نص أساسي     Regular 16 / 24   → bodyMedium
//   نص مساعد     Regular 14 / 20   → bodySmall
//   بيانات ثانوية Regular 13 / 18  → labelSmall
//   نص زر        Medium 17 / 22    → labelLarge
//   سعر وأرقام   Bold 18 / 24      → AppTypography.price
// ألوان النصوص تُشتقّ من ColorScheme فتتكيّف تلقائياً مع الدارك مود.
//
// **انضباط الوزن** — ثلاث درجات لا أكثر:
//   w700 (عريض)  — السعر وحده. درجةٌ واحدة في التطبيق كلّه تعني «هذا
//                  الرقم هو القرار»، ولو شاركها غيرُها لفقدت معناها.
//   w600 (نصف)   — العناوين على اختلاف أحجامها، وتمييزُ حالةٍ يقرؤها
//                  المستخدم (غير مقروء، خطوة جارية، مقطع نشط).
//   w400/w500    — كل ما عداها.
// الهرم بين العناوين يحمله **الحجم** لا الوزن: ٢٨ ← ٢٤ ← ٢٢ ← ٢٠ ← ١٨.
// وحين كان نصفُ المقياس w700 وأخفُّه w500 لم يعد العريض يعني «مهم» بل
// صار النسيجَ الافتراضي.
abstract final class AppTypography {
  /// اسم العائلة كما هو مُعلَن في pubspec — الخطّ مُضمَّن في الحزمة
  /// (assets/fonts) لا يُجلب من الشبكة: التطبيق يقلع بخطّه ولو بلا
  /// اتصال، والورق يُصدَّر كذلك.
  static const family = 'Cairo';

  static TextStyle _cairo({
    required double size,
    required FontWeight weight,
    required double lineHeight,
    required Color color,
  }) => TextStyle(
    fontFamily: family,
    fontSize: size,
    fontWeight: weight,
    height: lineHeight / size,
    color: color,
  );

  // «سعر وأرقام» — Cairo Bold 18/24، وهو **الوزن العريض الوحيد** في
  // التطبيق. يُستهلك عبر context.priceStyle.
  static TextStyle price(Color color) =>
      _cairo(size: 18, weight: FontWeight.w700, lineHeight: 24, color: color);

  // «رقم الشارة» — Regular 10 داخل دائرة العدّاد (الجرس، الفلاتر). أصغر من
  // أصغر درجة في المقياس لأن قطر الشارة ١٦–١٨. يُستهلك عبر context.badgeStyle.
  static TextStyle badge(Color color) =>
      _cairo(size: 10, weight: FontWeight.w400, lineHeight: 12, color: color);

  static TextTheme textTheme(ColorScheme scheme) {
    final primary = scheme.onSurface;
    final secondary = scheme.onSurfaceVariant;
    const base = TextTheme();

    return base.copyWith(
      // مشتقّان أكبر من المقياس — لشاشات البداية والعناوين الضخمة فقط.
      displayLarge: _cairo(
        size: 28,
        weight: FontWeight.w600,
        lineHeight: 38,
        color: primary,
      ),
      displayMedium: _cairo(
        size: 24,
        weight: FontWeight.w600,
        lineHeight: 34,
        color: primary,
      ),
      headlineSmall: _cairo(
        size: 22,
        weight: FontWeight.w600,
        lineHeight: 30,
        color: primary,
      ),
      titleLarge: _cairo(
        size: 20,
        weight: FontWeight.w600,
        lineHeight: 28,
        color: primary,
      ),
      // عنوان عنصرٍ داخل بطاقة — يتكرّر عشرات المرات في قائمة، فنصف
      // التوكيد يكفيه. العريض هنا كان يجعل كل صفٍّ يطلب الانتباه معاً.
      titleMedium: _cairo(
        size: 18,
        weight: FontWeight.w600,
        lineHeight: 26,
        color: primary,
      ),
      titleSmall: _cairo(
        size: 16,
        weight: FontWeight.w500,
        lineHeight: 22,
        color: primary,
      ),
      bodyLarge: _cairo(
        size: 17,
        weight: FontWeight.w400,
        lineHeight: 26,
        color: primary,
      ),
      bodyMedium: _cairo(
        size: 16,
        weight: FontWeight.w400,
        lineHeight: 24,
        color: primary,
      ),
      // «نص مساعد» لا يُؤكَّد بتعريفه: w500 كان يرفع أرضية الوزن حتى
      // لم يبقَ في التطبيق نصٌّ عاديّ يُقاس عليه التوكيد.
      bodySmall: _cairo(
        size: 14,
        weight: FontWeight.w400,
        lineHeight: 20,
        color: secondary,
      ),
      labelLarge: _cairo(
        size: 17,
        weight: FontWeight.w500,
        lineHeight: 22,
        color: primary,
      ),
      labelMedium: _cairo(
        size: 14,
        weight: FontWeight.w400,
        lineHeight: 20,
        color: secondary,
      ),
      labelSmall: _cairo(
        size: 13,
        weight: FontWeight.w400,
        lineHeight: 18,
        color: secondary,
      ),
    );
  }
}
