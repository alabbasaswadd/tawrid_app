import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:tawrid_app/app/theme/app_spacing.dart';
import 'package:tawrid_app/app/theme/app_tokens_ext.dart';
import 'package:tawrid_app/core/network/api_exception.dart';
import 'package:tawrid_app/models/bonus_tier.dart';
import 'package:tawrid_app/models/geo_models.dart';
import 'package:tawrid_app/models/sales_offer_models.dart';
import 'package:tawrid_app/models/warehouse_medicine_models.dart';
import 'package:tawrid_app/repositories/geo_repository.dart';
import 'package:tawrid_app/repositories/sales_offer_repository.dart';
import 'package:tawrid_app/repositories/warehouse_medicine_repository.dart';
import 'package:tawrid_app/repositories/warehouse_service_area_repository.dart';
import 'package:tawrid_app/repositories/warehouse_settings_repository.dart';
import 'package:tawrid_app/shared/ui/ui.dart';
import 'package:tawrid_app/shared/utils/money.dart';
import 'package:tawrid_app/shared/utils/offer_rules.dart';
import 'package:tawrid_app/shared/widgets/multi_region_picker.dart';

// إنشاء عرض بيع في صفحةٍ واحدة: ابحث، اضغط الدواء، انشر.
//
// كانت مراحلَ ونوافذ: عنوانٌ ومناطقُ وتاريخٌ قبل أن يُرى صنفٌ واحد، ثم
// حفظُ مسوّدةٍ يُبحث عنها في شاشةٍ أخرى لتُنشر. والآن كلُّ ما يُعرف جوابُه
// الغالب مملوءٌ سلفاً — المناطقُ مناطقُ الخدمة، والمدّةُ أسبوع، والعنوانُ
// من الأصناف — ويبقى للمستودع ما لا يعرفه غيرُه: الأصنافُ وأسعارُها.
//
// والأصنافُ من «أدويتي» وحدها، لا كتابةً حرّة.
class WhCreateOfferPage extends ConsumerStatefulWidget {
  const WhCreateOfferPage({super.key});

  @override
  ConsumerState<WhCreateOfferPage> createState() => _WhCreateOfferPageState();
}

/// شريحة بونص قيد التحرير: «اشترِ [buy] واحصل على [free] مجاناً».
class _TierDraft {
  final buy = TextEditingController();
  final free = TextEditingController();

  bool get isEmpty => buy.text.trim().isEmpty && free.text.trim().isEmpty;

  BonusTier? toTier() {
    final b = parseDecimalInput(buy.text);
    final f = parseDecimalInput(free.text);
    if (b == null || f == null || b <= 0 || f <= 0) return null;
    return BonusTier(buyQuantity: b, freeQuantity: f, label: '');
  }

  void dispose() {
    buy.dispose();
    free.dispose();
  }
}

class _ItemDraft {
  _ItemDraft(this.medicine)
    : price = TextEditingController(
        // سعرُ بيع المستودع نفسه كما هو، بلا تقريب: ٠٫٦٢ دولار تبقى ٠٫٦٢.
        text: (medicine.effectivePrice ?? 0) > 0
            ? formatForInput(medicine.effectivePrice!)
            : '',
      );

  final WarehouseMedicine medicine;
  final TextEditingController price;
  final discount = TextEditingController();
  final unit = TextEditingController(text: 'علبة');

  /// فارغةٌ = كمية مفتوحة، بلا مربّع اختيارٍ يُضغط.
  final quantity = TextEditingController(text: '100');

  /// صفٌّ جاهز دائماً: البونصُ يُكتب ولا يُضاف له صفٌّ أولاً.
  final tiers = [_TierDraft()];

  bool get isOpen => quantity.text.trim().isEmpty;

  List<BonusTier> get validTiers =>
      tiers.map((t) => t.toTier()).nonNulls.toList();

