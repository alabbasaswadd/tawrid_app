import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

// حارس نظام التصميم — المرحلة الرابعة من خطة التوحيد.
//
// العدّادات في `TAWRID_STATUS.md` §٦ صارت صفراً بعد هجرةٍ طويلة، وما كان
// يحرسها وثيقةٌ لا اختبار: `flutter analyze` لا يرى فرقاً بين لونٍ من
// الثيم ولونٍ مكتوبٍ بالست عشري، ولا بين `AppIcon` و`Icons.home`. وأوّل
// شاشةٍ جديدة تُعيد ما حُذف لا يشتكي منها أحد — فتعود الواحدةُ عشراً.
//
// كل قاعدةٍ هنا لها استثناءاتٌ مُسمّاةٌ بسببها. ومن أراد استثناءً جديداً
// فليكتبه هنا بسببه: الحارس يسأل «لماذا؟» مرّةً واحدة وقت الكتابة، خيرٌ
// من أن يسألها القارئ بعد سنة.

/// سطرٌ مخالف: المسار والرقم والنصّ.
typedef _Hit = ({String path, int line, String text});

/// ملفّات الورق — `pw.*` من حزمة pdf: لا ثيمَ لها ولا وضعَ داكن، فقياسُ
/// الخطّ ووزنُه ولونُه فيها صريحٌ بالضرورة.
const _paperFiles = {
  'lib/shared/pdf/pdf_theme.dart',
  'lib/shared/pdf/order_invoice_pdf.dart',
  'lib/features/ph_cart/cart_pdf.dart',
};

bool _isPaper(String path) =>
    _paperFiles.contains(path) || path.startsWith('lib/shared/pdf/');

bool _inTheme(String path) => path.startsWith('lib/app/theme/');

/// يُسقط التعليقات كي لا يُنذر الحارس من شرحٍ يذكر ما يمنعه. و`(?<!:)`
/// تُبقي `https://` سليماً.
String _code(String line) => line.replaceAll(RegExp(r'(?<!:)//.*$'), '');

List<_Hit> _scan(bool Function(String path, String code) isViolation) {
  final hits = <_Hit>[];
  final files =
      Directory('lib')
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.endsWith('.dart'))
          .toList()
        ..sort((a, b) => a.path.compareTo(b.path));

  for (final file in files) {
    final path = file.path.replaceAll(r'\', '/');
    final lines = file.readAsLinesSync();
    for (var i = 0; i < lines.length; i++) {
      final code = _code(lines[i]);
      if (isViolation(path, code)) {
        hits.add((path: path, line: i + 1, text: lines[i].trim()));
      }
    }
  }
  return hits;
}

String _report(String rule, List<_Hit> hits) => [
  '$rule — ${hits.length} مخالفة:',
  for (final h in hits) '  ${h.path}:${h.line}  ${h.text}',
].join('\n');

void main() {
  test('لا أيقونة Material: الأيقونات من AppIcon حصراً', () {
    // `\b` تستثني `AppIcons.` وحدها (لا حدَّ بين p و I).
    final re = RegExp(r'\bIcons\.\w');
    final hits = _scan((_, code) => re.hasMatch(code));
    expect(hits, isEmpty, reason: _report('Icons.*', hits));
  });

  test('لا AppBar خام: الشريط العلوي من WelcomeTopBar/InnerTopBar', () {
    final re = RegExp(r'\b(Sliver)?AppBar\(');
    final hits = _scan((_, code) => re.hasMatch(code));
    expect(hits, isEmpty, reason: _report('AppBar الخام', hits));
  });

  test('لا GoogleFonts ولا TawridColors: كلاهما حُذف', () {
    final re = RegExp(r'\b(GoogleFonts|TawridColors)\b');
    final hits = _scan((_, code) => re.hasMatch(code));
    expect(hits, isEmpty, reason: _report('رمزٌ محذوف', hits));
  });

  test('لا لون ست عشري خارج tokens.dart', () {
    final hits = _scan(
      (path, code) =>
          path != 'lib/app/theme/tokens.dart' && code.contains('Color(0x'),
    );
    expect(hits, isEmpty, reason: _report('Color(0x…)', hits));
  });

  test('لا حجم خطٍّ صلب خارج المقياس الطباعي والورق', () {
    final hits = _scan(
      (path, code) =>
          code.contains('fontSize:') &&
          path != 'lib/app/theme/app_typography.dart' &&
          !_isPaper(path) &&
          !code.contains('pw.'),
    );
    expect(hits, isEmpty, reason: _report('fontSize', hits));
  });

  test('الوزن من الثيم: ما بقي مشروطٌ وسقفه w600', () {
    // الاستثناء الوحيد تمييزُ حالةٍ يقرؤها المستخدم (غير مقروء، خطوة
    // جارية، مقطع نشط): `… ? FontWeight.w600 : null`. وما فوق w600 للثيم
    // وحده — العريض عنوانٌ وسعر، لا تمييزَ حالة.
    final heavy = RegExp(r'FontWeight\.(w[789]00|bold|black)');
    final hits = _scan((path, code) {
      if (!code.contains('FontWeight.') || _inTheme(path)) return false;
      // `pw.FontWeight` ورقٌ لا شاشة — يصحّ في طبقة الورق وحدها.
      if (code.contains('pw.FontWeight')) return !_isPaper(path);
      return heavy.hasMatch(code) ||
          !(code.contains('?') && code.contains(': null'));
    });
    expect(hits, isEmpty, reason: _report('FontWeight', hits));
  });

  test('لا لون Material خام: الثيم أو سطحٌ ثابتٌ مُعلَّل', () {
    // `transparent` ليس لوناً بل غيابُه. والمستثنيان سطحان لا ثيمَ لهما:
    // شاشةُ البداية (قبل بناء الثيم) وماسحُ الباركود (معاينة الكاميرا
    // سوداء في الوضعين).
    const allowed = {
      'lib/features/splash/splash_page.dart',
      'lib/shared/widgets/barcode_scanner_page.dart',
    };
    final re = RegExp(r'\bColors\.(?!transparent\b)\w');
    final hits = _scan(
      (path, code) =>
          !_inTheme(path) && !allowed.contains(path) && re.hasMatch(code),
    );
    expect(hits, isEmpty, reason: _report('Colors.*', hits));
  });
}
