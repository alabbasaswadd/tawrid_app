import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tawrid_app/shared/ui/app_icon.dart';

// كل أيقونة في المجموعة تُرسَم فعلاً: ملفٌ ناقص أو مسار SVG معطوب لا
// يظهر في flutter analyze — يظهر وقت الرسم وحده، وغالباً في يد المستخدم.
void main() {
  testWidgets('كل أيقونة في AppIcons لها ملفٌ يُرسَم بلا خطأ', (tester) async {
    for (final icon in AppIcons.values) {
      await tester.pumpWidget(
        MaterialApp(home: Center(child: AppIcon(icon, size: 24))),
      );
      await tester.pumpAndSettle();
      expect(
        tester.takeException(),
        isNull,
        reason: 'فشل رسم ${icon.name} (${icon.asset})',
      );
    }
  });
}
