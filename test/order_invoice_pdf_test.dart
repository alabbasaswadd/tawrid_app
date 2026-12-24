// فاتورة الطلبية — ورقةٌ واحدة تُصدَّر من الشاشتين، وخطُّها من أصول
// الحزمة لا من شبكة Google.
//
// قبل هذا كانت `PdfGoogleFonts.cairo*` تُنزّل الخطّ عند كل تصدير: ورقةٌ
// لا تخرج دون اتصال. وما يحرسه هذا الملف أمران: أن الأصل ما يزال مُعلَناً
// في pubspec (حذفُه منه يُسقط كل تصدير في التطبيق)، وأن الورقة تُبنى
// للجهتين بأصنافٍ على حافّاتها — بلا سعرٍ متَّفق، وبلا سجلّ حالات،
// وبأربعين صنفاً تمتدّ على صفحات.
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:tawrid_app/models/enums.dart';
import 'package:tawrid_app/models/supply_order_models.dart';
import 'package:tawrid_app/shared/pdf/order_invoice_pdf.dart';

SupplyOrderItem _item({
  String name = 'باراسيتامول ٥٠٠ ملغ',
  double qty = 10,
  double? price = 5000,
  double free = 0,
  double? bonusPercentage,
}) => SupplyOrderItem(
  id: '$name-$qty',
  medicineName: name,
  quantity: qty,
  unit: 'عبوة',
  agreedUnitPrice: price,
  bonusPercentage: bonusPercentage,
  freeQuantity: free,
);

SupplyOrderDetail _order({
  List<SupplyOrderItem>? items,
  String? notes,
  String currency = 'SYP',
  String city = 'دمشق',
  String phone = '0111234567',
}) => SupplyOrderDetail(
  id: 'o1',
  orderNumber: 'ORD-2026-0042',
  status: SupplyOrderStatus.delivered,
  supplyWarehouseId: 'w1',
  warehouseName: 'مستودع الشفاء',
  warehousePhone: phone,
  warehouseCity: city,
  warehouseGovernorate: 'ريف دمشق',
  notes: notes,
  currency: currency,
  invoiceCreated: true,
  createdOn: DateTime(2026, 12, 20),
  items: items ?? [_item()],
  pharmacyName: 'صيدلية النور',
  pharmacyCity: 'حلب',
);

StatusHistoryItem _history() => StatusHistoryItem(
  id: 'h1',
  oldStatus: SupplyOrderStatus.pending,
  newStatus: SupplyOrderStatus.delivered,
  changedByName: 'أحمد',
  changedAt: DateTime(2026, 12, 21, 10, 30),
);

Future<List<int>> _build(
  SupplyOrderDetail order, {
  InvoiceSide side = InvoiceSide.pharmacy,
  List<StatusHistoryItem> history = const [],
}) async {
  final total = order.items.fold<double>(
    0,
    (s, i) => s + (i.agreedUnitPrice ?? 0) * i.quantity,
  );
  final bytes = await buildOrderInvoicePdf(
    order: order,
    history: history,
    total: total,
    side: side,
  );
  expect(bytes.length, greaterThan(1000), reason: 'ورقة فارغة أو مبتورة');
  expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
  return bytes;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('الخطّ من أصول الحزمة — لا شبكة', () async {
    // الأربعة مُعلَنة في pubspec: الشاشة تستعمل الأوزان الأربعة،
    // والورق يستعمل العاديّ والعريض.
    for (final f in [
      'Cairo-Regular',
      'Cairo-Medium',
      'Cairo-SemiBold',
      'Cairo-Bold',
    ]) {
      final data = await rootBundle.load('assets/fonts/$f.ttf');
      expect(data.lengthInBytes, greaterThan(50000), reason: '$f ناقص');
    }
  });

  test('Cairo مُضمَّن في المُخرَج — فلا تخرج العربية مربّعات', () async {
    final bytes = await _build(_order());
    expect(String.fromCharCodes(bytes), contains('Cairo'));
  });

  group('تُبنى للجهتين', () {
    for (final side in InvoiceSide.values) {
      test('${side.name}: الحالة العادية', () async {
        await _build(_order(), side: side, history: [_history()]);
      });

      test('${side.name}: بلا سجلّ حالات', () async {
        await _build(_order(), side: side);
      });
    }
  });

  group('حافّات', () {
    test('صنفٌ بلا سعرٍ متَّفق عليه', () async {
      await _build(_order(items: [_item(price: null), _item()]));
    });

    test('بونصٌ بالنسبة القديمة يُحتسب', () async {
      expect(orderFreeUnitsOf(_item(qty: 20, bonusPercentage: 10)), 2);
      // الكمية الصريحة تسبق النسبة حين تجتمعان.
      expect(
        orderFreeUnitsOf(_item(qty: 20, free: 5, bonusPercentage: 10)),
        5,
      );
      await _build(_order(items: [_item(qty: 20, bonusPercentage: 10)]));
    });

    test('طلبيةٌ بلا أصناف لا تُسقط التوليد', () async {
      await _build(_order(items: []));
    });

    test('بلا مدينةٍ ولا هاتفٍ للمستودع', () async {
      await _build(_order(city: '', phone: ''), side: InvoiceSide.warehouse);
    });

    test('ملاحظةٌ طويلة واسمُ دواءٍ طويل', () async {
      await _build(
        _order(
          notes: 'يُرجى التسليم صباحاً قبل العاشرة، والتنسيق مع الصيدلانيّة '
              'المسؤولة قبل الوصول بساعة.',
          items: [
            _item(
              name: 'أموكسيسيلين + حمض الكلافولانيك ٨٧٥/١٢٥ ملغ أقراص '
                  'مغلّفة علبة ١٤ قرصاً — إنتاج مخابر الأمل الدوائية',
              qty: 24,
              free: 4,
            ),
          ],
        ),
      );
    });

    test('أربعون صنفاً تمتدّ على صفحات', () async {
      await _build(
        _order(
          items: List.generate(
            40,
            (i) => _item(name: 'دواء رقم ${i + 1}', qty: (i + 1).toDouble()),
          ),
        ),
        history: [_history()],
      );
    });

    test('عملةٌ غير الليرة', () async {
      await _build(_order(currency: 'USD'));
    });
  });
}
