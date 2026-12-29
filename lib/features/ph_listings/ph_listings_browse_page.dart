import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:tawrid_app/app/router/routes.dart';
import 'package:tawrid_app/app/theme/app_spacing.dart';
import 'package:tawrid_app/app/theme/app_tokens_ext.dart';
import 'package:tawrid_app/core/network/api_exception.dart';
import 'package:tawrid_app/models/ph_listing_models.dart';
import 'package:tawrid_app/repositories/ph_listing_repository.dart';
import 'package:tawrid_app/shared/ui/ui.dart';

import 'widgets/ph_listing_card.dart';
import 'widgets/ph_listing_form_fields.dart';
import 'widgets/ph_listing_photo.dart';

// إعلانات الصيادلة — ما يعرضه زملاء المهنة وما يبحثون عنه. سؤالان تجيبهما
// الشاشة: «ماذا عند غيري؟» و«مَن يحتاج ما عندي؟».
//
// «إعلاناتي» ليست لساناً هنا: شاشة «إعلان جديد» تحملها، فمن يفتحها ليَعرض
// يرى ما عرضه سابقاً في سياق العرض نفسه — ولا يُطلب منه الاختيار بين
// لسانين متشابهين قبل أن يرى ما خلفهما.
class PhListingsBrowsePage extends ConsumerStatefulWidget {
  const PhListingsBrowsePage({super.key});

  @override
  ConsumerState<PhListingsBrowsePage> createState() =>
      _PhListingsBrowsePageState();
}

class _PhListingsBrowsePageState extends ConsumerState<PhListingsBrowsePage> {
  final _searchCtrl = TextEditingController();
  Timer? _debounce;

  List<PhListingSummary>? _items;
  bool _loading = true;
  ApiException? _error;
  String _search = '';
  PhListingKind? _kind;
  String? _tag;

  /// رقم آخر طلب: تبديل المرشّحات سريعاً يُسابق الردود، والمتأخّر منها
  /// لا يكتب فوق الأحدث.
  int _request = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }

  // بدون ديباونس: كل حرف يطلب إعادة تحميل كاملة تُظهر هيكل تحميل يُخفي
  // حقل البحث نفسه — فيفقد تركيزه ولوحة المفاتيح أثناء الكتابة. نصف ثانية
  // قبل الطلب تمنع ذلك وتمنع رحلة شبكة لكل حرف.
  void _onSearchChanged(String v) {
    _search = v;
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 450), _load);
  }

  Future<void> _load() async {
    final request = ++_request;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list = await ref
          .read(phListingRepositoryProvider)
          .getListings(
            kind: _kind,
            tag: _tag,
            search: _search.trim().isEmpty ? null : _search.trim(),
          );
      if (!mounted || request != _request) return;
      setState(() {
        _items = list;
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const InnerTopBar(title: 'إعلانات الصيادلة'),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () =>
            context.push(TRoutes.phListingCreate).then((_) => _load()),
        backgroundColor: context.colors.primary,
        foregroundColor: context.colors.onPrimary,
        icon: const AppIcon(AppIcons.plus, size: 20),
        label: const Text('إعلان جديد'),
      ),
      body: RefreshIndicator(onRefresh: _load, child: _buildBody()),
    );
  }

  // الشريط والفلاتر ثابتان دائماً — لا يختفيان أثناء إعادة التحميل، حتى لا
  // يفقد حقل البحث تركيزه ولوحة المفاتيح مع كل حرف يُكتب.
  Widget _buildBody() {
    final tk = context.tokens;

    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.page,
        AppSpacing.xs,
        AppSpacing.page,
        // مساحةٌ تحت آخر بطاقة كي لا يحجبها الزرّ العائم.
        96,
      ),
      children: [
        const SizedBox(height: AppSpacing.sm),
        Text(
          'اطلب دواءً تحتاجه أو اعرض ما عندك — بين الصيادلة فقط.',
          style: context.text.bodySmall?.copyWith(color: tk.hint),
        ),
        const SizedBox(height: AppSpacing.md),

        // ── بحث ────────────────────────────────────────────────────────────
        AppSearchBar(
          controller: _searchCtrl,
          hint: 'ابحث باسم الدواء أو الوسم',
          onChanged: _onSearchChanged,
        ),
        const SizedBox(height: AppSpacing.sm),

        // ── مطلوب / موجود ───────────────────────────────────────────────────
        AppSegmentedToggle(
          items: [
            const SegmentItem(label: 'الكل'),
            for (final k in PhListingKind.values)
              SegmentItem(label: k.label, icon: k.icon),
          ],
          selected: _kind == null ? 0 : _kind!.index + 1,
          onChanged: (i) {
            setState(() => _kind = i == 0 ? null : PhListingKind.values[i - 1]);
            _load();
          },
        ),
        const SizedBox(height: AppSpacing.sm),

        // ── الوسوم ──────────────────────────────────────────────────────────
        PhListingTagsDropdown(
          label: _tag == null ? 'كل الوسوم' : 'مُصفّى بالوسم',
          tags: [?_tag],
          options: _tagOptions,
          single: true,
          onChanged: (t) {
            setState(() => _tag = t.firstOrNull);
            _load();
          },
        ),
        const SizedBox(height: AppSpacing.md),

        // ── نتائج البحث ──────────────────────────────────────────────────
        ..._buildResults(),
      ],
    );
  }

  /// المقترحة، ثم ما كتبه المعلِنون في النتائج المعروضة.
  List<String> get _tagOptions => {
    ...PhListingTags.suggested,
    ?_tag,
    for (final l in _items ?? const <PhListingSummary>[]) ...l.tags,
  }.toList();

  // قائمةٌ لا عمود: أبناء ListView يُبنون عند ظهورهم، فلا تُجلب صور ثلاثين
  // إعلاناً دفعةً واحدة.
  List<Widget> _buildResults() {
    if (_loading) {
      return const [
        Padding(
          padding: EdgeInsets.symmetric(vertical: AppSpacing.lg),
          child: AppListSkeleton(
            variant: SkeletonVariant.card,
            count: 3,
            shrinkWrap: true,
          ),
        ),
      ];
    }
    if (_error != null) {
      return [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.lg),
          child: UiError.of(_error!, onRetry: _load),
        ),
      ];
    }

    final items = _items ?? const [];
    if (items.isEmpty) {
      final filtered = _kind != null || _tag != null || _search.isNotEmpty;
      return [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.x3l),
          child: UiEmpty(
            icon: AppIcons.pill,
            message: filtered
                ? 'لا إعلانات تطابق بحثك'
                : 'لا إعلانات حالياً — كن أوّل من ينشر',
          ),
        ),
      ];
    }

    return [
      for (final item in items)
        Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.md),
          child: PhListingCard(
            listing: item,
            onTap: () => context.push(TRoutes.phListingDetail(item.id)),
          ),
        ),
    ];
  }
}
