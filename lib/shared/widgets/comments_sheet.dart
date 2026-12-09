import 'package:flutter/material.dart';
import 'package:tawrid_app/app/theme/app_tokens_ext.dart';
import 'package:tawrid_app/shared/ui/ui.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:tawrid_app/app/theme/app_colors.dart';
import 'package:tawrid_app/app/theme/app_spacing.dart';
import 'package:tawrid_app/core/network/api_exception.dart';
import 'package:tawrid_app/models/sales_offer_models.dart';
import 'package:tawrid_app/shared/utils/relative_time.dart';
import 'package:tawrid_app/shared/widgets/app_states.dart';

// ورقة تعليقات عامة — تُعاد استخدامها لأي مصدر تعليقات (عرض بيع، طلب تسعير،
// إعلان) عبر تمرير دالّتَي التحميل والإضافة فقط.
class CommentsSheet extends StatefulWidget {
  const CommentsSheet({
    required this.loadComments,
    required this.addComment,
    super.key,
  });

  final Future<List<OfferComment>> Function() loadComments;
  final Future<OfferComment> Function(String content) addComment;

  static Future<void> show(
    BuildContext context, {
    required Future<List<OfferComment>> Function() loadComments,
    required Future<OfferComment> Function(String content) addComment,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => CommentsSheet(loadComments: loadComments, addComment: addComment),
    );
  }

  @override
  State<CommentsSheet> createState() => _CommentsSheetState();
}

class _CommentsSheetState extends State<CommentsSheet> {
  final _controller = TextEditingController();
  List<OfferComment>? _comments;
  bool _loading = true;
  bool _sending = false;
  ApiException? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list = await widget.loadComments();
      setState(() {
        _comments = list;
        _loading = false;
      });
    } catch (e) {
      setState(() {
        _error = ApiException.from(e);
        _loading = false;
      });
    }
  }

  Future<void> _send() async {
    final text = _controller.text.trim();
    if (text.isEmpty) return;

    setState(() => _sending = true);
    try {
      final comment = await widget.addComment(text);
      setState(() {
        _comments = [...(_comments ?? []), comment];
        _controller.clear();
      });
    } catch (e) {
      if (mounted) AppSnackbar.error(context, ApiException.from(e).message);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      initialChildSize: 0.65,
      minChildSize: 0.4,
      maxChildSize: 0.9,
      expand: false,
      builder: (context, scrollController) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('التعليقات', style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: AppSpacing.sm),
                Expanded(child: _buildList(scrollController)),
                const Divider(height: 1),
                const SizedBox(height: AppSpacing.sm),
                // الأيقونة داخل الحقل لا بجانبه — صفٌّ من عنصرين يقتطع
                // من عرض الكتابة ويترك فجوةً بينهما.
                TextField(
                  controller: _controller,
                  onSubmitted: (_) => _send(),
                  decoration: InputDecoration(
                    hintText: 'أضف تعليقاً...',
                    isDense: true,
                    contentPadding: const EdgeInsets.fromLTRB(
                      AppSpacing.md,
                      AppSpacing.sm,
                      AppSpacing.xs,
                      AppSpacing.sm,
                    ),
                    suffixIcon: Padding(
                      padding: const EdgeInsetsDirectional.only(
                        end: AppSpacing.xs,
                      ),
                      child: _sending
                          ? const Padding(
                              padding: EdgeInsets.all(8),
                              child: SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              ),
                            )
                          : Material(
                              color: context.colors.primary,
                              shape: const CircleBorder(),
                              child: InkWell(
                                customBorder: const CircleBorder(),
                                onTap: _send,
                                child: SizedBox(
                                  width: 34,
                                  height: 34,
                                  child: Center(
                                    child: AppIcon(
                                      AppIcons.sendRtl,
                                      size: 17,
                                      color: context.colors.onPrimary,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                    ),
                    suffixIconConstraints: const BoxConstraints(
                      minWidth: 44,
                      minHeight: 40,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(AppRadius.md),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildList(ScrollController scrollController) {
    if (_loading) {
      return const AppListSkeleton(variant: SkeletonVariant.row, count: 4);
    }
    if (_error != null) return ErrorState.of(_error!, onRetry: _load);

    final comments = _comments ?? [];
    if (comments.isEmpty) {
      return const EmptyState(message: 'لا توجد تعليقات بعد', icon: Icons.comment_outlined);
    }

    return ListView.separated(
      controller: scrollController,
      itemCount: comments.length,
      separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.sm),
      itemBuilder: (context, index) {
        final c = comments[index];
        return Align(
          alignment: c.authorType.name == 'warehouse' ? Alignment.centerRight : Alignment.centerLeft,
          child: Container(
            constraints: const BoxConstraints(maxWidth: 280),
            padding: const EdgeInsets.all(AppSpacing.sm),
            decoration: BoxDecoration(
              color: TawridColors.surfaceVariant,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(c.authorName,
                    style: GoogleFonts.cairo(
                        fontWeight: FontWeight.w600,
                        fontSize: 12,
                        color: TawridColors.textPrimary)),
                const SizedBox(height: 2),
                Text(c.content,
                    style: GoogleFonts.cairo(
                        fontSize: 13, color: TawridColors.textPrimary)),
                const SizedBox(height: 2),
                Text(formatSmartTimestamp(c.createdOn),
                    style: GoogleFonts.cairo(fontSize: 11, color: TawridColors.hint)),
              ],
            ),
          ),
        );
      },
    );
  }
}
