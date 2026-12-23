import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tawrid_app/app/theme/app_theme.dart';
import 'package:tawrid_app/core/network/api_exception.dart';
import 'package:tawrid_app/shared/ui/ui_states.dart';

// حالة الخطأ تُميّز ثلاثة أحوال يحتاج كلٌّ منها فعلاً مختلفاً من
// المستخدم: الشبكة يُصلحها هو، والخادم ينتظره، والطلب المرفوض يحتاج
// تعديل ما أدخل. وهذا التمييز هو ما كاد يضيع حين كان لحالة الخطأ
// تعريفان — أحدهما عامّ ساكن. الاختبار يمنع عودة التوحيد سهواً.

Future<void> _pump(WidgetTester tester, Widget child) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      locale: const Locale('ar'),
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(body: child),
      ),
    ),
  );
  await tester.pump();
}

void main() {
  group('UiError تميّز صنف العطل', () {
    testWidgets('انقطاع الشبكة: عنوانٌ يقول إن الإصلاح عند المستخدم', (
      tester,
    ) async {
      await _pump(
        tester,
        const UiError.of(
          ApiException('فشل الاتصال', kind: ApiErrorKind.network),
        ),
      );
      expect(find.text('لا اتصال بالإنترنت'), findsOneWidget);
      expect(find.text('تحقّق من الشبكة ثم أعد المحاولة'), findsOneWidget);
    });

    testWidgets('عطل الخادم: عنوانٌ يرفع اللوم عن المستخدم', (tester) async {
      await _pump(
        tester,
        const UiError.of(ApiException('500', kind: ApiErrorKind.server)),
      );
      expect(find.text('الخدمة غير متاحة مؤقّتاً'), findsOneWidget);
      expect(
        find.text('العطل عندنا لا عندك — أعد المحاولة بعد قليل'),
        findsOneWidget,
      );
    });

    testWidgets('الطلب المرفوض: رسالة الخادم وحدها بلا عنوانٍ مُقحَم', (
      tester,
    ) async {
      const msg = 'الكمية المطلوبة تتجاوز المتاح في المستودع';
      await _pump(tester, const UiError.of(ApiException(msg)));
      expect(find.text(msg), findsOneWidget);
      // لا يُعار عنوانُ حالةٍ أخرى لعطلٍ سببه ما أدخله المستخدم.
      expect(find.text('لا اتصال بالإنترنت'), findsNothing);
      expect(find.text('الخدمة غير متاحة مؤقّتاً'), findsNothing);
    });

    testWidgets('نصٌّ مجرّد يُعامَل معاملة الطلب المرفوض', (tester) async {
      await _pump(tester, const UiError(message: 'أدخل كميةً أكبر من صفر'));
      expect(find.text('أدخل كميةً أكبر من صفر'), findsOneWidget);
    });

    testWidgets('زرّ إعادة المحاولة يظهر مع onRetry ويُستدعى', (tester) async {
      var tapped = false;
      await _pump(
        tester,
        UiError.of(
          const ApiException('فشل', kind: ApiErrorKind.network),
          onRetry: () => tapped = true,
        ),
      );
      await tester.tap(find.text('إعادة المحاولة'));
      expect(tapped, isTrue);
    });

    testWidgets('بلا onRetry لا زرّ أصلاً', (tester) async {
      await _pump(
        tester,
        const UiError.of(ApiException('فشل', kind: ApiErrorKind.network)),
      );
      expect(find.text('إعادة المحاولة'), findsNothing);
    });
  });

  group('UiEmpty', () {
    testWidgets('الرسالة والوصف وزر الإجراء', (tester) async {
      var cleared = false;
      await _pump(
        tester,
        UiEmpty(
          message: 'لا نتائج',
          description: 'جرّب توسيع الفلاتر',
          actionLabel: 'مسح الفلاتر',
          onAction: () => cleared = true,
        ),
      );
      expect(find.text('لا نتائج'), findsOneWidget);
      expect(find.text('جرّب توسيع الفلاتر'), findsOneWidget);
      await tester.tap(find.text('مسح الفلاتر'));
      expect(cleared, isTrue);
    });

    testWidgets('زرّ الإجراء يحتاج التسمية والمُستدعى معاً', (tester) async {
      await _pump(tester, UiEmpty(message: 'فارغ', onAction: () {}));
      expect(find.byType(InkWell), findsNothing);
    });
  });
}