  /// سببُ عدم صلاحية الصنف، أو null. الحدودُ حدودُ مدقّق الخادم.
  String? get problem {
    if (OfferRules.unitPrice(price.text) != null) return 'اكتب سعراً أكبر من صفر';
    if (OfferRules.discount(discount.text) != null) return 'الحسم بين ٠ و١٠٠';
    if (OfferRules.quantity(quantity.text, open: isOpen) != null) {
      return 'الكمية غير صالحة — اتركها فارغة لتكون مفتوحة';
    }
    if (OfferRules.unit(unit.text) != null) return 'اكتب الوحدة';
    if (tiers.any((t) => !t.isEmpty && t.toTier() == null)) {
      return 'أكمل البونص: كمية الشراء والكمية المجانية معاً';
    }
    final buys = validTiers.map((t) => t.buyQuantity).toList();
    if (buys.toSet().length != buys.length) {
      return 'بونصان بنفس كمية الشراء — غيّر أحدهما';
    }
    return null;
  }

  SalesOfferItem toItem() => SalesOfferItem(
    id: '',
    medicineName: medicine.displayName,
    catalogItemId: medicine.catalogItemId,
    // تُرسَل صراحةً: الصنف الحرّ لا كتالوج له تُشتقّ منه الشركة.
    manufacturerName: medicine.manufacturerName.trim().isEmpty
        ? null
        : medicine.manufacturerName.trim(),
    // الصفر عند الخادم يعني «كمية مفتوحة».
    quantity: isOpen ? 0 : parseDecimalInput(quantity.text) ?? 0,
    unit: unit.text.trim(),
    unitPrice: parseDecimalInput(price.text) ?? 0,
    discountPercentage: parseDecimalInput(discount.text),
    bonusTiers: validTiers,
  );

  void dispose() {
    for (final c in [price, discount, unit, quantity]) {
      c.dispose();
    }
    for (final t in tiers) {
      t.dispose();
    }
  }
}

/// مُددٌ جاهزة بنقرة. null = عرضٌ ثابت لا ينتهي.
const _durations = <(String, int?)>[
  ('أسبوع', 7),
  ('أسبوعان', 14),
  ('شهر', 30),
  ('ثابت بلا انتهاء', null),
];

class _WhCreateOfferPageState extends ConsumerState<WhCreateOfferPage> {
  final _title = TextEditingController();
  final _description = TextEditingController();
  final _upfront = TextEditingController();
  final _paymentDays = TextEditingController();
  final _terms = TextEditingController();
  final _giftQuantity = TextEditingController(text: '1');

  final _items = <_ItemDraft>[];
  String _currency = 'SYP';

  DateTime _startsAt = DateTime.now();
  int? _days = 7;

  /// تاريخُ انتهاءٍ اختير من التقويم — يغلب [_days].
  DateTime? _customEnd;

  List<TargetRegion> _regions = [];
  bool _regionsLoading = true;

  /// ما زالت المناطقُ هي مناطقَ الخدمة كلَّها؟
  bool _allRegions = true;

