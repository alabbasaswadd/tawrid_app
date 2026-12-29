import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:tawrid_app/models/supply_order_models.dart';
import 'package:tawrid_app/shared/pdf/pdf_fonts.dart';
import 'package:tawrid_app/shared/pdf/pdf_theme.dart';
import 'package:tawrid_app/shared/utils/money.dart';

// فاتورة الطلبية — ورقةٌ واحدة للجهتين.
//
// كانت نسختين: واحدة في شاشة الصيدلي وأخرى في شاشة المستودع، ٣٤٠ سطراً
// متطابقةً إلا في فوارق تراكمت بالسهو لا بالقصد — هامشٌ ٤٠ هنا و٣٢ هناك،
// ورؤوس جدولٍ «التسلسل/السعر الفردي» مقابل «#/السعر»، وتذييلٌ «تم الشراء
// عبر» مقابل «تم عبر». ورقةٌ واحدة عن طلبيةٍ واحدة لا ينبغي أن تختلف
// باختلاف مَن ضغط زرّ التصدير.
//
// الفرق الحقيقي الوحيد كتلةُ التواقيع: نسخة المستودع ورقةُ تسليمٍ تُوقَّع
// عند الاستلام، ونسخة الصيدلي فاتورةٌ مذيَّلة بتحيّة المستودع.

enum InvoiceSide { pharmacy, warehouse }

/// الكمية المجانية الفعلية للصنف — تأتي محسوبةً من الخادم (شرائح مركَّبة)،
/// وتُشتقّ من النسبة القديمة للطلبيات التي سبقت الشرائح. تعريفٌ واحد
/// تستعمله الشاشتان والفاتورة معاً.
double orderFreeUnitsOf(SupplyOrderItem i) => i.freeQuantity > 0
    ? i.freeQuantity
    : i.quantity * ((i.bonusPercentage ?? 0) / 100);

