import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tawrid_app/app/theme/app_spacing.dart';
import 'package:tawrid_app/app/theme/app_tokens_ext.dart';
import 'package:tawrid_app/core/network/api_exception.dart';
import 'package:tawrid_app/models/geo_models.dart';
import 'package:tawrid_app/models/sales_offer_models.dart';
import 'package:tawrid_app/repositories/geo_repository.dart';
import 'package:tawrid_app/repositories/warehouse_service_area_repository.dart';
import 'package:tawrid_app/shared/ui/ui.dart';

// مُنتقي مناطق مستهدفة متعددة لعرض البيع — يعرض المناطق المختارة كرقاقات
// مقروءة، ويفتح ورقة اختيار تعرض **مناطق خدمة المستودع فقط** (لا كل سوريا)
// مجمّعة حسب المحافظة مع تحديد متعدد.
class MultiRegionPicker extends StatelessWidget {
  const MultiRegionPicker({
    required this.regions,
    required this.onChanged,
    super.key,
  });

  final List<TargetRegion> regions;
  final ValueChanged<List<TargetRegion>> onChanged;

  /// يفتح الاختيار مباشرةً لمن يعرض المناطق بطريقته.
  static Future<List<TargetRegion>?> pick(
    BuildContext context,
    List<TargetRegion> initial,
  ) =>
      showModalBottomSheet<List<TargetRegion>>(
        context: context,
        isScrollControlled: true,
        builder: (_) => _SelectRegionsSheet(initial: initial),
      );

  Future<void> _openSheet(BuildContext context) async {
    final result = await pick(context, regions);
    if (result != null) onChanged(result);
  }

  @override
  Widget build(BuildContext context) {
    final cs = context.colors;
    final tk = context.tokens;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (regions.isEmpty)
          Material(
            color: tk.brandSurfaceSubtle,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadius.md),
              side: BorderSide(color: cs.outline),
            ),
            child: InkWell(
              onTap: () => _openSheet(context),
              borderRadius: BorderRadius.circular(AppRadius.md),
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: Row(
                  children: [
                    AppIcon(AppIcons.mapPin, color: cs.primary, size: 20),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Text(
                        'اختر مناطق الاستهداف من مناطق خدمتك',
                        style:
                            context.text.bodySmall?.copyWith(color: cs.primary),
                      ),
                    ),
                    AppIcon(AppIcons.chevronForwardRtl, color: cs.primary),
                  ],
                ),
              ),
            ),
          )
        else ...[
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              for (var i = 0; i < regions.length; i++)
                AppFilterChip(
                  label: regions[i].label,
                  onRemoved: () => onChanged([...regions]..removeAt(i)),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          TextButton.icon(
            onPressed: () => _openSheet(context),
            icon: const AppIcon(AppIcons.pencil, size: 18),
            label: Text('تعديل المناطق (${regions.length})'),
          ),
        ],
      ],
    );
  }
}

class _SelectRegionsSheet extends ConsumerStatefulWidget {
  const _SelectRegionsSheet({required this.initial});
  final List<TargetRegion> initial;

  @override
  ConsumerState<_SelectRegionsSheet> createState() => _SelectRegionsSheetState();
}

class _SelectRegionsSheetState extends ConsumerState<_SelectRegionsSheet> {
  late List<TargetRegion> _sel;

  // المحافظات الموسَّعة — تُفتح ابتداءً ما فيها اختيار، فيُرى ما اختير سابقاً
  // بلا بحثٍ عنه في صفوفٍ مطويّة.
  late final Set<String> _expanded;

  @override
  void initState() {
    super.initState();
    _sel = [...widget.initial];
    _expanded = {for (final r in _sel) r.governorate};
  }

  bool _isCity(String gov, String city) =>
      _sel.any((r) => r.governorate == gov && r.city == city);
  bool _isWhole(String gov) =>
      _sel.any((r) => r.governorate == gov && (r.city == null || r.city!.isEmpty));

  void _toggleCity(String gov, String city) {
    setState(() {
      if (_isCity(gov, city)) {
        _sel.removeWhere((r) => r.governorate == gov && r.city == city);
      } else {
        // اختيار مدينة محددة يلغي اختيار «كل المحافظة»
        _sel.removeWhere((r) => r.governorate == gov && (r.city == null || r.city!.isEmpty));
        _sel.add(TargetRegion(governorate: gov, city: city));
      }
    });
  }

