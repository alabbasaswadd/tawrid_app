import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tawrid_app/app/theme/app_spacing.dart';
import 'package:tawrid_app/app/theme/app_tokens_ext.dart';
import 'package:tawrid_app/core/network/api_exception.dart';
import 'package:tawrid_app/models/conversation_models.dart';
import 'package:tawrid_app/repositories/conversation_repository.dart';
import 'package:tawrid_app/shared/ui/ui.dart';

/// يختار المستودع أي صيدلية في النظام ليراسلها — لا يُشترط أن تكون قد
/// طلبت منه، ولا أن تقع ضمن مناطق تخديمه.
Future<PharmacyContact?> pickPharmacy(BuildContext context) =>
    showModalBottomSheet<PharmacyContact>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      backgroundColor: context.colors.surface,
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
        child: SizedBox(
          height: MediaQuery.sizeOf(ctx).height * 0.8,
          child: Column(
            children: [
              Text('محادثة جديدة', style: ctx.text.titleLarge),
              const SizedBox(height: AppSpacing.md),
              const Expanded(child: _PharmacyPicker()),
            ],
          ),
        ),
      ),
    );

class _PharmacyPicker extends ConsumerStatefulWidget {
  const _PharmacyPicker();

  @override
  ConsumerState<_PharmacyPicker> createState() => _PharmacyPickerState();
}

class _PharmacyPickerState extends ConsumerState<_PharmacyPicker> {
  final _searchCtrl = TextEditingController();
  Timer? _debounce;

  List<PharmacyContact> _items = const [];
  int _total = 0;
  int _page = 0;
  bool _loading = false;
  ApiException? _error;

  /// رقم آخر بحث: ردٌّ متأخّر لا يكتب فوق نتائج بحثٍ أحدث.
  int _request = 0;

  @override
  void initState() {
    super.initState();
    _search();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }

  void _onChanged(String _) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), _search);
  }

  void _search() {
    _items = const [];
    _total = 0;
    _page = 0;
    _loadPage();
  }

  void _loadMore() {
    if (_loading || _error != null || _items.length >= _total) return;
    _loadPage();
  }

  Future<void> _loadPage() async {
    final request = ++_request;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final (items, total) = await ref
          .read(whConversationRepositoryProvider)
          .searchPharmacies(query: _searchCtrl.text.trim(), page: _page + 1);
      if (!mounted || request != _request) return;
      setState(() {
        _page++;
        _items = [..._items, ...items];
        // صفحةٌ فارغة تعني النهاية ولو قال العدّاد غير ذلك.
        _total = items.isEmpty ? _items.length : total;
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
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.page),
          child: AppSearchBar(
            controller: _searchCtrl,
            hint: 'ابحث باسم الصيدلية أو المحافظة أو المدينة',
            autofocus: false,
            onChanged: _onChanged,
            onSubmitted: (_) {
              _debounce?.cancel();
              _search();
            },
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        Expanded(child: _results()),
      ],
    );
  }

  Widget _results() {
    if (_error != null) {
      return UiError.of(
        _error!,
        onRetry: _loadPage,
      );
    }
    if (_items.isEmpty) {
      return _loading
          ? const AppListSkeleton(variant: SkeletonVariant.row)
          : const UiEmpty(message: 'لا صيدلية تطابق بحثك');
    }

    final hasMore = _items.length < _total;
    return ListView.builder(
      itemCount: _items.length + (hasMore ? 1 : 0),
      itemBuilder: (context, i) {
        if (i == _items.length) {
          // بلوغ ذيل القائمة يطلب ما بعدها — بعد الإطار لا أثناء بنائه.
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _loadMore();
          });
          return const Padding(
            padding: EdgeInsets.all(AppSpacing.lg),
            child: Center(child: DotsLoader()),
          );
        }

        final p = _items[i];
        return ListTile(
          contentPadding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.page,
          ),
          leading: CircleAvatar(
            backgroundColor: context.tokens.brandSurface,
            child: AppIcon(
              AppIcons.pill,
              size: 18,
              color: context.colors.primary,
            ),
          ),
          title: Text(
            p.name,
            style: context.text.titleSmall,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          subtitle: Text(
            p.area,
            style: context.text.bodySmall?.copyWith(
              color: context.tokens.hint,
            ),
          ),
          onTap: () => Navigator.pop(context, p),
        );
      },
    );
  }
}
