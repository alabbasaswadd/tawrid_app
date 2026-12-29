// قرار الصيدلي في تعديلٍ اقترحه المستودع.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tawrid_app/app/theme/app_theme.dart';
import 'package:tawrid_app/features/ph_orders/ph_order_detail_page.dart';
import 'package:tawrid_app/models/enums.dart';
import 'package:tawrid_app/models/supply_order_models.dart';
import 'package:tawrid_app/repositories/supply_order_repository.dart';
import 'package:tawrid_app/shared/widgets/order_proposal_card.dart';

SupplyOrderItem _item(
  String name, {
  double qty = 10,
  double price = 1000,
  double free = 0,
  double? discount,
}) => SupplyOrderItem(
  id: name,
  medicineName: name,
  quantity: qty,
  unit: 'علبة',
  agreedUnitPrice: price,
  freeQuantity: free,
  discountPercentage: discount,
);

SupplyOrderDetail _order(List<SupplyOrderItem> items, {OrderProposal? p}) =>
    SupplyOrderDetail(
      id: 'o1',
      orderNumber: 'SO-1',
      status: SupplyOrderStatus.pending,
      supplyWarehouseId: 'w',
      warehouseName: 'مستودع النور',
      warehousePhone: '',
      warehouseCity: 'دمشق',
      warehouseGovernorate: 'دمشق',
      invoiceCreated: false,
      createdOn: DateTime(2026, 12, 29),
      items: items,
      pendingProposal: p,
    );

final _proposed = [_item('أ', free: 2, discount: 10), _item('ج', qty: 5, price: 400)];

class _Repo implements SupplyOrderRepository {
  SupplyOrderDetail order = _order(
    [_item('أ'), _item('ب', qty: 4, price: 500)],
    p: OrderProposal(
      id: 'p1',
      note: 'لا يتوفّر ب',
      createdOn: DateTime(2026, 12, 29),
      items: _proposed,
    ),
  );
  (String, bool)? decided;

  @override
  Future<SupplyOrderDetail> getOrderById(String id) async => order;

  @override
  Future<List<StatusHistoryItem>> getOrderHistory(String id) async => const [];

  @override
  Future<void> decideOrderProposal(
    String id,
    String proposalId, {
    required bool accept,
  }) async {
    decided = (proposalId, accept);
    order = _order(accept ? _proposed : order.items);
  }

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

Future<_Repo> _pump(WidgetTester tester) async {
  tester.view.physicalSize = const Size(393, 1800);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  final repo = _Repo();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [supplyOrderRepositoryProvider.overrideWithValue(repo)],
      child: MaterialApp(
        theme: AppTheme.light,
        home: const Directionality(
          textDirection: TextDirection.rtl,
          child: PhOrderDetailPage(orderId: 'o1'),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return repo;
}

void main() {
  // الخطّ الحقيقي: خطّ الاختبار الافتراضي مربّعاتٌ بضعف العرض، فيُنذر
  // بفيضٍ لا يقع على شاشة.
  setUpAll(() async {
    final bytes = File('assets/fonts/Cairo-Regular.ttf').readAsBytesSync();
    await (FontLoader('Cairo')
          ..addFont(Future.value(ByteData.sublistView(bytes))))
        .load();
  });

  testWidgets('البطاقة تعرض الفرق والإجماليين، والموافقة تُعدّل الطلبية', (
    tester,
  ) async {
    final repo = await _pump(tester);

    expect(find.text('لا يتوفّر ب'), findsOneWidget);
    expect(find.text('البونص: 0 ← 2 · الحسم: 0٪ ← 10٪'), findsOneWidget);
    expect(find.text('حُذف (4 علبة)'), findsOneWidget);
    expect(find.text('5 علبة · 400 ل.س'), findsOneWidget);
    expect(find.text('11,000 ل.س'), findsOneWidget);
    expect(find.text('كان 12,000 ل.س'), findsOneWidget);

    await tester.tap(find.text('موافقة'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();

    expect(repo.decided, ('p1', true));
    expect(find.byType(OrderProposalCard), findsNothing);
    expect(find.text('ج'), findsOneWidget);
    expect(find.text('ب'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('الرفض يُبقي الأصناف', (tester) async {
    final repo = await _pump(tester);
    await tester.tap(find.text('رفض التعديل'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(repo.decided, ('p1', false));
    expect(find.text('ب'), findsOneWidget);
  });

  test('ما لم يتغيّر لا يُذكر في الفرق', () {
    final items = [_item('أ'), _item('ب')];
    expect(diffOrderItems(items, items, 'SYP'), isEmpty);
  });
}
