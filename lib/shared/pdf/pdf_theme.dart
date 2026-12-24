import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

// لغة الأوراق المطبوعة — لونٌ وتشريحٌ واحد لكل ما يخرج من التطبيق ورقاً.
//
// كانت ألوان الفاتورة ورأسها وصفوف ملخّصها مكرّرةً حرفياً في كل شاشة
// تُصدّر PDF، فأيّ تعديل على الهوية كان يلزمه أن يُطارَد في ثلاثة أماكن
// — وما يُنسى منها يصير ورقةً بلونٍ قديم بيد صيدليّ.
//
// ملاحظة: `pw.FontWeight` خارج قاعدة «الوزن من الثيم» في CLAUDE.md —
// الورق لا ثيم له، ولا وضعَ داكناً يتكيّف معه.

abstract final class PdfTheme {
  /// الأخضر الداكن — نفس `TawridColors` في الشاشة، مُثبَّتاً هنا لأن
  /// حزمة pdf لا تقرأ من ThemeData.
  static const brand = PdfColor.fromInt(0xFF042623);
  static const brandLight = PdfColor.fromInt(0xFFE2EDEB);
  static const rowAlt = PdfColor.fromInt(0xFFF4F7F7);
  static const grey = PdfColors.grey700;

  static const pageMargin = pw.EdgeInsets.symmetric(
    horizontal: 32,
    vertical: 32,
  );

  /// رأس الورقة: هوية الجهة في بداية القراءة ومربّع «توريد» في نهايتها.
  static pw.Widget header({
    required String title,
    String? subtitle,
    String? city,
    String? phone,
  }) => pw.Column(
    children: [
      pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Expanded(
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.end,
              children: [
                pw.Text(
                  title,
                  style: pw.TextStyle(
                    fontSize: 22,
                    fontWeight: pw.FontWeight.bold,
                    color: brand,
                  ),
                ),
                if (subtitle != null && subtitle.isNotEmpty) ...[
                  pw.SizedBox(height: 2),
                  pw.Text(
                    subtitle,
                    style: pw.TextStyle(fontSize: 13, color: brand),
                  ),
                ],
                if (city != null && city.isNotEmpty) ...[
                  pw.SizedBox(height: 4),
                  pw.Text(
                    city,
                    style: const pw.TextStyle(fontSize: 11, color: grey),
                  ),
                ],
                if (phone != null && phone.isNotEmpty) ...[
                  pw.SizedBox(height: 2),
                  pw.Text(
                    phone,
                    style: const pw.TextStyle(fontSize: 11, color: grey),
                  ),
                ],
              ],
            ),
          ),
          pw.SizedBox(width: 16),
          pw.Container(
            padding: const pw.EdgeInsets.all(10),
            decoration: pw.BoxDecoration(
              color: brand,
              borderRadius: const pw.BorderRadius.all(pw.Radius.circular(10)),
            ),
            child: pw.Text(
              'توريد',
              style: pw.TextStyle(
                fontSize: 18,
                fontWeight: pw.FontWeight.bold,
                color: PdfColors.white,
              ),
            ),
          ),
        ],
      ),
      pw.SizedBox(height: 12),
      pw.Divider(color: brand, thickness: 1.5),
    ],
  );

  /// سطر «تسمية: قيمة» في كتلة البيانات أعلى الورقة.
  static pw.Widget labelled(String label, String value) => pw.RichText(
    text: pw.TextSpan(
      children: [
        pw.TextSpan(
          text: '$label:  ',
          style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 11),
        ),
        pw.TextSpan(text: value, style: const pw.TextStyle(fontSize: 11)),
      ],
    ),
  );

  /// سطر في صندوق ملخّص المبالغ. [emphasis] للسطر الأخير (المستحق).
  static pw.Widget summaryRow(
    String label,
    String value, {
    bool emphasis = false,
  }) => pw.Padding(
    padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    child: pw.Row(
      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
      children: [
        pw.Text(
          label,
          style: pw.TextStyle(
            fontSize: emphasis ? 11 : 10,
            fontWeight: emphasis ? pw.FontWeight.bold : pw.FontWeight.normal,
            color: emphasis ? brand : grey,
          ),
        ),
        pw.Text(
          value,
          style: pw.TextStyle(
            fontSize: emphasis ? 12 : 10,
            fontWeight: emphasis ? pw.FontWeight.bold : pw.FontWeight.normal,
            color: emphasis ? brand : PdfColors.black,
          ),
        ),
      ],
    ),
  );

  /// إطار صندوق الملخّص والملاحظات.
  static pw.BoxDecoration get boxed => pw.BoxDecoration(
    border: pw.Border.all(color: brandLight, width: 1),
    borderRadius: const pw.BorderRadius.all(pw.Radius.circular(6)),
  );

  /// شريط «صفحة س من ص» أسفل كل ورقة.
  static pw.Widget pageNumber(pw.Context ctx) => pw.Align(
    alignment: pw.Alignment.center,
    child: pw.Text(
      'صفحة ${ctx.pageNumber} من ${ctx.pagesCount}',
      style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey600),
    ),
  );

  /// الشريط الختامي — يُثبّت مصدر الورقة.
  static pw.Widget originBanner([
    String text = 'صدرت عبر منصة توريد الإلكترونية',
  ]) => pw.Container(
    width: double.infinity,
    decoration: pw.BoxDecoration(
      color: brandLight,
      borderRadius: const pw.BorderRadius.all(pw.Radius.circular(8)),
    ),
    padding: const pw.EdgeInsets.symmetric(horizontal: 16, vertical: 10),
    child: pw.Center(
      child: pw.Text(
        text,
        style: pw.TextStyle(
          fontSize: 12,
          fontWeight: pw.FontWeight.bold,
          color: brand,
        ),
      ),
    ),
  );
}
