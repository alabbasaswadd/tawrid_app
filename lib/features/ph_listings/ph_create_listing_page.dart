import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:tawrid_app/app/router/routes.dart';
import 'package:tawrid_app/app/theme/app_spacing.dart';
import 'package:tawrid_app/app/theme/app_tokens_ext.dart';
import 'package:tawrid_app/core/network/api_exception.dart';
import 'package:tawrid_app/models/medicine_catalog_models.dart';
import 'package:tawrid_app/models/pharmacy_auth_models.dart';
import 'package:tawrid_app/models/ph_listing_models.dart';
import 'package:tawrid_app/repositories/medicine_catalog_repository.dart';
import 'package:tawrid_app/repositories/ph_listing_repository.dart';
import 'package:tawrid_app/repositories/pharmacy_profile_repository.dart';
import 'package:tawrid_app/shared/ui/ui.dart';
import 'package:tawrid_app/shared/widgets/barcode_scanner_page.dart';
import 'package:tawrid_app/shared/utils/money.dart';

import 'widgets/ph_listing_card.dart';
import 'widgets/ph_listing_form_fields.dart';
import 'widgets/ph_listing_photo.dart';

// إعلان صيدلي جديد (موجود أو مطلوب) — ومعه «إعلاناتي» أسفل النموذج.
//
// المطلوب ثلاثة: النوع والاسم والوصف. والصورة والوسوم وما في «تفاصيل
// إضافية» اختياريٌّ كلّه.
//
// الوجهان في شاشةٍ واحدة لأنهما سؤالٌ واحد: «ماذا أعرض؟». من يفتحها ليُضيف
// يرى ما عرضه سابقاً فلا يكرّره، ومن يفتحها ليراجع إعلاناته يجد النموذج
// جاهزاً فوقها. وبعد النشر تبقى الشاشة مفتوحة والإعلان الجديد يظهر في
// القائمة فوراً — دليلُ نجاحٍ أصدق من رسالةٍ عابرة.
//
// اسم الدواء يُكتب بحرّية: المطلوب كثيراً ما يكون أجنبياً أو مقطوعاً لا
// يعرفه الكتالوج. والكتالوج مساعدٌ يملأ الحقل لمن أراد، لا شرطٌ للنشر.
//
// المنطقة ليست حقلاً: تُؤخذ من ملف صيدلية المعلِن ضمنياً — الإعلان محلّي
// بطبيعته، وتركها قابلة للتعديل يسمح بإعلانٍ في مدينة لا يملك فيها شيئاً.
class PhCreateListingPage extends ConsumerStatefulWidget {
  const PhCreateListingPage({super.key});

  @override
  ConsumerState<PhCreateListingPage> createState() =>
      _PhCreateListingPageState();
}

class _PhCreateListingPageState extends ConsumerState<PhCreateListingPage> {
  final _formKey = GlobalKey<FormState>();

  final _medicineCtrl = TextEditingController();
  final _manufacturerCtrl = TextEditingController();
  final _quantityCtrl = TextEditingController();
  final _priceCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();

  PhListingKind _kind = PhListingKind.offer;
  List<String> _tags = const [];
  Uint8List? _photo;
  bool _showMore = false;
  DateTime? _expiryDate;
  bool _submitting = false;
  String? _submitError;

  // ── إعلاناتي ───────────────────────────────────────────────────────────
  List<PhListingSummary>? _mine;
  bool _mineLoading = true;
  ApiException? _mineError;

  @override
  void initState() {
    super.initState();
    _loadMine();
  }

  Future<void> _loadMine() async {
    setState(() {
      _mineLoading = true;
      _mineError = null;
    });
    try {
      final list = await ref.read(phListingRepositoryProvider).getMyListings();
      if (!mounted) return;
      setState(() {
        _mine = list;
        _mineLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _mineError = ApiException.from(e);
        _mineLoading = false;
      });
    }
  }

  /// يُفرِغ النموذج بعد نشرٍ ناجح ليبقى جاهزاً لإعلانٍ تالٍ.
  void _resetForm() {
    _medicineCtrl.clear();
    _manufacturerCtrl.clear();
    _quantityCtrl.clear();
    _priceCtrl.clear();
    _notesCtrl.clear();
    setState(() {
      _expiryDate = null;
      _tags = const [];
      _photo = null;
      _showMore = false;
      _submitting = false;
      _submitError = null;
    });
  }

