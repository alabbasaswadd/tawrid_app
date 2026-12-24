import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tawrid_app/app/theme/app_theme.dart';
import 'package:tawrid_app/app/theme/theme_mode_provider.dart';
import 'package:tawrid_app/app/theme/theme_mode_toggle.dart';
import 'package:tawrid_app/shared/ui/ui.dart';

// الوضع الداكن كان مبنيّاً بالكامل وغير قابلٍ للوصول: لا مفتاح له في أي
// شاشة. والمفتاح حين وُضع في الدرج حمل ثلاثة أعطالٍ لا يراها المحلّل:
// ثلاثة مقاطع في درجٍ عرضه ٢٦٢ قد تفيض، وفهرسُ مقطعٍ أخطأ يُعطي المستخدم
// وضعاً غير الذي ضغطه، ومفتاحُ حفظٍ تغيّر اسمه يُنسي التطبيقَ الاختيار.

Future<ProviderContainer> _pump(
  WidgetTester tester, {
  Size size = const Size(360, 640),
  double textScale = 1.0,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  final scaffoldKey = GlobalKey<ScaffoldState>();
  final container = ProviderContainer();
  addTearDown(container.dispose);

  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: Consumer(
        builder: (_, ref, _) => MaterialApp(
          theme: AppTheme.light,
          darkTheme: AppTheme.dark,
          themeMode: ref.watch(themeModeProvider),
          // copyWith لا MediaQueryData جديدة: الدرج يقرأ عرض الشاشة
          // ليحسب عرضه، وبيانات فارغة تجعله بعرض صفر فلا يُضغط.
          home: Builder(
            builder: (context) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(textScale)),
              child: Directionality(
                textDirection: TextDirection.rtl,
                child: Scaffold(
                  key: scaffoldKey,
                  drawer: const AppDrawer(
                    title: 'صيدلية النور',
                    sections: [],
                    preferences: ThemeModeToggle(),
                  ),
                  body: const SizedBox.shrink(),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );

  scaffoldKey.currentState!.openDrawer();
  await tester.pumpAndSettle();
  return container;
}

Brightness _brightness(WidgetTester tester) =>
    Theme.of(tester.element(find.byType(Scaffold).first)).brightness;

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('المبدّل في الدرج بمقاطعه الثلاثة، والافتراضي «النظام»', (
    tester,
  ) async {
    final container = await _pump(tester);

    expect(find.text('المظهر'), findsOneWidget);
    expect(find.text('النظام'), findsOneWidget);
    expect(find.text('فاتح'), findsOneWidget);
    expect(find.text('داكن'), findsOneWidget);
    expect(container.read(themeModeProvider), ThemeMode.system);
  });

  testWidgets('الضغط على «داكن» يُظلم التطبيق، و«فاتح» يُعيده', (tester) async {
    final container = await _pump(tester);

    await tester.tap(find.text('داكن'));
    await tester.pumpAndSettle();
    expect(container.read(themeModeProvider), ThemeMode.dark);
    expect(_brightness(tester), Brightness.dark);

    await tester.tap(find.text('فاتح'));
    await tester.pumpAndSettle();
    expect(container.read(themeModeProvider), ThemeMode.light);
    expect(_brightness(tester), Brightness.light);
  });

  testWidgets('الاختيار يُحفَظ، ويُستعاد في التشغيل التالي', (tester) async {
    final first = await _pump(tester);
    await tester.tap(find.text('داكن'));
    await tester.pumpAndSettle();
    expect(first.read(themeModeProvider), ThemeMode.dark);

    // حاوية جديدة بالتخزين نفسه = تشغيلٌ تالٍ للتطبيق.
    final next = ProviderContainer();
    addTearDown(next.dispose);
    expect(next.read(themeModeProvider), ThemeMode.system); // قبل القراءة
    await tester.pumpAndSettle();
    expect(next.read(themeModeProvider), ThemeMode.dark);
  });

  testWidgets('لا يفيض على شاشة ٣٢٠ ولا بتكبير النص الضعف', (tester) async {
    await _pump(tester, size: const Size(320, 640), textScale: 2.0);
    expect(tester.takeException(), isNull);
  });
}
