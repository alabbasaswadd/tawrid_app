import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tawrid_app/app/theme/app_spacing.dart';
import 'package:tawrid_app/app/theme/app_tokens_ext.dart';
import 'package:tawrid_app/models/ph_listing_models.dart';
import 'package:tawrid_app/repositories/ph_listing_repository.dart';
import 'package:tawrid_app/shared/ui/ui.dart';

/// بايتات صورة الإعلان — تُجلب بالتوكن (المسار خلف المصادقة) لا برابطٍ
/// مباشر. تبقى خمس دقائق بعد غيابها كي لا يُعيد التمرير جلبها.
final phListingImageProvider = FutureProvider.autoDispose
    .family<Uint8List, String>((ref, id) async {
      final bytes = await ref.watch(phListingRepositoryProvider).getImage(id);
      final link = ref.keepAlive();
      final timer = Timer(const Duration(minutes: 5), link.close);
      ref.onDispose(timer.cancel);
      return bytes;
    }, retry: (_, _) => null);

/// لون نوع الإعلان وأيقونته — مصدرٌ واحد للبطاقة والتفاصيل.
extension PhListingKindUi on PhListingKind {
  StatusTone get tone => switch (this) {
    PhListingKind.offer => StatusTone.brand,
    PhListingKind.wanted => StatusTone.info,
  };

  AppIcons get icon => switch (this) {
    PhListingKind.offer => AppIcons.package,
    PhListingKind.wanted => AppIcons.search,
  };
}

/// صورة الدواء، أو مربّعٌ بلون نوع الإعلان حين لا صورة — فتبقى البطاقات
/// على محاذاةٍ واحدة، ويُعرف المطلوب من الموجود قبل قراءة الكلمة.
class PhListingPhoto extends ConsumerWidget {
  const PhListingPhoto({
    required this.listing,
    required this.width,
    required this.height,
    this.iconSize = 28,
    super.key,
  });

  final PhListingSummary listing;
  final double width;
  final double height;
  final double iconSize;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final placeholder = _placeholder(context);
    final image = listing.hasImage
        ? ref.watch(phListingImageProvider(listing.id))
        : null;

    return ClipRRect(
      borderRadius: BorderRadius.circular(AppRadius.md),
      child: SizedBox(
        width: width,
        height: height,
        child: switch (image) {
          AsyncData(:final value) => Image.memory(
            value,
            fit: BoxFit.cover,
            gaplessPlayback: true,
            semanticLabel: 'صورة ${listing.medicineName}',
            errorBuilder: (_, _, _) => placeholder,
          ),
          _ => placeholder,
        },
      ),
    );
  }

  Widget _placeholder(BuildContext context) {
    final cs = context.colors;
    final tk = context.tokens;
    final wanted = listing.kind == PhListingKind.wanted;
    return ColoredBox(
      color: wanted ? tk.info.withValues(alpha: .12) : tk.brandSurface,
      child: Center(
        child: AppIcon(
          AppIcons.pill,
          size: iconSize,
          color: wanted ? tk.info : cs.primary,
        ),
      ),
    );
  }
}

/// وسوم الإعلان نصّاً ملوّناً لا شرائح: الشريحة تُوهم أنها تُضغط.
class PhListingTagsLine extends StatelessWidget {
  const PhListingTagsLine({required this.tags, super.key});

  final List<String> tags;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: AppSpacing.sm,
    runSpacing: 2,
    children: [
      for (final t in tags)
        Text(
          '#$t',
          style: context.text.labelMedium?.copyWith(
            color: context.colors.primary,
          ),
        ),
    ],
  );
}
