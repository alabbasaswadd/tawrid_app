import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tawrid_app/app/theme/app_theme.dart';
import 'package:tawrid_app/shared/ui/quantity_stepper.dart';

// منتقي الكمية حين يكون حقله قابلاً للكتابة: الكتابة والتثبيت وأزرار
// الخطوة تتقاسم الحقلَ نفسه، وقد تعايشت فيه علّتان صامتتان —
// ضغطةُ ‎+‎ أثناء تركيز الحقل لا تظهر ثم يُبطلها تثبيتُ النصّ القديم عند
// فقد التركيز، وفقدُ تركيزٍ بلا كتابةٍ أصلاً كان يثبّت قيمةً لم يقرّرها
// أحد. هذه الاختبارات تمنع عودتهما.

/// غلاف يملك الكمية كما تملكها الشاشات: يزيد وينقص بواحد ويقبل الكتابة
/// حيّةً ومثبَّتة، ويسجّل كل تثبيتٍ بلغه.
class _Harness extends StatefulWidget {
  const _Harness({required this.committed});

  final List<int> committed;

  @override
  State<_Harness> createState() => _HarnessState();
}

class _HarnessState extends State<_Harness> {
  int qty = 5;

  @override
  Widget build(BuildContext context) {
    return QuantityStepper(
      value: '$qty',
      onDecrement: qty > 1 ? () => setState(() => qty--) : null,
      onIncrement: () => setState(() => qty++),
      onValueChanged: (v) {
        widget.committed.add(v);
        setState(() => qty = v);
      },
      onLiveChanged: (v) => setState(() => qty = v),
    );
  }
}

Future<void> _pump(WidgetTester tester, Widget child) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      locale: const Locale('ar'),
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(body: Center(child: child)),
      ),
    ),
  );
  await tester.pump();
}

void main() {
  testWidgets('ضغطة + أثناء تركيز الحقل تُطبَّق وتظهر ولا يُبطلها فقد التركيز',
      (tester) async {
    final committed = <int>[];
    await _pump(tester, _Harness(committed: committed));

    // يكتب ٧ — تصل حيّةً إلى الأهل ويعرضها الحقل.
    await tester.enterText(find.byType(TextField), '7');
    await tester.pump();

    // ثم يضغط + والحقل ما يزال مركَّزاً: الخطوة من ٧ إلى ٨ يجب أن تُرى.
    await tester.tap(find.text('+'));
    await tester.pumpAndSettle();
    expect(find.text('8'), findsOneWidget);

    // وفقد التركيز لا يُعيد ٧ المكتوبة سابقاً فيبتلع الخطوة.
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    expect(find.text('8'), findsOneWidget);
    expect(committed, isNot(contains(7)));
  });

  testWidgets('الكتابة ثم فقد التركيز تثبيتٌ يبلغ الأهل ولو ساوى المعروض',
      (tester) async {
    final committed = <int>[];
    await _pump(tester, _Harness(committed: committed));

    // ‎12‎ تصل حيّةً فيصير المعروض ‎12‎ — ومع ذلك يجب أن يصل التثبيت
    // أيضاً: في السلّة هو رحلة الخادم، وبدونه تبقى الكمية معاينةً محلية.
    await tester.enterText(find.byType(TextField), '12');
    await tester.pump();
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();

    expect(committed, [12]);
    expect(find.text('12'), findsOneWidget);
  });

  testWidgets('تركيزٌ بلا كتابة ثم فقده لا يثبّت شيئاً', (tester) async {
    final committed = <int>[];
    await _pump(tester, _Harness(committed: committed));

    await tester.tap(find.byType(TextField));
    await tester.pump();
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();

    expect(committed, isEmpty);
    expect(find.text('5'), findsOneWidget);
  });

  testWidgets('نصٌّ فارغ ليس قراراً: فقد التركيز يسترد آخر قيمة صحيحة',
      (tester) async {
    final committed = <int>[];
    await _pump(tester, _Harness(committed: committed));

    await tester.enterText(find.byType(TextField), '');
    await tester.pump();
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();

    expect(committed, isEmpty);
    expect(find.text('5'), findsOneWidget);
  });

  testWidgets('بلا تركيز: + و− يخطوان كما كانا دائماً', (tester) async {
    final committed = <int>[];
    await _pump(tester, _Harness(committed: committed));

    await tester.tap(find.text('+'));
    await tester.pump();
    expect(find.text('6'), findsOneWidget);

    await tester.tap(find.text('−'));
    await tester.pump();
    expect(find.text('5'), findsOneWidget);
  });
}
