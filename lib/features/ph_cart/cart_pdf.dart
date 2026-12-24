import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'package:tawrid_app/models/cart_models.dart';
import 'package:tawrid_app/shared/pdf/pdf_fonts.dart';
import 'package:tawrid_app/shared/pdf/pdf_theme.dart';
import 'package:tawrid_app/shared/utils/money.dart';

// تصدير مجموعة مستودع من السلّة إلى PDF — ورقة طلبٍ تُرسَل إلى المستودع
// أو تُراجَع قبل الإتمام.
//
// **ورقةٌ لكل مستودع لا ورقةٌ للسلّة**: وحدة الإتمام في هذا التطبيق
// مستودعٌ واحد (انظر `CartWarehouseGroup`)، ورأس الورقة هو المستودع.
// فجمعُ مستودعين في ورقةٍ برأسٍ واحد يكذب على قارئها، وبعملتين يجمع
// ليرةً على دولار في سطرٍ لا يدلّ على شيء.

/// قيمة البونص = الكمية المجانية × سعر الوحدة.
///
/// هذا هو «الخصم» في هذا النموذج: `lineTotal` لا يتضمّن المجاني أصلاً
/// (انظر `CartItem.freeQuantity`)، فالصيدليّ يستلم بضاعةً قيمتها
/// `total + قيمة البونص` ويدفع `total`. الفرقُ بينهما حسمٌ فعليّ ولو لم
/// يحمل الخادم حقلاً باسمه.
double _bonusValueOf(CartItem i) => i.freeQuantity * i.unitPrice;

double cartGroupBonusValue(CartWarehouseGroup g) =>
    g.items.fold(0.0, (s, i) => s + _bonusValueOf(i));