  void _toggleWhole(String gov) {
    setState(() {
      if (_isWhole(gov)) {
        _sel.removeWhere((r) => r.governorate == gov && (r.city == null || r.city!.isEmpty));
      } else {
        // «كل المحافظة» يلغي اختيار المدن المفردة لنفس المحافظة
        _sel.removeWhere((r) => r.governorate == gov);
        _sel.add(TargetRegion(governorate: gov, city: null));
      }
    });
  }

  void _toggleExpanded(String gov) => setState(() {
        if (!_expanded.remove(gov)) _expanded.add(gov);
      });

  @override
  Widget build(BuildContext context) {
    final areas = ref.watch(myServiceGovernoratesProvider);
    final tk = context.tokens;

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: DraggableScrollableSheet(
        initialChildSize: 0.7,
        minChildSize: 0.4,
        maxChildSize: 0.92,
        expand: false,
        builder: (context, scrollController) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 10),
            Center(
              child: Container(
                width: 42,
                height: 4,
                decoration: BoxDecoration(
                  color: tk.outlineStrong,
                  borderRadius: BorderRadius.circular(AppRadius.full),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                  AppSpacing.page, AppSpacing.md, AppSpacing.page, AppSpacing.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('اختر مناطق الاستهداف', style: context.text.titleMedium),
                  const SizedBox(height: 2),
                  Text('من مناطق خدمة مستودعك فقط',
                      style: context.text.bodySmall?.copyWith(color: tk.hint)),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: areas.when(
                loading: () => const AppListSkeleton(
                    variant: SkeletonVariant.row, count: 5),
                error: (e, _) => UiError.of(
                  ApiException.from(e),
                  onRetry: () {
                    // المناطق مشتقّة من قائمة المحافظات، فالعطل قد يكون في
                    // أيّهما — تُعاد القائمتان معاً.
                    ref.invalidate(governoratesProvider);
                    ref.invalidate(myServiceGovernoratesProvider);
                  },
                ),
                data: (govs) => govs.isEmpty
                    ? const UiEmpty(
                        icon: AppIcons.mapPin,
                        message: 'لم تُحدَّد مناطق خدمة لمستودعك بعد',
                        description:
                            'حدِّد مناطق التغطية من: المستودع ← مناطق الخدمة',
                      )
                    : ListView.separated(
                        controller: scrollController,
                        padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.page,
                            vertical: AppSpacing.md),
                        itemCount: govs.length,
                        separatorBuilder: (_, _) =>
                            const SizedBox(height: AppSpacing.sm),
                        itemBuilder: (_, i) => _buildGovernorate(govs[i]),
                      ),
              ),
            ),
            const Divider(height: 1),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.page, vertical: AppSpacing.sm),
                child: Row(
                  children: [
                    Expanded(
                      child: Text('${_sel.length} منطقة مختارة',
                          style:
                              context.text.bodySmall?.copyWith(color: tk.hint)),
                    ),
                    AppButton(
                      label: 'تطبيق',
                      fullWidth: false,
                      onPressed: () => Navigator.pop(context, _sel),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // المربّع يختار المحافظة كلها، والصف يوسّعها لاختيار مدنٍ بعينها — نفس
  // سلوك شاشة «مناطق التغطية».
  Widget _buildGovernorate(Governorate g) {
    final whole = _isWhole(g.name);
    final picked = _sel
        .where((r) => r.governorate == g.name && (r.city?.isNotEmpty ?? false))
        .length;
    final expanded = _expanded.contains(g.name);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GovernorateRow(
          name: g.name,
          selection: whole
              ? AppCheckState.all
              : picked > 0
                  ? AppCheckState.partial
                  : AppCheckState.none,
          countLabel: whole ? 'كل المحافظة' : '$picked من ${g.cities.length}',
          expanded: expanded,
          onTap: () => _toggleExpanded(g.name),
          onCheckboxTap: () => _toggleWhole(g.name),
        ),
        if (expanded)
          for (final c in g.cities)
            CityRow(
              name: c.name,
              selected: whole || _isCity(g.name, c.name),
              // «كل المحافظة» تشمل المدن كلها، فلا تُنزَع مدينةٌ منها وحدها.
              onTap: whole ? null : () => _toggleCity(g.name, c.name),
            ),
      ],
    );
  }
}