  Future<void> _pickFromCatalog() async {
    final item = await showModalBottomSheet<MedicineCatalogItem>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const _CatalogPickerSheet(),
    );
    if (item == null || !mounted) return;
    setState(() {
      _medicineCtrl.text = item.displayName;
      _manufacturerCtrl.text = item.manufacturerName;
    });
  }

  @override
  void dispose() {
    for (final c in [
      _medicineCtrl,
      _manufacturerCtrl,
      _quantityCtrl,
      _priceCtrl,
      _notesCtrl,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pickExpiry() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _expiryDate ?? DateTime.now().add(const Duration(days: 30)),
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 365 * 5)),
      locale: const Locale('ar'),
    );
    if (picked != null) setState(() => _expiryDate = picked);
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    if (_medicineCtrl.text.trim().isEmpty) {
      setState(() => _submitError = 'اكتب اسم الدواء');
      return;
    }
    // المنطقة تُؤخذ من ملف الصيدلية — بلا ملف لا إعلان، فإرسال منطقة
    // فارغة يُنشئ إعلاناً لا يراه أحد في بحث المنطقة.
    final me = ref.read(pharmacyMeProvider).value;
    if (me == null || me.governorate.trim().isEmpty) {
      setState(
        () => _submitError =
            'تعذّرت قراءة منطقة صيدليتك — حدّث الصفحة ثم أعد المحاولة',
      );
      return;
    }

    setState(() {
      _submitting = true;
      _submitError = null;
    });

    try {
      final req = CreatePhListingRequest(
        kind: _kind,
        description: _notesCtrl.text.trim(),
        tags: _tags,
        image: _photo,
        medicineName: _medicineCtrl.text.trim(),
        manufacturer: _manufacturerCtrl.text.trim().isEmpty
            ? null
            : _manufacturerCtrl.text.trim(),
        quantity: int.tryParse(_quantityCtrl.text.trim()),
        pricePerUnit: double.tryParse(_priceCtrl.text.trim()),
        expiryDate: _expiryDate,
        governorate: me.governorate.trim(),
        city: me.city.trim(),
      );

      await ref.read(phListingRepositoryProvider).createListing(req);
      if (!mounted) return;
      AppSnackbar.success(context, 'نُشر الإعلان');
      _resetForm();
      await _loadMine();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _submitError = ApiException.from(e).message;
        _submitting = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final tk = context.tokens;

    return Scaffold(
      appBar: const InnerTopBar(title: 'إعلاناتي'),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.page,
            AppSpacing.md,
            AppSpacing.page,
            AppSpacing.x3l,
          ),
          children: [
            // ── النوع ──────────────────────────────────────────────────────
            AppSegmentedToggle(
              items: [
                SegmentItem(
                  label: 'موجود عندي',
                  icon: PhListingKind.offer.icon,
                ),
                SegmentItem(label: 'مطلوب', icon: PhListingKind.wanted.icon),
              ],
              selected: _kind.index,
              onChanged: (i) => setState(() => _kind = PhListingKind.values[i]),
            ),
            const SizedBox(height: AppSpacing.md),

            // ── الصورة ─────────────────────────────────────────────────────
            PhListingPhotoField(
              photo: _photo,
              onChanged: (p) => setState(() => _photo = p),
            ),
            const SizedBox(height: AppSpacing.xl),

            // ── معلومات الدواء ─────────────────────────────────────────────
            _SectionLabel(label: 'معلومات الدواء'),
            const SizedBox(height: AppSpacing.sm),
            AppTextField(
              controller: _medicineCtrl,
              label: 'اسم الدواء *',
              hint: 'اكتب أي دواء، ولو لم يكن في الكتالوج',
              textInputAction: TextInputAction.next,
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? 'اكتب اسم الدواء' : null,
            ),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton(
                onPressed: _pickFromCatalog,
                child: const Text('أو اختره من الكتالوج (اختياري)'),
              ),
            ),

            const SizedBox(height: AppSpacing.xl),

            // ── الوصف ─────────────────────────────────────────────────────
            _SectionLabel(label: 'الوصف *'),
            const SizedBox(height: AppSpacing.sm),
            TextFormField(
              controller: _notesCtrl,
              maxLines: 5,
              minLines: 3,
              maxLength: 1000,
              keyboardType: TextInputType.multiline,
              decoration: InputDecoration(
                hintText: _kind == PhListingKind.wanted
                    ? 'العيار والشكل والكمية التي تحتاجها، وهل تقبل بديلاً…'
                    : 'العيار والشكل وحالة العبوة وطريقة التسليم…',
              ),
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? 'اكتب وصفاً مختصراً' : null,
            ),

            const SizedBox(height: AppSpacing.md),

            // ── الوسوم ────────────────────────────────────────────────────
            _SectionLabel(label: 'الوسوم (اختياري)'),
            const SizedBox(height: AppSpacing.sm),
            PhListingTagsDropdown(
              label: 'اختر من القائمة أو أضف وسماً',
              tags: _tags,
              onChanged: (t) => setState(() => _tags = t),
            ),

            const SizedBox(height: AppSpacing.xl),

            // ── تفاصيل إضافية: مطويّة كي يبقى النموذج بسيطاً ────────────────
            InkWell(
              onTap: () => setState(() => _showMore = !_showMore),
              borderRadius: BorderRadius.circular(AppRadius.sm),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'تفاصيل إضافية: السعر والكمية والصلاحية',
                        style: context.text.titleSmall?.copyWith(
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
            if (_showMore) ...[
              const SizedBox(height: AppSpacing.sm),
              Row(
                children: [
                  Expanded(
                    child: _LabeledField(
                      label: 'الكمية (وحدة)',
                      child: TextFormField(
                        controller: _quantityCtrl,
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                        ],
                        textInputAction: TextInputAction.next,
                        validator: (v) {
                          if (v == null || v.trim().isEmpty) return null;
                          if (int.tryParse(v.trim()) == null ||
                              int.parse(v.trim()) < 1) {
                            return 'رقم صحيح > 0';
                          }
                          return null;
                        },
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: _LabeledField(
                      label:
                          'السعر (${currencySymbol(ref.watch(pharmacyMeProvider).value?.pricingCurrency ?? 'SYP')}/الوحدة)',
                      child: TextFormField(
                        controller: _priceCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        inputFormatters: [
                          FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                        ],
                        textInputAction: TextInputAction.next,
                        validator: (v) {
                          if (v == null || v.trim().isEmpty) return null;
                          if (double.tryParse(v.trim()) == null ||
                              double.parse(v.trim()) <= 0) {
                            return 'سعر صحيح > 0';
                          }
                          return null;
                        },
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              AppTextField(
                controller: _manufacturerCtrl,
                label: 'الشركة المصنّعة',
                textInputAction: TextInputAction.next,
              ),
              const SizedBox(height: AppSpacing.md),
              // ── تاريخ انتهاء الصلاحية ──────────────────────────────────────
              _SectionLabel(label: 'تاريخ انتهاء الصلاحية'),
              const SizedBox(height: AppSpacing.sm),
              GestureDetector(
                onTap: _pickExpiry,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.lg,
                    vertical: AppSpacing.md,
                  ),
                  decoration: BoxDecoration(
                    border: Border.all(
                      color: _expiryDate == null
                          ? context.colors.outline
                          : context.colors.primary,
                    ),
                    borderRadius: BorderRadius.circular(AppRadius.md),
                    color: context.colors.surface,
                  ),
                  child: Row(
                    children: [
                      AppIcon(
                        AppIcons.calendar,
                        size: 18,
                        color: context.colors.primary,
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: Text(
                          _expiryDate == null
                              ? 'اضغط لتحديد التاريخ'
                              : 'ينتهي: ${_expiryDate!.day}/${_expiryDate!.month}/${_expiryDate!.year}',
                          style: context.text.bodyMedium?.copyWith(
                            color: _expiryDate == null
                                ? tk.hint
                                : context.colors.primary,
                          ),
                        ),
                      ),
                      if (_expiryDate != null)
                        GestureDetector(
                          onTap: () => setState(() => _expiryDate = null),
                          child: AppIcon(AppIcons.x, size: 16, color: tk.hint),
                        ),
                    ],
                  ),
                ),
              ),
            ],

            const SizedBox(height: AppSpacing.xl),

            // ── المنطقة ───────────────────────────────────────────────────
            _SectionLabel(label: 'المنطقة'),
            const SizedBox(height: AppSpacing.sm),
            _RegionRow(me: ref.watch(pharmacyMeProvider)),

            const SizedBox(height: AppSpacing.xl),

            const SizedBox(height: AppSpacing.x2l),

            if (_submitError != null)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.md),
                child: Text(
                  _submitError!,
                  style: context.text.bodySmall?.copyWith(color: tk.danger),
                ),
              ),

            AppButton(
              label: 'نشر الإعلان',
              onPressed: _submitting ? null : _submit,
              loading: _submitting,
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              'ينتهي الإعلان تلقائياً بعد 3 أيام في حال عدم وجود استجابة، '
              'أو عند الاتفاق بين الطرفين.',
              style: context.text.bodySmall?.copyWith(
                color: context.tokens.hint,
              ),
              textAlign: TextAlign.center,
            ),

            // ── إعلاناتي ────────────────────────────────────────────────
            const SizedBox(height: AppSpacing.x2l),
            Divider(height: 1, color: context.colors.outline),
            const SizedBox(height: AppSpacing.lg),
            _buildMine(),
          ],
        ),
      ),
    );
  }

  // إعلاناتي — النشطة أولاً ثم المغلقة، وكلٌّ تحت عنوان يحمل عددها.
  Widget _buildMine() {
    if (_mineLoading) {
      return const AppListSkeleton(
        variant: SkeletonVariant.card,
        count: 2,
        shrinkWrap: true,
      );
    }
    if (_mineError != null) {
      return UiError.of(_mineError!, onRetry: _loadMine);
    }

    final all = _mine ?? const <PhListingSummary>[];
    if (all.isEmpty) {
      return Padding(
        padding: const EdgeInsets.only(bottom: AppSpacing.lg),
        child: Text(
          'لا إعلانات لك بعد — انشر أوّل إعلان من النموذج أعلاه.',
          textAlign: TextAlign.center,
          style: context.text.bodySmall?.copyWith(color: context.tokens.hint),
        ),
      );
    }

    final active = all
        .where(
          (l) =>
              l.status == PhListingStatus.available ||
              l.status == PhListingStatus.booked,
        )
        .toList();
    final closed = all
        .where((l) => l.status == PhListingStatus.closed)
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (active.isNotEmpty) ...[
          AppSectionHeader(title: 'النشطة (${active.length})'),
          const SizedBox(height: AppSpacing.sm),
          for (final item in active)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.md),
              child: PhListingCard(
                listing: item,
                isOwner: true,
                onTap: () => context
                    .push(TRoutes.phListingDetail(item.id))
                    .then((_) => _loadMine()),
              ),
            ),
        ],
        if (closed.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.sm),
          AppSectionHeader(title: 'المغلقة (${closed.length})'),
          const SizedBox(height: AppSpacing.sm),
          for (final item in closed)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.md),
              child: PhListingCard(
                listing: item,
                isOwner: true,
                onTap: () => context.push(TRoutes.phListingDetail(item.id)),
              ),
            ),
        ],
      ],
    );
  }
}

