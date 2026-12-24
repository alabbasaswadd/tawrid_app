import 'package:flutter_test/flutter_test.dart';
import 'package:tawrid_app/features/ph_cart/cart_pdf.dart';
import 'package:tawrid_app/models/cart_models.dart';

// ورقة السلّة تُبنى في ذاكرةٍ لا على شاشة، فلا يلتقط flutter analyze شيئاً
// من أخطائها: صفٌّ لا يتّسع، أو `items.first` على قائمةٍ خالية، أو عمودٌ
// زاد عن رؤوس الجدول — كلّها تظهر وقت التوليد وحده، وغالباً في يد صيدليّ
// ضغط «تصدير» فرأى رسالة خطأ.
//
// الخطّ من أصول الحزمة (`PdfFonts`)، فلا هذه الاختبارات تحتاج اتصالاً
// ولا التصديرُ في يد الصيدليّ.

CartItem _item({
  String name = 'باراسيتامول ٥٠٠ ملغ',
  String unit = 'عبوة',
  double qty = 10,
  double price = 5000,
  double free = 0,
}) => CartItem(
  id: '$name-$qty',
  source: CartItemSource.warehouseListing,
  medicineName: name,
  unit: unit,
  quantity: qty,
  unitPrice: price,
  lineTotal: price * qty,
  freeQuantity: free,
  currency: 'SYP',
);

CartWarehouseGroup _group({
  List<CartItem>? items,
  double? minimum,
  bool meetsMinimum = true,
  double missing = 0,
}) {
  final list = items ?? [_item()];
  return CartWarehouseGroup(
    supplyWarehouseId: 'w1',
    warehouseName: 'مستودع الشفاء',
    city: 'دمشق',
    governorate: 'ريف دمشق',
    minimumOrderAmount: minimum,
    total: list.fold(0.0, (s, i) => s + i.lineTotal),
    meetsMinimum: meetsMinimum,
    missingAmount: missing,
    currency: 'SYP',
    totalFreeQuantity: list.fold(0.0, (s, i) => s + i.freeQuantity),
    items: list,
  );
}

Future<void> _expectValidPdf(CartWarehouseGroup group) async {
  final bytes = await buildCartGroupPdf(
    group: group,
    pharmacyName: 'صيدلية النور',
    date: DateTime(2026, 12, 23),
  );
  expect(bytes.length, greaterThan(1000), reason: 'ورقة فارغة أو مبتورة');
  // توقيع ملف PDF — يضمن أن المُخرَج مستندٌ لا بايتات عشوائية.
  expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
}

void main() {
  // الخطّ يُقرأ من أصول الحزمة عبر rootBundle، وهي تحتاج ربطاً مُهيَّأً.
  TestWidgetsFlutterBinding.ensureInitialized();

  group('ورقة سلّة المستودع تُبنى', () {
    test('صنفٌ واحد بلا بونص', () => _expectValidPdf(_group()));

    test('أصناف ببونص — الخصم يُحتسب', () async {
      final g = _group(
        items: [
          _item(qty: 10, price: 5000, free: 2),
          _item(name: 'أموكسيسيلين ٥٠٠', qty: 6, price: 12000, free: 1),
        ],
      );
      // الخصم = مجموع (الكمية المجانية × سعر الوحدة).
      expect(cartGroupBonusValue(g), 2 * 5000 + 1 * 12000);
      await _expectValidPdf(g);
    });

    test('وحداتٌ مختلفة لا تُجمَع تحت وحدةٍ واحدة', () async {
      await _expectValidPdf(
        _group(
          items: [
            _item(unit: 'عبوة'),
            _item(name: 'شراب', unit: 'قارورة', qty: 3),
          ],
        ),
      );
    });

    test('دون الحدّ الأدنى — الورقة تخرج وتقول ما ينقص', () async {
      await _expectValidPdf(
        _group(minimum: 200000, meetsMinimum: false, missing: 150000),
      );
    });

    test('مجموعة خالية لا تُسقط التوليد', () async {
      await _expectValidPdf(_group(items: []));
    });

    test('اسم دواء طويل جداً لا يكسر الجدول', () async {
      await _expectValidPdf(
        _group(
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

    test('أصنافٌ كثيرة تمتدّ على أكثر من صفحة', () async {
      await _expectValidPdf(
        _group(
          items: List.generate(
            40,
            (i) => _item(name: 'دواء رقم ${i + 1}', qty: (i + 1).toDouble()),
          ),
        ),
      );
    });
  });

  // الورقة تطبع ثلاثة أرقامٍ متلازمة: الحدّ الأدنى، والمجموع، والنقص
  // بينهما. والنقص كان يُقرأ من حقل الخادم — محسوبٍ وقتَ جلب السلّة وعلى
  // أساسه هو — فتخرج ورقةٌ تقول «الحدّ ٥٠» و«المجموع ٤٩٫٩٢» ثم «ينقص
  // ٧٫٨٤». لا المحلّل يرى هذا ولا اختبارُ «الورقة تُبنى»: الورقة تُبنى
  // سليمةً وتكذب.
  group('النقص عن الحدّ الأدنى يُشتقّ لا يُقرأ', () {
    test('حقلُ الخادم يُخالف المطبوع فيُهمَل', () {
      final g = _group(minimum: 50, meetsMinimum: false, missing: 7.84);
      expect(g.total, 50000); // ١٠ × ٥٠٠٠ من العيّنة الافتراضية
      expect(g.missingAmount, 7.84, reason: 'حقل الخادم كما وصل');
      expect(g.shortfall, 0, reason: 'بُلِغ الحدّ فعلياً — فلا نقص يُطبع');
    });

    test('النقص = الحدّ ناقص المجموع', () {
      expect(cartShortfall(minimum: 50, total: 49.92), closeTo(0.08, 1e-9));
    });

    test('بلا حدٍّ أو ببلوغه: صفر', () {
      expect(cartShortfall(minimum: null, total: 10), 0);
      expect(cartShortfall(minimum: 0, total: 10), 0);
      expect(cartShortfall(minimum: 50, total: 50), 0);
      expect(cartShortfall(minimum: 50, total: 80), 0);
    });
  });
}
