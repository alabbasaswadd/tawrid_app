import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;
import 'package:tawrid_app/app/theme/app_spacing.dart';
import 'package:tawrid_app/app/theme/app_tokens_ext.dart';
import 'package:tawrid_app/models/ph_listing_models.dart';
import 'package:tawrid_app/shared/ui/ui.dart';

/// يصغّر الصورة إلى ١٢٨٠ بكسل JPEG: صورة الكاميرا بضعة ميغابايت لا يحتاجها
/// إعلان. ويُسقط بيانات EXIF — فيها غالباً إحداثيات مكان التصوير.
/// يعيد null إن لم تُقرأ الصورة.
Uint8List? compressListingPhoto(Uint8List bytes) {
  try {
    final decoded = img.decodeImage(bytes);
    if (decoded == null) return null;
    var photo = img.bakeOrientation(decoded);
    const maxSide = 1280;
    if (photo.width > maxSide || photo.height > maxSide) {
      photo = photo.width >= photo.height
          ? img.copyResize(photo, width: maxSide)
          : img.copyResize(photo, height: maxSide);
    }
    photo.exif = img.ExifData();
    return img.encodeJpg(photo, quality: 80);
  } catch (_) {
    return null;
  }
}

// ── صورة الدواء (اختيارية) ──────────────────────────────────────────────
class PhListingPhotoField extends StatefulWidget {
  const PhListingPhotoField({
    required this.photo,
    required this.onChanged,
    super.key,
  });

  final Uint8List? photo;
  final ValueChanged<Uint8List?> onChanged;

  @override
  State<PhListingPhotoField> createState() => _PhListingPhotoFieldState();
}

class _PhListingPhotoFieldState extends State<PhListingPhotoField> {
  bool _busy = false;

  Future<void> _pick() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      // الضغط عندنا في compressListingPhoto؛ ضغط الحزمة الافتراضي (٣٠٪) فوقه
      // يطمس كتابة العلبة.
      final picked = await FilePicker.platform.pickFiles(
        type: FileType.image,
        withData: true,
        compressionQuality: 0,
      );
      final bytes = picked?.files.firstOrNull?.bytes;
      if (bytes == null) return;

      final photo = await compute(compressListingPhoto, bytes);
      if (!mounted) return;
      if (photo == null) {
        AppSnackbar.error(context, 'تعذّرت قراءة الصورة — جرّب JPG أو PNG');
        return;
      }
      widget.onChanged(photo);
    } catch (_) {
      if (mounted) AppSnackbar.error(context, 'تعذّر فتح الصور');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = context.colors;
    final tk = context.tokens;
    final photo = widget.photo;

    if (photo != null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(AppRadius.lg),
            child: Image.memory(
              photo,
              height: 190,
              fit: BoxFit.cover,
              semanticLabel: 'صورة الدواء المختارة',
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: [
              Expanded(
                child: AppButton(
                  label: 'تغيير الصورة',
                  icon: AppIcons.image,
                  variant: AppButtonVariant.outline,
                  compact: true,
                  loading: _busy,
                  onPressed: _pick,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: AppButton(
                  label: 'إزالة',
                  icon: AppIcons.trash,
                  variant: AppButtonVariant.text,
                  compact: true,
                  onPressed: _busy ? null : () => widget.onChanged(null),
                ),
              ),
            ],
          ),
        ],
      );
    }

    return AppCard(
      color: tk.brandSurfaceSubtle,
      onTap: _pick,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: AppSpacing.xl,
      ),
      child: SizedBox(
        width: double.infinity,
        child: Column(
          children: [
            if (_busy)
              const SizedBox(height: 28, child: UiLoading())
            else
              AppIcon(AppIcons.image, size: 28, color: cs.primary),
            const SizedBox(height: AppSpacing.sm),
            Text('أضف صورة للدواء', style: context.text.titleSmall),
            Text(
              'اختيارية — وتساعد زملاءك على التعرّف إليه',
              textAlign: TextAlign.center,
              style: context.text.bodySmall?.copyWith(color: tk.hint),
            ),
          ],
        ),
      ),
    );
  }
}

// ── الوسوم: حقلٌ يفتح قائمة ──────────────────────────────────────────────

/// حقلٌ منسدل يفتح قائمة الوسوم. للنشر (عدّة وسوم) وللتصفية (وسمٌ واحد).
class PhListingTagsDropdown extends StatelessWidget {
  const PhListingTagsDropdown({
    required this.label,
    required this.tags,
    required this.onChanged,
    this.options = PhListingTags.suggested,
    this.single = false,
    super.key,
  });