/// يبني ورقة الطلب لمجموعة مستودعٍ واحدة.
Future<Uint8List> buildCartGroupPdf({
  required CartWarehouseGroup group,
  required String pharmacyName,
  required DateTime date,
}) async {
  final theme = await PdfFonts.theme();
  final logo = await PdfLogo.image();
  final doc = pw.Document();

  final currency = group.currency;
  final tag = currencySymbol(currency);
  final dateStr = date.toLocal().toString().split(' ').first;

  final bonusValue = cartGroupBonusValue(group);
  // ما كان سيُدفع لولا البونص — والمستحق هو `group.total` كما هو.
  final grossAmount = group.total + bonusValue;

  final freeUnits = group.items.fold(0.0, (s, i) => s + i.freeQuantity);
  final totalUnits = group.items.fold(0.0, (s, i) => s + i.quantity);

  /// وحدةٌ واحدة تجمع كل الأصناف، أو null حين تختلف (أو لا صنف).
  final units = group.items.map((i) => i.unit).toSet();
  final sharedUnit = units.length == 1 ? units.first : null;

  /// النقص عن الحدّ الأدنى — يُشتقّ من رقمَي الورقة نفسها: الحدّ المطبوع
  /// في الملاحظات والمجموع المطبوع تحت الجدول. و`group.missingAmount`
  /// لا يُقرأ هنا: يصل من الخادم محسوباً وقتَ جلب السلّة وعلى أساسه هو
  /// (قد يكون قيمة البضاعة قبل الخصم)، بينما الشاشة تُعيد حسابه محلياً
  /// عند كل تغيير كمية. فكانت الورقة تطبع «الحدّ ٥٠» و«المجموع ٤٩٫٩٢»
  /// ثم «ينقص ٧٫٨٤» — ثلاثةُ أرقامٍ لا يصدّق بعضها بعضاً أمام قارئها.
  final minimum = group.minimumOrderAmount;
  final shortfall = group.shortfall;

  doc.addPage(
    pw.MultiPage(
      textDirection: pw.TextDirection.rtl,
      theme: theme,
      pageFormat: PdfPageFormat.a4,
      margin: PdfTheme.pageMargin,
      footer: PdfTheme.pageNumber,
      build: (ctx) => [
        // ── الرأس: المستودع ───────────────────────────────────────────
        PdfTheme.header(
          logo: logo,
          title: group.warehouseName,
          city: group.city.isEmpty
              ? (group.governorate.isEmpty ? null : group.governorate)
              : 'مدينة ${group.city}',
        ),
        pw.SizedBox(height: 10),

        pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Expanded(
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  PdfTheme.labelled('الصيدلية', pharmacyName),
                  pw.SizedBox(height: 4),
                  PdfTheme.labelled('عدد الأصناف', '${group.items.length}'),
                ],
              ),
            ),
            pw.SizedBox(width: 24),
            pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.end,
              children: [
                PdfTheme.labelled('المستند', 'طلب شراء (مسوّدة من السلّة)'),
                pw.SizedBox(height: 4),
                PdfTheme.labelled('التاريخ', dateStr),
              ],
            ),
          ],
        ),

        pw.SizedBox(height: 14),

        // ── جدول الأصناف ──────────────────────────────────────────────
        // الدواء أوّلاً كما يُقرأ: الاسم هو مفتاح السطر، وما بعده أرقامٌ
        // تُسنَد إليه. والبونص عمودان لا واحد — الكمية المجانية شيء
        // وقيمتها شيءٌ آخر، ودمجهما يُخفي أحدهما.
        //
        // الأعمدة مكتوبةٌ معكوسةً عمداً — آخرُ عنصرٍ في المصفوفة هو أوّل
        // ما يُقرأ: `pw.Table` في حزمة pdf لا يعرف الاتجاه (لا ذكر له في
        // `table.dart`) فيرصف يساراً مهما كان `textDirection` الصفحة.
        // وصفُّ المجاميع تحته `pw.Row` — وهذا يحترم الاتجاه وينقلب. فكان
        // الجدول يبدأ بالدواء يساراً والمجاميعُ تبدأ بالمجموع يميناً،
        // فلا يقع رقمٌ تحت عموده.
        pw.TableHelper.fromTextArray(
          headers: [
            'الإجمالي\n($tag)',
            'قيمة البونص\n($tag)',
            'البونص\n(مجاناً)',
            'الكمية',
            'سعر الوحدة\n($tag)',
            'الوحدة',
            'الدواء',
          ],
          data: group.items.map((i) {
            final bonus = _bonusValueOf(i);
            return [
              formatAmount(i.lineTotal, currency),
              bonus > 0 ? formatAmount(bonus, currency) : '—',
              i.freeQuantity > 0 ? '+${formatQuantity(i.freeQuantity)}' : '—',
              formatQuantity(i.quantity),
              formatAmount(i.unitPrice, currency),
              i.unit,
              i.medicineName,
            ];
          }).toList(),
          headerStyle: pw.TextStyle(
            fontWeight: pw.FontWeight.bold,
            color: PdfColors.white,
            fontSize: 10,
          ),
          headerDecoration: const pw.BoxDecoration(color: PdfTheme.brand),
          cellAlignment: pw.Alignment.center,
          // اسم الدواء وحده يُحاذى إلى بداية القراءة: توسيطُ نصٍّ طويل
          // بجانب أرقامٍ موسّطة يُضيّع أوّل الاسم على العين.
          cellAlignments: {6: pw.Alignment.centerRight},
          cellStyle: const pw.TextStyle(fontSize: 10),
          oddRowDecoration: const pw.BoxDecoration(color: PdfTheme.rowAlt),
          border: pw.TableBorder.all(color: PdfTheme.brandLight, width: 0.5),
          columnWidths: {
            0: const pw.FlexColumnWidth(1.5),
            1: const pw.FlexColumnWidth(1.3),
            2: const pw.FlexColumnWidth(1),
            3: const pw.FixedColumnWidth(42),
            4: const pw.FlexColumnWidth(1.4),
            5: const pw.FlexColumnWidth(1),
            6: const pw.FlexColumnWidth(3.2),
          },
        ),

        // صفّ المجاميع تحت الجدول مباشرةً — بمحاذاة أعمدته.
        pw.Container(
          decoration: const pw.BoxDecoration(color: PdfTheme.brandLight),
          padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          child: pw.Row(
            children: [
              pw.Expanded(
                flex: 5,
                child: pw.Text(
                  'المجموع',
                  style: pw.TextStyle(
                    fontWeight: pw.FontWeight.bold,
                    fontSize: 11,
                  ),
                  textAlign: pw.TextAlign.right,
                ),
              ),
              pw.Expanded(
                child: pw.Text(
                  freeUnits > 0 ? '+${formatQuantity(freeUnits)}' : '—',
                  style: pw.TextStyle(
                    fontWeight: pw.FontWeight.bold,
                    fontSize: 11,
                  ),
                  textAlign: pw.TextAlign.center,
                ),
              ),
              pw.Expanded(
                child: pw.Text(
                  bonusValue > 0 ? formatAmount(bonusValue, currency) : '—',
                  style: pw.TextStyle(
                    fontWeight: pw.FontWeight.bold,
                    fontSize: 11,
                  ),
                  textAlign: pw.TextAlign.center,
                ),
              ),
              pw.Expanded(
                child: pw.Text(
                  formatAmount(group.total, currency),
                  style: pw.TextStyle(
                    fontWeight: pw.FontWeight.bold,
                    fontSize: 11,
                  ),
                  textAlign: pw.TextAlign.center,
                ),
              ),
            ],
          ),
        ),

        pw.SizedBox(height: 16),

        // ── التذييل: ملاحظات + ملخّص الطلب ────────────────────────────
        pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Expanded(
              flex: 5,
              child: pw.Container(
                padding: const pw.EdgeInsets.all(10),
                decoration: PdfTheme.boxed,
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.end,
                  children: [
                    pw.Text(
                      'ملاحظات:',
                      style: pw.TextStyle(
                        fontWeight: pw.FontWeight.bold,
                        fontSize: 11,
                      ),
                    ),
                    pw.SizedBox(height: 6),
                    // المسوّدة تُقرأ مسوّدةً: الورقة تخرج قبل الإتمام،
                    // والأسعار مجمَّدة وقت الإضافة لا وقت الطباعة.
                    _note('هذه مسوّدة من السلّة ولم تُنشأ بها طلبية بعد.'),
                    _note('الأسعار مجمَّدة وقت إضافة الصنف إلى السلّة.'),
                    _note('البونص يتبع الكمية — تغييرها يغيّره.'),
                    if (minimum != null)
                      _note(
                        'الحدّ الأدنى لطلبية هذا المستودع: '
                        '${formatMoneyWith(minimum, currency)}.',
                      ),
                    // العاقبة مكتوبةٌ مع النقص: الزرّ معطَّلٌ في الشاشة
                    // دونه، وقارئُ الورقة لا يرى الزرّ.
                    if (shortfall > 0)
                      _note(
                        'ينقص ${formatMoneyWith(shortfall, currency)} '
                        'لبلوغ الحدّ الأدنى — ولا تُنشأ الطلبية قبل بلوغه.',
                      ),
                  ],
                ),
              ),
            ),
            pw.SizedBox(width: 12),
            pw.Expanded(
              flex: 4,
              child: pw.Container(
                decoration: PdfTheme.boxed,
                child: pw.Column(
                  children: [
                    PdfTheme.summaryRow('عدد الأصناف', '${group.items.length}'),
                    pw.Divider(color: PdfTheme.brandLight, thickness: 0.5),
                    // الوحدة تُذكَر حين تكون واحدةً لكل الأصناف فقط:
                    // «١٢ عبوة» كذبٌ على مجموعةٍ فيها عبواتٌ وشرائط،
                    // و `items.first.unit` كان يُسقط الورقة لو خلت.
                    PdfTheme.summaryRow(
                      'إجمالي الكميات',
                      sharedUnit == null
                          ? formatQuantity(totalUnits)
                          : '${formatQuantity(totalUnits)} $sharedUnit',
                    ),
                    pw.Divider(color: PdfTheme.brandLight, thickness: 0.5),
                    PdfTheme.summaryRow(
                      'قيمة البضاعة قبل الخصم',
                      formatMoneyWith(grossAmount, currency),
                    ),
                    pw.Divider(color: PdfTheme.brandLight, thickness: 0.5),
                    // «الخصم» هنا هو قيمة ما يُستلم مجاناً — لا حقلَ حسمٍ
                    // منفصلاً في النموذج، والتسمية تقول ذلك صراحةً كي لا
                    // يُفهم أنه تخفيضٌ على السعر.
                    PdfTheme.summaryRow(
                      'الخصم (قيمة البونص المجاني)',
                      bonusValue > 0
                          ? '− ${formatMoneyWith(bonusValue, currency)}'
                          : '0',
                    ),
                    pw.Divider(color: PdfTheme.brandLight, thickness: 0.5),
                    PdfTheme.summaryRow(
                      'البونص المجاني',
                      freeUnits > 0
                          ? '${formatQuantity(freeUnits)} مجاناً'
                          : '—',
                    ),
                    pw.Divider(color: PdfTheme.brand, thickness: 1),
                    PdfTheme.summaryRow(
                      'المبلغ المستحق',
                      formatMoneyWith(group.total, currency),
                      emphasis: true,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),

        pw.SizedBox(height: 20),
        PdfTheme.originBanner(),
      ],
    ),
  );

  return doc.save();
}

pw.Widget _note(String text) => pw.Text(
  '- $text',
  style: const pw.TextStyle(fontSize: 10, color: PdfTheme.grey),
);