  WarehouseMedicine? _gift;
  bool _showMore = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _loadCurrency();
    _loadRegions();
  }

  @override
  void dispose() {
    for (final c in [
      _title,
      _description,
      _upfront,
      _paymentDays,
      _terms,
      _giftQuantity,
    ]) {
      c.dispose();
    }
    for (final i in _items) {
      i.dispose();
    }
    super.dispose();
  }

  Future<void> _loadCurrency() async {
    try {
      final settings = await ref.read(warehouseSettingsRepositoryProvider).get();
      if (mounted) setState(() => _currency = settings.pricingCurrency);
    } catch (_) {
      // الخادم يفرض العملة على أي حال؛ ما يضيع هنا رمزُها بجانب الحقول.
    }
  }

  /// مناطقُ الخدمة كلُّها هي الجواب الغالب عن «من يرى العرض؟».
  Future<void> _loadRegions() async {
    try {
      final served = await ref.read(myServiceGovernoratesProvider.future);
      final all = {
        for (final g in await ref.read(governoratesProvider.future)) g.id: g,
      };
      if (!mounted) return;
      setState(() {
        _regions = [for (final g in served) ..._regionsOf(g, all[g.id])];
        _regionsLoading = false;
      });
    } catch (_) {
      // تعذّرُها لا يمنع العرض: يختارها بيده، والشريطُ يطلبها منه.
      if (mounted) setState(() => _regionsLoading = false);
    }
  }

  /// محافظةٌ تُخدَم كلُّها منطقةٌ واحدة، وإلّا فمدنُها المخدومة.
  static List<TargetRegion> _regionsOf(Governorate served, Governorate? full) =>
      full != null && full.cities.length == served.cities.length
      ? [TargetRegion(governorate: served.name)]
      : [
          for (final c in served.cities)
            TargetRegion(governorate: served.name, city: c.name),
        ];

  void _add(WarehouseMedicine m) => setState(() => _items.add(_ItemDraft(m)));

  void _remove(_ItemDraft item) {
    setState(() => _items.remove(item));
    // بعد الإطار: الحقولُ ما زالت مربوطةً به الآن.
    WidgetsBinding.instance.addPostFrameCallback((_) => item.dispose());
  }

  DateTime? get _expiresAt =>
      _customEnd ??
      (_days == null ? null : _startsAt.add(Duration(days: _days!)));

  /// العنوانُ من الأصناف ما لم يُكتب غيرُه.
  String get _autoTitle {
    if (_items.isEmpty) return 'عرض جديد';
    final first = _items.first.medicine.displayName;
    final title = switch (_items.length) {
      1 => 'عرض $first',
      2 => 'عرض $first و${_items[1].medicine.displayName}',
      final n => 'عرض $first و${n - 1} أصناف أخرى',
    };
    return title.length > 300 ? title.substring(0, 300) : title;
  }

  String? get _optionsProblem {
    if (OfferRules.upfrontPercentage(_upfront.text) != null) {
      return 'نسبة الدفع المقدَّم بين ٠ و١٠٠';
    }
    if (OfferRules.paymentPeriodDays(_paymentDays.text) != null) {
      return 'مدّة السداد بين ٠ و${OfferRules.maxPaymentPeriodDays} يوماً';
    }
    if (OfferRules.bonusQuantity(
          _giftQuantity.text,
          hasMedicine: _gift != null,
        ) !=
        null) {
      return 'حدّد كمية الهديّة';
    }
    return null;
  }

  /// لماذا لا يُنشر الآن — يُقال بدل زرٍّ معطَّلٍ بلا سبب.
  String? get _blocker {
    if (_items.isEmpty) return 'أضف دواءً واحداً على الأقل';
    for (final i in _items) {
      final p = i.problem;
      if (p != null) return '«${i.medicine.displayName}»: $p';
    }
    if (_regionsLoading) return 'جارٍ تحميل مناطق خدمتك…';
    if (_regions.isEmpty) return 'اختر المناطق التي يصلها العرض';
    final end = _expiresAt;
    if (end != null && !end.isAfter(_startsAt)) {
      return 'تاريخ الانتهاء يجب أن يلي تاريخ البدء';
    }
    return _optionsProblem;
  }

  Future<void> _save({required bool publish}) async {
    setState(() => _saving = true);
    final repo = ref.read(salesOfferRepositoryProvider);
    String? text(TextEditingController c) =>
        c.text.trim().isEmpty ? null : c.text.trim();

    final SalesOfferDetail offer;
    try {
      offer = await repo.createOffer(
        title: text(_title) ?? _autoTitle,
        description: text(_description),
        startsAt: _startsAt,
        expiresAt: _expiresAt,
        targetRegions: _regions,
        // لا أثر له في الخادم: المناطقُ هي ما يحكم الرؤية.
        isPublicInRegion: true,
        upfrontPercentage: parseDecimalInput(_upfront.text),
        paymentPeriodDays: int.tryParse(_paymentDays.text.trim()),
        consignmentTerms: text(_terms),
        items: _items.map((i) => i.toItem()).toList(),
        bonusMedicineName: _gift?.displayName,
        bonusMedicineCatalogItemId: _gift?.catalogItemId,
        bonusMedicineQuantity: _gift == null
            ? null
            : parseDecimalInput(_giftQuantity.text),
        bonusMedicineUnit: _gift == null ? null : 'علبة',
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      AppSnackbar.error(context, ApiException.from(e).message);
      return;
    }

    // العرضُ حُفظ. فشلُ النشر بعده لا يُبقينا هنا: إعادةُ الضغط تُنشئ
    // عرضاً ثانياً.
    Object? publishError;
    if (publish) {
      try {
        await repo.publishOffer(offer.id);
      } catch (e) {
        publishError = e;
      }
    }
    if (!mounted) return;
    if (publishError != null) {
      AppSnackbar.error(
        context,
        'حُفظ العرض كمسودة وتعذّر نشره — انشره من «عروضي»: '
        '${ApiException.from(publishError).message}',
      );
    } else {
      AppSnackbar.success(
        context,
        publish ? 'نُشر العرض وصار ظاهراً للصيدليات' : 'حُفظ العرض كمسودة',
      );
    }
    context.pop();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const InnerTopBar(title: 'عرض بيع جديد'),
      body: Column(
        children: [
          Expanded(
            child: LayoutBuilder(
              builder: (context, box) {
                final wide = box.maxWidth >= 1000;
                final settings = _settings();
                return SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.page,
                    AppSpacing.md,
                    AppSpacing.page,
                    AppSpacing.xl,
                  ),
                  child: wide
                      ? Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(child: _itemsColumn(wide: true)),
                            const SizedBox(width: AppSpacing.lg),
                            SizedBox(width: 340, child: settings),
                          ],
                        )
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _itemsColumn(wide: false),
                            const SizedBox(height: AppSpacing.lg),
                            settings,
                          ],
                        ),
                );
              },
            ),
          ),
          _bar(),
        ],
      ),
    );
  }

  Widget _itemsColumn({required bool wide}) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _MedicineSearch(
        title: 'أضف أدوية إلى العرض',
        picked: {for (final i in _items) i.medicine.id},
        // بعد أوّل إضافة تقصُر القائمة لتبقى الأصنافُ تحتها في العين.
        shown: _items.isEmpty ? 8 : 5,
        currency: _currency,
        onPick: _add,
      ),
      if (_items.isNotEmpty) ...[
        const SizedBox(height: AppSpacing.lg),
        AppSectionHeader(title: 'أصناف العرض (${_items.length})'),
        const SizedBox(height: AppSpacing.sm),
        // الأحدثُ أوّلاً: يظهر حيث تنظر، ويُكتب سعرُه فوراً.
        for (final i in _items.reversed) ...[
          _ItemCard(
            key: ObjectKey(i),
            item: i,
            wide: wide,
            currency: _currency,
            onChanged: () => setState(() {}),
            onRemove: () => _remove(i),
          ),
          const SizedBox(height: AppSpacing.sm),
        ],
      ],
    ],
  );

  Widget _settings() {
    final tk = context.tokens;
    final hint = context.text.bodySmall?.copyWith(color: tk.hint);
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('مدّة العرض', style: context.text.titleSmall),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              for (final (label, days) in _durations)
                AppFilterChip(
                  label: label,
                  selected: _customEnd == null && _days == days,
                  onTap: () => setState(() {
                    _days = days;
                    _customEnd = null;
                  }),
                ),
              AppFilterChip(
                label: _customEnd == null
                    ? 'تاريخ آخر…'
                    : 'حتى ${_date(_customEnd!)}',
                selected: _customEnd != null,
                onTap: _pickEnd,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          Row(
            children: [
              Expanded(
                child: Text('يصل إلى', style: context.text.titleSmall),
              ),
              TextButton(onPressed: _pickRegions, child: const Text('تغيير')),
            ],
          ),
          Text(_regionsLabel, style: hint),
          const SizedBox(height: AppSpacing.lg),
          AppTextField(
            controller: _title,
            label: 'عنوان العرض (اختياري)',
            hint: _autoTitle,
          ),
          const SizedBox(height: AppSpacing.md),
          InkWell(
            onTap: () => setState(() => _showMore = !_showMore),
            borderRadius: BorderRadius.circular(AppRadius.sm),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'خيارات إضافية: الدفع والهديّة والوصف',
                      style: context.text.labelMedium?.copyWith(
                        color: context.colors.primary,
                      ),
                    ),
                  ),
                  AppIcon(
                    _showMore ? AppIcons.chevronUp : AppIcons.chevronDown,
                    size: 18,
                    color: context.colors.primary,
                  ),
                ],
              ),
            ),
          ),
          if (_showMore) ..._moreOptions(),
        ],
      ),
    );
  }

  List<Widget> _moreOptions() => [
    const SizedBox(height: AppSpacing.sm),
    AppTextField(controller: _description, label: 'وصف العرض'),
    const SizedBox(height: AppSpacing.md),
    Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: AppTextField(
            controller: _upfront,
            label: 'دفعة مقدَّمة %',
            keyboardType: TextInputType.number,
            onChanged: (_) => setState(() {}),
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: AppTextField(
            controller: _paymentDays,
            label: 'مدّة السداد (يوم)',
            keyboardType: TextInputType.number,
            onChanged: (_) => setState(() {}),
          ),
        ),
      ],
    ),
    const SizedBox(height: AppSpacing.md),
    AppTextField(controller: _terms, label: 'شروط الاتفاق'),
    const SizedBox(height: AppSpacing.md),
    Row(
      children: [
        Expanded(
          child: Text(
            'يبدأ ${_date(_startsAt)}',
            style: context.text.bodyMedium,
          ),
        ),
        TextButton(onPressed: _pickStart, child: const Text('تغيير')),
      ],
    ),
    Row(
      children: [
        Expanded(
          child: Text(
            _gift == null
                ? 'هديّة مع العرض: لا شيء'
                : 'هديّة: ${_gift!.displayName}',
            style: context.text.bodyMedium,
          ),
        ),
        if (_gift != null)
          _Field(
            label: 'الكمية',
            showLabel: false,
            width: 64,
            controller: _giftQuantity,
            onChanged: () => setState(() {}),
          ),
        TextButton(
          onPressed: _gift == null
              ? _pickGift
              : () => setState(() => _gift = null),
          child: Text(_gift == null ? 'اختيار' : 'إزالة'),
        ),
      ],
    ),
  ];

  String get _regionsLabel {
    if (_regionsLoading) return 'جارٍ تحميل مناطق خدمتك…';
    if (_regions.isEmpty) return 'لم تُحدَّد مناطق — اضغط «تغيير» لاختيارها';
    final names = _regions.take(3).map((r) => r.label).join('، ');
    final rest = _regions.length - 3;
    return '${_allRegions ? 'كل مناطق خدمتك: ' : ''}$names'
        '${rest > 0 ? ' و$rest أخرى' : ''}';
  }

  static String _date(DateTime d) => '${d.year}/${d.month}/${d.day}';

  Future<void> _pickRegions() async {
    final picked = await MultiRegionPicker.pick(context, _regions);
    if (picked == null || !mounted) return;
    setState(() {
      _regions = picked;
      _allRegions = false;
      _regionsLoading = false;
    });
  }

  Future<void> _pickEnd() async {
    final first = _startsAt.add(const Duration(days: 1));
    final picked = await showDatePicker(
      context: context,
      initialDate: _customEnd ?? _startsAt.add(const Duration(days: 7)),
      firstDate: first,
      lastDate: _startsAt.add(const Duration(days: 730)),
    );
    if (picked != null && mounted) setState(() => _customEnd = picked);
  }

  Future<void> _pickStart() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _startsAt,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: now.add(const Duration(days: 365)),
    );
    if (picked != null && mounted) setState(() => _startsAt = picked);
  }

  Future<void> _pickGift() async {
    final picked = await showModalBottomSheet<WarehouseMedicine>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      backgroundColor: context.colors.surface,
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(
          AppSpacing.page,
          0,
          AppSpacing.page,
          AppSpacing.lg + MediaQuery.viewInsetsOf(ctx).bottom,
        ),
        child: SingleChildScrollView(
          child: _MedicineSearch(
            title: 'اختر دواء الهديّة',
            picked: const {},
            currency: _currency,
            onPick: (m) => Navigator.pop(ctx, m),
          ),
        ),
      ),
    );
    if (picked != null && mounted) setState(() => _gift = picked);
  }

  /// ثابتٌ أسفل الصفحة: ما سيحدث، ثم زرُّه.
  Widget _bar() {
    final cs = context.colors;
    final tk = context.tokens;
    final blocker = _blocker;
    final end = _expiresAt;
    final n = _items.length;

    return SafeArea(
      top: false,
      child: Container(
        decoration: BoxDecoration(
          color: cs.surface,
          border: Border(top: BorderSide(color: cs.outline)),
        ),
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.page,
          vertical: AppSpacing.md,
        ),
        child: LayoutBuilder(
          builder: (context, box) {
            final wide = box.maxWidth >= 720;
            final info = Text(
              blocker ??
                  '${n == 1 ? 'صنف واحد' : 'الأصناف: $n'} · '
                      '${end == null ? 'بلا انتهاء' : 'حتى ${_date(end)}'} · '
                      'يصل إلى '
                      '${_allRegions ? 'كل مناطق خدمتك' : 'المناطق المختارة'}',
              style: context.text.bodySmall?.copyWith(
                color: blocker == null ? cs.onSurface : tk.warning,
              ),
            );
            final disabled = _saving || blocker != null;
            final draft = AppButton(
              label: 'حفظ مسودة',
              variant: AppButtonVariant.outline,
              fullWidth: !wide,
              onPressed: disabled ? null : () => _save(publish: false),
            );
            final publish = AppButton(
              label: 'نشر العرض',
              loading: _saving,
              fullWidth: !wide,
              onPressed: disabled ? null : () => _save(publish: true),
            );
            if (wide) {
              return Row(
                children: [
                  Expanded(child: info),
                  const SizedBox(width: AppSpacing.md),
                  draft,
                  const SizedBox(width: AppSpacing.sm),
                  publish,
                ],
              );
            }
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                info,
                const SizedBox(height: AppSpacing.sm),
                Row(
                  children: [
                    Expanded(child: draft),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(child: publish),
                  ],
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// بحثٌ في «أدويتي»: نقرةٌ على الدواء تُضيفه، والبحثُ يبقى لإضافة غيره.
///
/// البحثُ في الخادم لا فيما حُمِّل: النافذةُ السابقة كانت تُصفّي أوّل
/// خمسين دواءً، فما بعدها لا يُعثر عليه مهما كُتب.
class _MedicineSearch extends ConsumerStatefulWidget {
  const _MedicineSearch({
    required this.title,
    required this.picked,
    required this.currency,
    required this.onPick,
    this.shown = 8,
  });

  final String title;
  final Set<String> picked;

  /// كم نتيجةً تُعرض.
  final int shown;
  final String currency;
  final ValueChanged<WarehouseMedicine> onPick;

  @override
  ConsumerState<_MedicineSearch> createState() => _MedicineSearchState();
}

class _MedicineSearchState extends ConsumerState<_MedicineSearch> {
  final _ctrl = TextEditingController();
  Timer? _debounce;
  List<WarehouseMedicine> _results = const [];
  bool _loading = true;
  ApiException? _error;
  int _request = 0;

  @override
  void initState() {
    super.initState();
    _search();
  }

  @override
  void didUpdateWidget(_MedicineSearch old) {
    super.didUpdateWidget(old);
    // أُضيف دواءٌ فخرج من النتائج: يُجلب ما يملأ مكانه.
    if (old.picked.length != widget.picked.length) _search();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _ctrl.dispose();
    super.dispose();
  }

  void _onChanged(String _) {
    _debounce?.cancel();
    setState(() {});
    _debounce = Timer(const Duration(milliseconds: 300), _search);
  }

  void _clear() {
    _ctrl.clear();
    _debounce?.cancel();
    _search();
  }

  Future<void> _search() async {
    final request = ++_request;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final q = _ctrl.text.trim();
      final found = await ref
          .read(warehouseMedicineRepositoryProvider)
          // المُختارُ يُخفى من النتائج، فيُطلب ما يعوّضه.
          .getMine(
            search: q.isEmpty ? null : q,
            limit: (widget.shown + widget.picked.length).clamp(8, 100),
          );
      if (!mounted || request != _request) return;
      setState(() {
        _results = found;
        _loading = false;
      });
    } catch (e) {
      if (!mounted || request != _request) return;
      setState(() {
        _error = ApiException.from(e);
        _loading = false;
      });
    }
  }

  List<WarehouseMedicine> get _available => _results
      .where((m) => !widget.picked.contains(m.id))
      .take(widget.shown)
      .toList();

  @override
  Widget build(BuildContext context) {
    final tk = context.tokens;
    final typed = _ctrl.text.trim().isNotEmpty;

    return AppCard(
      color: tk.brandSurfaceSubtle,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(widget.title, style: context.text.titleSmall),
          const SizedBox(height: AppSpacing.sm),
          AppSearchBar(
            controller: _ctrl,
            hint: 'ابحث في أدويتك ثم اضغط الدواء لإضافته',
            onChanged: _onChanged,
            onClearTap: _clear,
            // Enter يُضيف أوّل نتيجة: العينُ على القائمة واليدُ على اللوحة.
            onSubmitted: (_) {
              final first = _available.firstOrNull;
              if (!typed || _loading || first == null) return;
              widget.onPick(first);
              _clear();
            },
          ),
          const SizedBox(height: AppSpacing.sm),
          ..._list(typed),
        ],
      ),
    );
  }

  List<Widget> _list(bool typed) {
    final tk = context.tokens;
    final hint = context.text.bodySmall?.copyWith(color: tk.hint);

    if (_error != null) {
      return [
        Text(_error!.message, style: hint?.copyWith(color: tk.danger)),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton(
            onPressed: _search,
            child: const Text('إعادة المحاولة'),
          ),
        ),
      ];
    }
    final available = _available;
    if (available.isEmpty) {
      return [
        Text(
          _loading
              ? 'جارٍ البحث…'
              : typed
              ? 'لا دواء بهذا الاسم في «أدويتي»، أو أضفته سابقاً'
              : 'لا أدوية في مستودعك بعد — أضفها أولاً من «أدويتي»',
          style: hint,
        ),
      ];
    }
    return [
      for (final m in available)
        InkWell(
          onTap: () => widget.onPick(m),
          borderRadius: BorderRadius.circular(AppRadius.sm),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
            child: Row(
              children: [
                AppIcon(AppIcons.plus, size: 18, color: context.colors.primary),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        m.displayName,
                        style: context.text.bodyMedium,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (m.manufacturerName.isNotEmpty)
                        Text(m.manufacturerName, style: hint, maxLines: 1),
                    ],
                  ),
                ),
                if ((m.effectivePrice ?? 0) > 0) ...[
                  const SizedBox(width: AppSpacing.sm),
                  Text(
                    formatMoneyWith(m.effectivePrice!, widget.currency),
                    style: context.text.bodySmall,
                  ),
                ],
              ],
            ),
          ),
        ),
      if (!typed && _results.length > widget.shown)
        Text('اكتب في البحث لترى بقية أدويتك', style: hint),
    ];
  }
}