  final String label;
  final List<String> tags;
  final ValueChanged<List<String>> onChanged;
  final List<String> options;

  /// وسمٌ واحد: الاختيار يُغلق القائمة، والجديد يحلّ محلّ السابق.
  final bool single;

  @override
  Widget build(BuildContext context) {
    final cs = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppCard(
          radius: AppRadius.md,
          onTap: () => showModalBottomSheet<void>(
            context: context,
            isScrollControlled: true,
            useSafeArea: true,
            showDragHandle: true,
            backgroundColor: cs.surface,
            builder: (_) => _TagsSheet(
              tags: tags,
              options: options,
              single: single,
              onChanged: onChanged,
            ),
          ),
          child: Row(
            children: [
              AppIcon(AppIcons.tag, size: 18, color: cs.primary),
              const SizedBox(width: AppSpacing.sm),
              Expanded(child: Text(label, style: context.text.bodyMedium)),
              AppIcon(
                AppIcons.chevronDown,
                size: 18,
                color: cs.onSurfaceVariant,
              ),
            ],
          ),
        ),
        if (tags.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              for (final t in tags)
                AppFilterChip(
                  label: t,
                  onRemoved: () => onChanged([...tags]..remove(t)),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

class _TagsSheet extends StatefulWidget {
  const _TagsSheet({
    required this.tags,
    required this.options,
    required this.single,
    required this.onChanged,
  });

  final List<String> tags;
  final List<String> options;
  final bool single;
  final ValueChanged<List<String>> onChanged;

  @override
  State<_TagsSheet> createState() => _TagsSheetState();
}

class _TagsSheetState extends State<_TagsSheet> {
  final _ctrl = TextEditingController();
  late List<String> _tags = widget.tags;

  /// يحفظ ما كُتب ولو أُلغي اختياره، فلا يختفي صفّه تحت الإصبع.
  late final Set<String> _options = {...widget.options, ...widget.tags};
  String? _error;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  // كل تغيير يصل الصفحة فوراً: إغلاق القائمة بالسحب لا يُضيع الاختيار.
  void _set(List<String> tags) {
    setState(() {
      _tags = tags;
      _options.addAll(tags);
      _error = null;
    });
    widget.onChanged(tags);
    if (widget.single) Navigator.pop(context);
  }

  void _toggle(String tag) {
    if (_tags.contains(tag)) {
      _set([..._tags]..remove(tag));
    } else {
      _add(tag);
    }
  }

  bool _add(String raw) {
    final (tags, error) = PhListingTags.add(
      widget.single ? const [] : _tags,
      raw,
    );
    if (error != null) {
      setState(() => _error = error);
      return false;
    }
    _set(tags);
    return true;
  }

  void _addTyped() {
    if (_ctrl.text.trim().isEmpty) return;
    if (_add(_ctrl.text)) _ctrl.clear();
  }

  // وسمٌ كُتب ونُسي زرّ «إضافة» يُضمّ بدل أن يضيع بصمت.
  void _done() {
    if (_ctrl.text.trim().isNotEmpty && !_add(_ctrl.text)) return;
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.page,
        0,
        AppSpacing.page,
        AppSpacing.lg + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            widget.single ? 'تصفية بالوسم' : 'اختر الوسوم',
            style: context.text.titleLarge,
          ),
          const SizedBox(height: AppSpacing.md),
          Row(
            children: [
              Expanded(
                child: AppTextField(
                  controller: _ctrl,
                  hint: 'اكتب وسماً آخر…',
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _addTyped(),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              AppButton(
                label: widget.single ? 'تصفية' : 'إضافة',
                variant: AppButtonVariant.outline,
                fullWidth: false,
                onPressed: _addTyped,
              ),
            ],
          ),
          if (_error != null) ...[
            const SizedBox(height: AppSpacing.xs),
            Text(
              _error!,
              style: context.text.bodySmall?.copyWith(
                color: context.tokens.danger,
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.sm),
          Flexible(
            child: ListView(
              shrinkWrap: true,
              children: [
                for (final t in _options)
                  CityRow(
                    name: t,
                    selected: _tags.contains(t),
                    onTap: () => _toggle(t),
                  ),
              ],
            ),
          ),
          if (!widget.single) ...[
            const SizedBox(height: AppSpacing.md),
            AppButton(
              label: _tags.isEmpty ? 'تم' : 'تم (${_tags.length})',
              onPressed: _done,
            ),
          ],
        ],
      ),
    );
  }
}
