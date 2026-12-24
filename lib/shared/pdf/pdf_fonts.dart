import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/widgets.dart' as pw;

// خطّ الورق — من أصول الحزمة لا من شبكة Google.
//
// كانت المواضع الأربعة التي تُصدّر PDF تستدعي `PdfGoogleFonts.cairo*`،
// وهي تُنزّل الخطّ عند كل تصدير: بلا اتصالٍ يفشل التصدير، فيضغط الصيدليّ
// «مشاركة الفاتورة» فيرى رسالة خطأ لا ورقة. والخطّ نفسه تحتاجه الشاشة
// أصلاً، فصار مُضمَّناً في الحزمة (pubspec: fonts) والورق يقرأ منه.
abstract final class PdfFonts {
  static Future<pw.ThemeData>? _pending;

  /// ثيم الورق بخطّ Cairo. التحميل والتحليل مرّةً واحدة لكل تشغيل:
  /// ٩٢ ك.ب تُفَكّ لكل تصدير كانت ثمناً بلا مقابل.
  static Future<pw.ThemeData> theme() async {
    final pending = _pending ??= _load();
    try {
      return await pending;
    } catch (_) {
      // لا يُحتفظ بفشلٍ في الذاكرة فيُعيد نفسه على كل محاولة بعده.
      _pending = null;
      rethrow;
    }
  }

  static Future<pw.ThemeData> _load() async => pw.ThemeData.withFont(
    base: pw.Font.ttf(await rootBundle.load('assets/fonts/Cairo-Regular.ttf')),
    bold: pw.Font.ttf(await rootBundle.load('assets/fonts/Cairo-Bold.ttf')),
  );
}

// شعار العلامة في رأس كل ورقة — الصورة نفسها التي تُقلع بها الشاشة، لا
// نصّاً في مربّع. يُحمَّل ويُفَكّ مرّةً واحدة لكل تشغيل كالخطّ تماماً.
abstract final class PdfLogo {
  static Future<pw.MemoryImage>? _pending;

  static Future<pw.MemoryImage> image() async {
    final pending = _pending ??= _load();
    try {
      return await pending;
    } catch (_) {
      _pending = null;
      rethrow;
    }
  }

  static Future<pw.MemoryImage> _load() async => pw.MemoryImage(
    (await rootBundle.load('assets/images/logo.png')).buffer.asUint8List(),
  );
}
