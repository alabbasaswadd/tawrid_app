// شاشة طلبيات الصيدلي: التجميع بالمرحلة، وعدّادات الشرائح، والترتيب.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tawrid_app/app/theme/app_theme.dart';
import 'package:tawrid_app/features/ph_orders/ph_orders_page.dart';
import 'package:tawrid_app/models/enums.dart';
import 'package:tawrid_app/models/supply_order_models.dart';
import 'package:tawrid_app/repositories/supply_order_repository.dart';

SupplyOrderSummary _order(
  String number,
  SupplyOrderStatus status, {
  DateTime? created,
  DateTime? expected,
}) => SupplyOrderSummary(
  id: number,
  orderNumber: number,
  status: status,
  warehouseName: 'مستودع الشفاء',
  warehouseCity: 'دمشق',
  itemCount: 3,
  createdOn: created ?? DateTime(2026, 12, 1),
  expectedDeliveryDate: expected,
  invoiceCreated: false,
);

class _FakeRepo implements SupplyOrderRepository {
  _FakeRepo(this.orders);
  final List<SupplyOrderSummary> orders;

  @override
  Future<List<SupplyOrderSummary>> getMyOrders({
    SupplyOrderStatus? status,
    int limit = 20,
    int offset = 0,
  }) async => orders;

  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

Future<void> _pump(WidgetTester tester, List<SupplyOrderSummary> orders) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        supplyOrderRepositoryProvider.overrideWithValue(_FakeRepo(orders)),
      ],
      child: MaterialApp(
        theme: AppTheme.light,
        locale: const Locale('ar'),
        home: const Directionality(
          textDirection: TextDirection.rtl,
          child: PhOrdersPage(),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  group('تبويب «الجارية» يُجمَّع بالمرحلة', () {
    testWidgets('كل مرحلة مأهولة لها عنوانها، والخالية تغيب', (tester) async {
      await _pump(tester, [
        _order('A', SupplyOrderStatus.pending),
        _order('B', SupplyOrderStatus.processing),
        _order('C', SupplyOrderStatus.shipped),
      ]);

      expect(find.text('في الطريق إليك'), findsOneWidget);
      expect(find.text('يُجهّزها المستودع'), findsOneWidget);
      expect(find.text('بانتظار ردّ المستودع'), findsOneWidget);
      // لا طلبية مسلَّمة، فلا عنوان لها — عنوانٌ فوق فراغٍ يُقرأ عطلاً.
      expect(find.text('وصلت وتنتظر إغلاقها'), findsNothing);
    });

    testWidgets('الترتيب من الأقرب إلى يد الصيدلي إلى الأبعد', (tester) async {
      await _pump(tester, [
        _order('A', SupplyOrderStatus.pending),
        _order('B', SupplyOrderStatus.shipped),
        _order('C', SupplyOrderStatus.delivered),
      ]);

      double y(String label) => tester.getTopLeft(find.text(label)).dy;
      expect(y('وصلت وتنتظر إغلاقها'), lessThan(y('في الطريق إليك')));
      expect(y('في الطريق إليك'), lessThan(y('بانتظار ردّ المستودع')));
    });

    testWidgets('المؤكَّدة والمجهَّزة تحت عنوانٍ واحد', (tester) async {
      await _pump(tester, [
        _order('A', SupplyOrderStatus.confirmed),
        _order('B', SupplyOrderStatus.processing),
      ]);
      expect(find.text('يُجهّزها المستودع'), findsOneWidget);
      expect(find.text('طلب رقم A'), findsOneWidget);
      expect(find.text('طلب رقم B'), findsOneWidget);
    });

    testWidgets('المكتملة والملغاة بلا عناوين مراحل', (tester) async {
      await _pump(tester, [
        _order('A', SupplyOrderStatus.completed),
        _order('B', SupplyOrderStatus.cancelled),
      ]);
      await tester.tap(find.text('المكتملة'));
      await tester.pumpAndSettle();

      expect(find.text('طلب رقم A'), findsOneWidget);
      expect(find.text('يُجهّزها المستودع'), findsNothing);
      expect(find.text('بانتظار ردّ المستودع'), findsNothing);
    });
  });

  group('عدّادات الشرائح', () {
    testWidgets('كل شريحة تحمل عددها قبل اختيارها', (tester) async {
      await _pump(tester, [
        _order('A', SupplyOrderStatus.pending),
        _order('B', SupplyOrderStatus.shipped),
        _order('C', SupplyOrderStatus.completed),
      ]);

      // الجارية ٢ · المكتملة ١ · الملغاة ٠ — والصفر يُعرض ليمنع الضغطة.
      expect(find.text('2'), findsOneWidget);
      expect(find.text('1'), findsWidgets);
      expect(find.text('0'), findsOneWidget);
    });

    testWidgets('لا سطر عدّاد منفصل تحت الشرائح', (tester) async {
      await _pump(tester, [_order('A', SupplyOrderStatus.pending)]);
      expect(find.textContaining('طلبية جارية'), findsNothing);
      expect(find.textContaining('طلبيات جارية'), findsNothing);
    });
  });

  group('الترتيب', () {
    testWidgets('«الأقرب تسليماً» تصاعديّ، وما لا موعد له في الذيل', (
      tester,
    ) async {
      await _pump(tester, [
        _order(
          'بعيد',
          SupplyOrderStatus.pending,
          expected: DateTime(2027, 6, 1),
        ),
        _order('بلا', SupplyOrderStatus.pending),
        _order(
          'قريب',
          SupplyOrderStatus.pending,
          expected: DateTime(2026, 12, 25),
        ),
      ]);

      await tester.tap(find.byTooltip('ترتيب'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('الأقرب تسليماً أوّلاً'));
      await tester.pumpAndSettle();

      double y(String n) => tester.getTopLeft(find.text('طلب رقم $n')).dy;
      expect(y('قريب'), lessThan(y('بعيد')));
      expect(y('بعيد'), lessThan(y('بلا')));
    });

    testWidgets('لا خيار باسم «آخر تحديث» — لا حقلَ له في النموذج', (
      tester,
    ) async {
      await _pump(tester, [_order('A', SupplyOrderStatus.pending)]);
      await tester.tap(find.byTooltip('ترتيب'));
      await tester.pumpAndSettle();
      expect(find.textContaining('آخر تحديث'), findsNothing);
    });
  });
}
