// منتقي مناطق استهداف العرض: «كل المحافظة» مقابل مدنٍ بعينها، في الوضعين.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tawrid_app/app/theme/app_theme.dart';
import 'package:tawrid_app/models/geo_models.dart';
import 'package:tawrid_app/models/sales_offer_models.dart';
import 'package:tawrid_app/repositories/warehouse_service_area_repository.dart';
import 'package:tawrid_app/shared/ui/ui.dart';
import 'package:tawrid_app/shared/widgets/multi_region_picker.dart';

final _govs = [
  Governorate(id: 'g1', name: 'إدلب', cities: [
    City(id: 'c1', name: 'سرمدا'),
    City(id: 'c2', name: 'أريحا'),
  ]),
  Governorate(id: 'g2', name: 'حلب', cities: [City(id: 'c3', name: 'اعزاز')]),
];

void main() {
  Future<List<TargetRegion> Function()> pump(
    WidgetTester tester, {
    List<TargetRegion> initial = const [],
    ThemeData? theme,
    List<Governorate>? govs,
  }) async {
    var value = initial;
    await tester.pumpWidget(ProviderScope(
      overrides: [
        myServiceGovernoratesProvider.overrideWith((ref) async => govs ?? _govs),
      ],
      child: MaterialApp(
        theme: theme ?? AppTheme.light,
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: StatefulBuilder(
              builder: (_, setState) => MultiRegionPicker(
                regions: value,
                onChanged: (v) => setState(() => value = v),
              ),
            ),
          ),
        ),
      ),
    ));
    return () => value;
  }

  Finder govRow(String name) => find.widgetWithText(GovernorateRow, name);
  Finder checkboxOf(String name) => find.descendant(
      of: govRow(name), matching: find.byType(AppCheckbox));

  testWidgets('اختيار مدينة ثم تطبيقها', (tester) async {
    final value = await pump(tester);
    await tester.tap(find.text('اختر مناطق الاستهداف من مناطق خدمتك'));
    await tester.pumpAndSettle();

    await tester.tap(govRow('إدلب'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('سرمدا'));
    await tester.pumpAndSettle();
    expect(find.text('1 من 2'), findsOneWidget);

    await tester.tap(find.text('تطبيق'));
    await tester.pumpAndSettle();
    expect(value().single.label, 'إدلب - سرمدا');
    expect(find.widgetWithText(AppFilterChip, 'إدلب - سرمدا'), findsOneWidget);
  });

  testWidgets('«كل المحافظة» تحلّ محلّ مدنها', (tester) async {
    final value = await pump(tester, initial: [
      TargetRegion(governorate: 'إدلب', city: 'سرمدا'),
    ]);
    await tester.tap(find.text('تعديل المناطق (1)'));
    await tester.pumpAndSettle();
    // المحافظة المختارة سابقاً مفتوحة ابتداءً.
    expect(find.text('أريحا'), findsOneWidget);

    await tester.tap(checkboxOf('إدلب'));
    await tester.pumpAndSettle();
    expect(find.text('كل المحافظة'), findsOneWidget);

    await tester.tap(find.text('تطبيق'));
    await tester.pumpAndSettle();
    expect(value().single.governorate, 'إدلب');
    expect(value().single.city, isNull);
  });

  testWidgets('إزالة منطقة من رقاقتها', (tester) async {
    final value = await pump(tester, initial: [
      TargetRegion(governorate: 'إدلب'),
      TargetRegion(governorate: 'حلب', city: 'اعزاز'),
    ]);
    await tester.tap(find.descendant(
        of: find.widgetWithText(AppFilterChip, 'إدلب'),
        matching: find.byType(AppIcon)));
    await tester.pump();
    expect(value().single.label, 'حلب - اعزاز');
  });

  testWidgets('الورقة في الوضع الداكن بسطح الثيم لا بالأبيض', (tester) async {
    await pump(tester, theme: AppTheme.dark);
    await tester.tap(find.text('اختر مناطق الاستهداف من مناطق خدمتك'));
    await tester.pumpAndSettle();
    final sheet = tester.widget<Material>(find
        .descendant(
            of: find.byType(BottomSheet), matching: find.byType(Material))
        .first);
    expect(sheet.color, AppTheme.dark.colorScheme.surface);
  });

  testWidgets('بلا مناطق خدمة: يقول أين تُحدَّد', (tester) async {
    await pump(tester, govs: const []);
    await tester.tap(find.text('اختر مناطق الاستهداف من مناطق خدمتك'));
    await tester.pumpAndSettle();
    expect(find.text('لم تُحدَّد مناطق خدمة لمستودعك بعد'), findsOneWidget);
  });
}
