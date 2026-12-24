import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:tawrid_app/app/theme/app_spacing.dart';
import 'package:tawrid_app/app/theme/app_tokens_ext.dart';

// منتقي الكمية (Figma: منتقي كمية): − | القيمة | + — أزرار ٣٦×٤٠ على سطح
// العلامة الفاتح، والقيمة في الوسط بعرض ٤٨.
//
// بتمرير [onValueChanged] تصير القيمة قابلة للكتابة مباشرةً: كمية مثل ٢٤٠
// لا تُبلَغ بالضغط ٢٤٠ مرة. الشكل لا يتغيّر — الحقل بنفس عرض النص وطرازه.
class QuantityStepper extends StatefulWidget {
  const QuantityStepper({
    required this.value,
    this.onIncrement,
    this.onDecrement,
    this.onValueChanged,
    this.onLiveChanged,
    this.enabled = true,
    super.key,
  });

  final String value;
  final VoidCallback? onIncrement;
  final VoidCallback? onDecrement;

  /// يُفعّل الكتابة المباشرة. يُستدعى عند تثبيت القيمة (إرسال أو فقد التركيز)
  /// لا عند كل ضغطة حرف — كل نداء هنا رحلة شبكة.
  final ValueChanged<int>? onValueChanged;

  /// يُستدعى عند كل تغيير في الحقل (قبل التثبيت) — للتحديث البصري الفوري
  /// بلا رحلة شبكة.
  final ValueChanged<int>? onLiveChanged;

  final bool enabled;

  @override
  State<QuantityStepper> createState() => _QuantityStepperState();
}

class _QuantityStepperState extends State<QuantityStepper> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.value,
  );
  final _focus = FocusNode();

  /// هل كتب المستخدم في الحقل منذ آخر تثبيت؟ التثبيت يُبلغ قراراتِ كتابةٍ
  /// فعلية فقط: بدونها، فقدُ تركيزٍ بعد تحديثٍ خارجي (أو بعد ضغطة خطوة)
  /// كان يُبلّغ نصَّ الحقل القديم فيُعيد الكمية التي زادها المستخدم للتوّ.
  bool _edited = false;

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      if (!_focus.hasFocus) _commit();
    });
  }

  @override
  void didUpdateWidget(QuantityStepper old) {
    super.didUpdateWidget(old);
    // القيمة الموثوقة تأتي من الخادم بعد كل تعديل. لا نكتب فوق ما يطبعه
    // المستخدم الآن، فالمزامنة تتم وهو غير مركّز على الحقل فقط.
    if (widget.value != old.value && !_focus.hasFocus) {
      _controller.text = widget.value;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _commit() {
    // لم يكتب شيئاً: لا قرار يُبلَّغ — فقط يُستدرَك نصٌّ فاتته مزامنةٌ
    // خارجية أثناء التركيز (didUpdateWidget لا يلمس حقلاً مُركَّزاً).
    if (!_edited) {
      if (_controller.text != widget.value) _controller.text = widget.value;
      return;
    }
    _edited = false;
    final parsed = int.tryParse(_controller.text.trim());
    // نصّ فارغ أو غير رقمي ليس قراراً بالحذف — نعيد القيمة الأخيرة الصحيحة.
    if (parsed == null) {
      _controller.text = widget.value;
      return;
    }
    // يُبلَّغ ولو ساوى المعروض: المعروض قد يكون معاينةً محليةً وصلت عبر
    // [onLiveChanged] ولم يعتمدها الخادم بعد — والتبليغ هو ما يرسلها إليه.
    widget.onValueChanged?.call(parsed);
  }

  /// ضغطة ‎+‎ أو ‎−‎ أثناء كتابةٍ جارية: القيمة الصالحة المكتوبة سبقت إلى
  /// الأهل عبر [onLiveChanged]، فيُعاد الحقل إلى القيمة المعتمدة ويُفلَت
  /// التركيز قبل تطبيق الخطوة — وإلا بقيت الخطوة محجوبةً خلف نصٍّ مركَّزٍ
  /// لا يتحدّث، ثم أبطلها تثبيتُ النصّ القديم عند فقد التركيز.
  void _step(VoidCallback action) {
    if (_focus.hasFocus) {
      _edited = false;
      _controller.text = widget.value;
      _focus.unfocus();
    }
    action();
  }

  @override
  Widget build(BuildContext context) {
    final cs = context.colors;
    final editable = widget.onValueChanged != null && widget.enabled;

    return Container(
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: cs.outline),
      ),
      clipBehavior: Clip.antiAlias,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        // ترتيب ثابت بصرياً: − يسار، + يمين (كما في التصميم).
        textDirection: TextDirection.ltr,
        children: [
          _StepButton(
            symbol: '−',
            onTap: widget.enabled && widget.onDecrement != null
                ? () => _step(widget.onDecrement!)
                : null,
          ),
          SizedBox(
            width: 48,
            height: 40,
            child: editable
                ? Center(
                    child: TextField(
                      controller: _controller,
                      focusNode: _focus,
                      textAlign: TextAlign.center,
                      keyboardType: TextInputType.number,
                      textInputAction: TextInputAction.done,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      style: context.text.titleMedium,
                      onChanged: (text) {
                        _edited = true;
                        final v = int.tryParse(text);
                        if (v != null && v > 0) widget.onLiveChanged?.call(v);
                      },
                      onSubmitted: (_) => _commit(),
                      decoration: const InputDecoration(
                        isDense: true,
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        filled: false,
                        contentPadding: EdgeInsets.zero,
                      ),
                    ),
                  )
                : Center(
                    child: Text(
                      widget.value,
                      textAlign: TextAlign.center,
                      style: context.text.titleMedium,
                    ),
                  ),
          ),
          _StepButton(
            symbol: '+',
            onTap: widget.enabled && widget.onIncrement != null
                ? () => _step(widget.onIncrement!)
                : null,
          ),
        ],
      ),
    );
  }
}

class _StepButton extends StatelessWidget {
  const _StepButton({required this.symbol, required this.onTap});

  final String symbol;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final cs = context.colors;
    final t = context.tokens;
    return Material(
      color: t.brandSurfaceSubtle,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          width: 36,
          height: 40,
          child: Center(
            child: Text(
              symbol,
              style: context.text.labelLarge?.copyWith(color: cs.primary),
            ),
          ),
        ),
      ),
    );
  }
}