Future<Uint8List> buildOrderInvoicePdf({
  required SupplyOrderDetail order,
  required List<StatusHistoryItem> history,
  required double total,
  required InvoiceSide side,
}) async {
  final theme = await PdfFonts.theme();
  final logo = await PdfLogo.image();
  final doc = pw.Document();

  // عملة الفاتورة من الطلبية نفسها — فاتورةٌ بالدولار كانت تُطبع موسومةً
  // «ل.س» قبل أن تحمل الطلبية عملتها.
  final currency = order.currency;
  final tag = currencySymbol(currency);
  final dateStr = order.createdOn.toLocal().toString().split(' ').first;

  // قيمة البونص = الكمية المجانية × سعر الوحدة.
  var totalBonus = 0.0;
  for (final i in order.items) {
    if (i.agreedUnitPrice == null) continue;
    totalBonus += orderFreeUnitsOf(i) * i.agreedUnitPrice!;
  }
  // [total] قبل الحسم؛ وعمود «الإجمالي» ومجموعُه بعده.
  final discount = order.discountTotal;
  final netAmount = total - discount - totalBonus;

  doc.addPage(
    pw.MultiPage(
      textDirection: pw.TextDirection.rtl,
      theme: theme,
      pageFormat: PdfPageFormat.a4,
      margin: PdfTheme.pageMargin,
      footer: PdfTheme.pageNumber,
      build: (ctx) => [
        PdfTheme.header(
          logo: logo,
          title: order.warehouseName,
          subtitle: 'فاتورة توريد رسمية',
          city: order.warehouseCity.isEmpty
              ? null
              : 'مدينة ${order.warehouseCity}',
          phone: order.warehousePhone,
        ),
        pw.SizedBox(height: 10),

        // ── بيانات الطلبية والعميل ───────────────────────────────────────
        pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Expanded(
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  PdfTheme.labelled('العميل', order.pharmacyName ?? '—'),
                  if ((order.pharmacyCity ?? '').isNotEmpty) ...[
                    pw.SizedBox(height: 4),
                    PdfTheme.labelled('المدينة', order.pharmacyCity!),
                  ],
                  pw.SizedBox(height: 4),
                  PdfTheme.labelled('طريقة الدفع', 'آجل'),
                ],
              ),
            ),
            pw.SizedBox(width: 24),
            pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.end,
              children: [
                PdfTheme.labelled('رقم الطلبية', order.orderNumber),
                pw.SizedBox(height: 4),
                PdfTheme.labelled('التاريخ', dateStr),
                pw.SizedBox(height: 4),
                PdfTheme.labelled('العملة', tag),
              ],
            ),
          ],
        ),
        pw.SizedBox(height: 14),

        // ── جدول الأصناف ─────────────────────────────────────────────────
        // معكوسٌ عمداً: آخرُ عمودٍ في المصفوفة أوّلُ ما يُقرأ. `pw.Table`
        // لا يعرف الاتجاه فيرصف يساراً، وصفُّ المجموع تحته `pw.Row` يحترمه
        // فينقلب — فلا يحاذي المجموعُ عمودَه إلا بعكس الجدول.
        pw.TableHelper.fromTextArray(
          headers: [
            'البونص ($tag)',
            'الإجمالي ($tag)',
            'حسم%',
            'العدد',
            'السعر ($tag)',
            'الصنف',
            '#',
          ],
          data: order.items.asMap().entries.map((e) {
            final i = e.value;
            final bonusVal = i.agreedUnitPrice == null
                ? 0.0
                : orderFreeUnitsOf(i) * i.agreedUnitPrice!;
            return [
              bonusVal > 0 ? formatAmount(bonusVal, currency) : '0',
              i.agreedUnitPrice == null
                  ? '—'
                  : formatAmount(i.lineTotal, currency),
              (i.discountPercentage ?? 0) > 0
                  ? '${formatQuantity(i.discountPercentage!)}%'
                  : '0',
              formatQuantity(i.quantity),
              i.agreedUnitPrice == null
                  ? '—'
                  : formatAmount(i.agreedUnitPrice!, currency),
              i.medicineName,
              '${e.key + 1}',
            ];
          }).toList(),
          headerStyle: pw.TextStyle(
            fontWeight: pw.FontWeight.bold,
            color: PdfColors.white,
            fontSize: 10,
          ),
          headerDecoration: const pw.BoxDecoration(color: PdfTheme.brand),
          cellAlignment: pw.Alignment.center,
          cellStyle: const pw.TextStyle(fontSize: 10),
          oddRowDecoration: const pw.BoxDecoration(color: PdfTheme.rowAlt),
          border: pw.TableBorder.all(color: PdfTheme.brandLight, width: 0.5),
          columnWidths: {
            0: const pw.FlexColumnWidth(1.2),
            1: const pw.FlexColumnWidth(1.4),
            2: const pw.FixedColumnWidth(40),
            3: const pw.FixedColumnWidth(38),
            4: const pw.FlexColumnWidth(1.4),
            5: const pw.FlexColumnWidth(3),
            6: const pw.FixedColumnWidth(28),
          },
        ),

        // صف المجموع الكلي — يحاذي عمودَي «الإجمالي» و«البونص» فوقه.
        pw.Container(
          decoration: const pw.BoxDecoration(color: PdfTheme.brandLight),
          padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          child: pw.Row(
            children: [
              pw.Expanded(
                flex: 5,
                child: pw.Text(
                  'المجموع الكلي',
                  style: pw.TextStyle(
                    fontWeight: pw.FontWeight.bold,
                    fontSize: 11,
                  ),
                  textAlign: pw.TextAlign.right,
                ),
              ),
              pw.SizedBox(width: 4),
              pw.Expanded(
                flex: 1,
                child: pw.Text(
                  formatAmount(total - discount, currency),
                  style: pw.TextStyle(
                    fontWeight: pw.FontWeight.bold,
                    fontSize: 11,
                  ),
                  textAlign: pw.TextAlign.center,
                ),
              ),
              pw.Expanded(
                flex: 1,
                child: pw.Text(
                  totalBonus > 0 ? formatAmount(totalBonus, currency) : '0',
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

        // ── الملاحظات وملخّص المبالغ ─────────────────────────────────────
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
                    for (final note in [
                      '- الأسعار شاملة الضريبة.',
                      '- يُمنع إعادة الصرف إلا بموافقة خطية.',
                      '- يُرجى التأكد من مطابقة الأصناف عند الاستلام.',
                      if (order.notes != null && order.notes!.isNotEmpty)
                        '- ${order.notes}',
                    ])
                      pw.Text(
                        note,
                        style: const pw.TextStyle(
                          fontSize: 10,
                          color: PdfTheme.grey,
                        ),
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
                    PdfTheme.summaryRow(
                      'إجمالي المبلغ قبل الحسم والبونص',
                      formatMoneyWith(total, currency),
                    ),
                    pw.Divider(color: PdfTheme.brandLight, thickness: 0.5),
                    PdfTheme.summaryRow(
                      'إجمالي الحسم',
                      discount > 0 ? formatMoneyWith(discount, currency) : '0',
                    ),
                    pw.Divider(color: PdfTheme.brandLight, thickness: 0.5),
                    PdfTheme.summaryRow(
                      'إجمالي البونص',
                      totalBonus > 0
                          ? formatMoneyWith(totalBonus, currency)
                          : '0',
                    ),
                    pw.Divider(color: PdfTheme.brand, thickness: 1),
                    PdfTheme.summaryRow(
                      'المبلغ المستحق',
                      formatMoneyWith(netAmount, currency),
                      emphasis: true,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        pw.SizedBox(height: 18),

        // ── سجل حالات الطلبية ────────────────────────────────────────────
        if (history.isNotEmpty) ...[
          pw.Text(
            'سجل حالات الطلبية',
            style: pw.TextStyle(
              fontSize: 12,
              fontWeight: pw.FontWeight.bold,
              color: PdfTheme.brand,
            ),
          ),
          pw.SizedBox(height: 6),
          pw.TableHelper.fromTextArray(
            // معكوسٌ كجدول الأصناف: «الحالة السابقة» أوّل ما يُقرأ يميناً.
            headers: ['التاريخ', 'بواسطة', 'الحالة الجديدة', 'الحالة السابقة'],
            data: history
                .map(
                  (h) => [
                    h.changedAt.toLocal().toString().substring(0, 16),
                    h.changedByName,
                    h.newStatus.label,
                    h.oldStatus.label,
                  ],
                )
                .toList(),
            headerStyle: pw.TextStyle(
              fontWeight: pw.FontWeight.bold,
              color: PdfColors.white,
              fontSize: 9,
            ),
            headerDecoration: const pw.BoxDecoration(color: PdfTheme.brand),
            cellStyle: const pw.TextStyle(fontSize: 9),
            cellAlignment: pw.Alignment.center,
            border: pw.TableBorder.all(color: PdfTheme.brandLight, width: 0.5),
          ),
          pw.SizedBox(height: 18),
        ],

        _signatures(side, order),
        pw.SizedBox(height: 20),
        PdfTheme.originBanner(),
      ],
    ),
  );

  return doc.save();
}

/// التواقيع — الفرق الوحيد بين النسختين.
pw.Widget _signatures(InvoiceSide side, SupplyOrderDetail order) {
  const labelStyle = pw.TextStyle(fontSize: 11, color: PdfTheme.grey);

  pw.Widget signatureLine(String label) => pw.Column(
    crossAxisAlignment: pw.CrossAxisAlignment.start,
    children: [
      pw.Text(label, style: labelStyle),
      pw.SizedBox(height: 20),
      pw.Container(width: 100, height: 1, color: PdfTheme.grey),
    ],
  );

  return pw.Row(
    mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
    children: switch (side) {
      // ورقة تسليم: سطران يُوقَّعان يداً بيد عند تسليم البضاعة.
      InvoiceSide.warehouse => [
        signatureLine('مستلم الصيدلية'),
        signatureLine('مندوب التسليم'),
      ],
      // فاتورةٌ وصلت بيد الصيدلي: توقيع مدير المستودع وتحيّته.
      InvoiceSide.pharmacy => [
        signatureLine('مدير المستودع'),
        pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.end,
          children: [
            pw.Text('مع تحياتنا', style: labelStyle),
            pw.SizedBox(height: 4),
            pw.Text(
              order.warehouseName,
              style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold),
            ),
            if (order.warehouseCity.isNotEmpty)
              pw.Text(
                'مدينة ${order.warehouseCity}',
                style: const pw.TextStyle(fontSize: 10, color: PdfTheme.grey),
              ),
          ],
        ),
      ],
    },
  );
}