/// «الجنيسي · الشركة» — وبلا شركة الجنيسي وحده، فلا تبقى نقطة معلّقة.
String _subtitleOf(MedicineCatalogItem m) => m.manufacturerName.isEmpty
    ? m.genericName
    : '${m.genericName} · ${m.manufacturerName}';

// ── ورقة البحث في الكتالوج ──────────────────────────────────────────────
class _CatalogPickerSheet extends ConsumerStatefulWidget {
  const _CatalogPickerSheet();

  @override
  ConsumerState<_CatalogPickerSheet> createState() =>
      _CatalogPickerSheetState();
}

class _CatalogPickerSheetState extends ConsumerState<_CatalogPickerSheet> {
  final _searchCtrl = TextEditingController();
  Timer? _debounce;

  List<MedicineCatalogItem> _results = const [];
  bool _loading = true;
  ApiException? _error;

  @override
  void initState() {
    super.initState();
    _run();
  }

  Future<void> _scanBarcode() async {
    final code = await Navigator.of(context).push<String>(
      MaterialPageRoute(builder: (_) => const BarcodeScannerPage()),
    );
    if (code == null || code.isEmpty || !mounted) return;

    // الباركود يُنفَّذ فوراً لا بعد مهلة الكتابة: ليس حرفاً يُتبَع بآخر.
    _debounce?.cancel();
    _searchCtrl.text = code;
    _run();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }

  void _onChanged(String _) {
    _debounce?.cancel();
    // أربعة أعشار الثانية: كتابة اسم دواء لا تستحق رحلة شبكة لكل حرف.
    _debounce = Timer(const Duration(milliseconds: 400), _run);
  }

  Future<void> _run() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final q = _searchCtrl.text.trim();
      final list = await ref
          .read(medicineCatalogRepositoryProvider)
          .search(name: q.isEmpty ? null : q, limit: 30);
      if (!mounted) return;
      setState(() {
        _results = list;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = ApiException.from(e);
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = context.colors;
    final tk = context.tokens;

    return SafeArea(
      top: false,
      child: Container(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.9,
        ),
        decoration: BoxDecoration(
          color: cs.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 10),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: cs.outline,
                borderRadius: BorderRadius.circular(AppRadius.full),
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            Text('اختيار الدواء', style: context.text.titleLarge),
            const SizedBox(height: AppSpacing.md),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.page),
              child: AppSearchBar(
                controller: _searchCtrl,
                hint: 'ابحث بالاسم التجاري أو الجنيسي أو الباركود',
                onChanged: _onChanged,
                onSubmitted: (_) => _run(),
                // التلميح كان يَعِد بالباركود بلا وسيلةٍ لإدخاله إلا طبعه
                // رقماً رقماً. والماسح هو نفسه المستعمَل في بقية شاشات
                // البحث — نفس المكوّن ونفس السلوك.
                onScanTap: _scanBarcode,
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            Flexible(
              child: _loading
                  ? const AppListSkeleton(variant: SkeletonVariant.row)
                  : _error != null
                  ? UiError.of(_error!, onRetry: _run)
                  : _results.isEmpty
                  ? const UiEmpty(
                      icon: AppIcons.pill,
                      message: 'لا دواء يطابق بحثك',
                      description:
                          'جرّب اسماً آخر، أو أغلق هذه '
                          'النافذة وأدخل الاسم يدوياً.',
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.page,
                        0,
                        AppSpacing.page,
                        AppSpacing.xl,
                      ),
                      itemCount: _results.length,
                      separatorBuilder: (_, _) =>
                          const SizedBox(height: AppSpacing.sm),
                      itemBuilder: (_, i) {
                        final m = _results[i];
                        return AppCard(
                          onTap: () => Navigator.pop(context, m),
                          child: Row(
                            children: [
                              Container(
                                width: 36,
                                height: 36,
                                decoration: BoxDecoration(
                                  color: tk.brandSurface,
                                  borderRadius: BorderRadius.circular(
                                    AppRadius.sm,
                                  ),
                                ),
                                child: Center(
                                  child: AppIcon(
                                    AppIcons.pill,
                                    size: 18,
                                    color: cs.primary,
                                  ),
                                ),
                              ),
                              const SizedBox(width: AppSpacing.md),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      m.displayName,
                                      style: context.text.bodyMedium,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      _subtitleOf(m),
                                      style: context.text.labelSmall?.copyWith(
                                        color: tk.hint,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── المنطقة (عرض فقط) ───────────────────────────────────────────────────
// تُؤخذ من ملف صيدلية المعلِن ولا تُحرَّر: الإعلان محلّي، ومنطقته منطقة
// صاحبه لا خياراً يُكتب.
class _RegionRow extends StatelessWidget {
  const _RegionRow({required this.me});

  final AsyncValue<PharmacyMe> me;

  @override
  Widget build(BuildContext context) {
    final cs = context.colors;
    final tk = context.tokens;

    final (String text, bool pending) = switch (me) {
      AsyncData(:final value) when value.governorate.isNotEmpty => (
        value.city.isEmpty
            ? value.governorate
            : '${value.city}، ${value.governorate}',
        false,
      ),
      AsyncError() => ('تعذّرت قراءة منطقة صيدليتك', true),
      _ => ('جارٍ قراءة منطقة صيدليتك…', true),
    };

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.md,
      ),
      decoration: BoxDecoration(
        color: tk.surfaceAlt,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: cs.outline),
      ),
      child: Row(
        children: [
          AppIcon(
            AppIcons.mapPin,
            size: 18,
            color: pending ? tk.hint : cs.primary,
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  text,
                  style: context.text.bodyMedium?.copyWith(
                    color: pending ? tk.hint : cs.onSurface,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  'تُؤخذ من ملف صيدليتك ولا تُعدَّل هنا',
                  style: context.text.labelSmall?.copyWith(color: tk.hint),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel({required this.label});
  final String label;

  @override
  Widget build(BuildContext context) => Text(
    label,
    style: context.text.titleSmall?.copyWith(color: context.colors.onSurface),
  );
}

class _LabeledField extends StatelessWidget {
  const _LabeledField({required this.label, required this.child});
  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 6, right: 2),
          child: Text(label, style: context.text.labelMedium),
        ),
        child,
      ],
    );
  }
}
