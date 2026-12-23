import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tawrid_app/app/theme/app_theme.dart';
import 'package:tawrid_app/shared/ui/app_icon.dart';
import 'package:tawrid_app/shared/ui/app_top_bar.dart';

// الشريط العلوي ارتفاعه ثابت (٦٠ بلا سطر فرعي، ٧٢ معه) بينما IconButton
// من Material ارتفاعه الافتراضي ٤٨ — ومع حشوة الشريط الرأسية لا يبقى له
// إلا ٤٠. فيضٌ كهذا لا يراه flutter analyze: يظهر شريطاً مشطوباً في يد
// المستخدم. وبعد نقل ١٧ شاشة من AppBar الخام إلى هذا الشريط صارت
// الإجراءات فيه هي القاعدة لا الاستثناء، فيلزم ما يحرسها.

Future<void> _pump(
  WidgetTester tester,
  Widget bar, {
  Size size = const Size(360, 640),
  double textScale = 1.0,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      home: MediaQuery(
        data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
        child: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            appBar: bar as PreferredSizeWidget,
            body: const SizedBox.shrink(),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
}

void main() {
  Widget refreshAction() => IconButton(
    icon: const AppIcon(AppIcons.refreshCw, size: 20),
    tooltip: 'تحديث',
    onPressed: () {},
  );

  group('InnerTopBar لا يفيض', () {
    testWidgets('بلا إجراءات', (tester) async {
      await _pump(tester, const InnerTopBar(title: 'تفاصيل الطلب'));
      expect(tester.takeException(), isNull);
    });

    testWidgets('بإجراءٍ واحد', (tester) async {
      await _pump(
        tester,
        InnerTopBar(title: 'عروضي', actions: [refreshAction()]),
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('بإجراءين — أكثر ما تحمله شاشة', (tester) async {
      await _pump(
        tester,
        InnerTopBar(
          title: 'طلبات التوريد',
          actions: [refreshAction(), refreshAction()],
        ),
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('بسطرٍ فرعي وإجراء معاً', (tester) async {
      await _pump(
        tester,
        InnerTopBar(
          title: 'تفاصيل العرض',
          subtitle: 'مستودع الشفاء — دمشق',
          actions: [refreshAction()],
        ),
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('بإجراءٍ نصّي عريض لا يُقصّ', (tester) async {
      await _pump(
        tester,
        InnerTopBar(
          title: 'أدوية مستودعي',
          actions: [TextButton(onPressed: () {}, child: const Text('الكتالوج العام'))],
        ),
      );
      expect(tester.takeException(), isNull);
      expect(find.text('الكتالوج العام'), findsOneWidget);
    });

    testWidgets('مع تكبير خطّ النظام ١٫٣', (tester) async {
      await _pump(
        tester,
        InnerTopBar(title: 'طلبات التوريد', actions: [refreshAction()]),
        textScale: 1.3,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('على شاشةٍ ضيّقة ٣٢٠', (tester) async {
      await _pump(
        tester,
        InnerTopBar(
          title: 'عنوانٌ طويل جداً لا يتّسع له السطر مهما حاولنا',
          actions: [refreshAction(), refreshAction()],
        ),
        size: const Size(320, 568),
      );
      expect(tester.takeException(), isNull);
    });
  });

  group('زرّ الرجوع', () {
    testWidgets('حاضرٌ افتراضاً', (tester) async {
      await _pump(tester, const InnerTopBar(title: 'تفاصيل الطلب'));
      expect(find.byType(InkWell), findsWidgets);
    });

    testWidgets('يغيب مع showBack: false', (tester) async {
      await _pump(
        tester,
        const InnerTopBar(title: 'تعيين كلمة مرور', showBack: false),
      );
      expect(find.byType(InkWell), findsNothing);
    });

    testWidgets('onBack يُستدعى بدل الرجوع الافتراضي', (tester) async {
      var tapped = false;
      await _pump(
        tester,
        InnerTopBar(title: 'تحرير', onBack: () => tapped = true),
      );
      await tester.tap(find.byType(InkWell).first);
      expect(tapped, isTrue);
    });
  });
}