/// صنفٌ في العرض: حقولُه كلُّها ظاهرة، فلا يُفتح شيءٌ ليُكتب سعرٌ أو بونص.
class _ItemCard extends StatelessWidget {
  const _ItemCard({
    required this.item,
    required this.wide,
    required this.currency,
    required this.onChanged,
    required this.onRemove,
    super.key,
  });

  final _ItemDraft item;
  final bool wide;
  final String currency;
  final VoidCallback onChanged;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final tk = context.tokens;
    final problem = item.problem;
    final price = parseDecimalInput(item.price.text) ?? 0;
    final discount = parseDecimalInput(item.discount.text) ?? 0;

    final fields = Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.sm,
      children: [
        _Field(
          label: 'السعر (${currencySymbol(currency)})',
          width: 104,
          controller: item.price,
          onChanged: onChanged,
        ),
        _Field(
          label: 'حسم %',
          controller: item.discount,
          hint: '0',
          onChanged: onChanged,
        ),
        _Field(
          label: 'الكمية',
          width: 88,
          controller: item.quantity,
          hint: 'مفتوحة',
          onChanged: onChanged,
        ),
        _Field(
          label: 'الوحدة',
          width: 80,
          controller: item.unit,
          number: false,
          onChanged: onChanged,
        ),
        for (final (i, t) in item.tiers.indexed)
          Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              _Field(
                label: i == 0 ? 'بونص: عند شراء' : 'أو عند شراء',
                width: 96,
                controller: t.buy,
                hint: '10',
                onChanged: onChanged,
              ),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.xs,
                  vertical: AppSpacing.md,
                ),
                child: Text('+', style: context.text.titleSmall),
              ),
              _Field(
                label: 'مجاناً',
                controller: t.free,
                hint: '2',
                onChanged: onChanged,
              ),
            ],
          ),
        // يظهر حين يكتمل ما قبله: سلّمُ البونص نادر، وزرُّه الدائم ضجيج.
        if (item.tiers.last.toTier() != null && item.tiers.length < 5)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.lg),
            child: TextButton(
              onPressed: () {
                item.tiers.add(_TierDraft());
                onChanged();
              },
              child: const Text('+ بونص آخر'),
            ),
          ),
      ],
    );

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  item.medicine.displayName,
                  style: context.text.titleSmall,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (discount > 0 && discount <= 100 && price > 0)
                Text(
                  'بعد الحسم '
                  '${formatMoneyWith(price * (1 - discount / 100), currency)}',
                  style: context.text.bodySmall?.copyWith(color: tk.success),
                ),
              IconButton(
                tooltip: 'إزالة «${item.medicine.displayName}»',
                onPressed: onRemove,
                icon: AppIcon(AppIcons.trash, size: 18, color: tk.danger),
              ),
            ],
          ),
          fields,
          if (problem != null) ...[
            const SizedBox(height: AppSpacing.xs),
            Text(
              problem,
              style: context.text.bodySmall?.copyWith(color: tk.danger),
            ),
          ],
        ],
      ),
    );
  }
}

/// حقلٌ صغير بتسميته فوقه.
class _Field extends StatelessWidget {
  const _Field({
    required this.label,
    required this.controller,
    required this.onChanged,
    this.width = 72,
    this.hint,
    this.number = true,
    this.showLabel = true,
  });

  final String label;
  final TextEditingController controller;
  final VoidCallback onChanged;
  final double width;
  final String? hint;
  final bool number;
  final bool showLabel;

  @override
  Widget build(BuildContext context) {
    final field = TextField(
      controller: controller,
      onChanged: (_) => onChanged(),
      textAlign: TextAlign.center,
      textInputAction: TextInputAction.next,
      keyboardType: number
          ? const TextInputType.numberWithOptions(decimal: true)
          : TextInputType.text,
      style: context.text.bodyMedium,
      decoration: InputDecoration(
        isDense: true,
        hintText: hint,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.xs,
          vertical: AppSpacing.md,
        ),
      ),
    );
    return SizedBox(
      width: width,
      child: showLabel
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.labelSmall?.copyWith(
                    color: context.tokens.hint,
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                field,
              ],
            )
          : field,
    );
  }
}
