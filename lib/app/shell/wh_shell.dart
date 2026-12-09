import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:tawrid_app/app/feature_flags.dart';
import 'package:tawrid_app/app/router/routes.dart';
import 'package:tawrid_app/app/theme/app_tokens_ext.dart';
import 'package:tawrid_app/core/session/warehouse_session.dart';
import 'package:tawrid_app/repositories/conversation_repository.dart';
import 'package:tawrid_app/repositories/warehouse_profile_repository.dart';
import 'package:tawrid_app/shared/ui/ui.dart';
import 'package:tawrid_app/shared/widgets/app_states.dart';

// قشرة المستودع — التنقّل كلّه في درج جانبي يُفتح من زرّ القائمة في
// الشريط العلوي أو بالسحب من حافّة اليمين (بداية القراءة في RTL).
class WhShell extends ConsumerStatefulWidget {
  const WhShell({required this.navigationShell, super.key});

  final StatefulNavigationShell navigationShell;

  @override
  ConsumerState<WhShell> createState() => _WhShellState();
}

class _WhShellState extends ConsumerState<WhShell>
    with SingleTickerProviderStateMixin {
  final _scaffoldKey = GlobalKey<ScaffoldState>();

  late final AnimationController _ctrl;
  late final Animation<double> _fade;
  double _slideDir = 0.0;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 200),
    );
    _fade = CurvedAnimation(parent: _ctrl, curve: Curves.easeOut);
    _ctrl.value = 1.0;
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _goBranch(int i) {
    _scaffoldKey.currentState?.closeDrawer();
    if (i != widget.navigationShell.currentIndex) {
      _slideDir = i > widget.navigationShell.currentIndex ? -0.06 : 0.06;
      _ctrl.forward(from: 0.0);
    }
    widget.navigationShell.goBranch(
      i,
      initialLocation: i == widget.navigationShell.currentIndex,
    );
  }

  // وجهة خارج القشرة: تُدفَع فوقها، فيُغلق الدرج أولاً كي لا يبقى مفتوحاً
  // تحت الشاشة الجديدة عند الرجوع.
  void _push(String route) {
    _scaffoldKey.currentState?.closeDrawer();
    context.push(route);
  }

  void _confirmLogout() {
    _scaffoldKey.currentState?.closeDrawer();
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('تسجيل الخروج'),
        content: const Text('هل تريد تسجيل الخروج من حساب المستودع؟'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: context.colors.error),
            onPressed: () async {
              Navigator.pop(ctx);
              await ref.read(warehouseSessionProvider.notifier).clear();
              if (mounted) AppSnackbar.success(context, 'تم تسجيل الخروج');
            },
            child: const Text('خروج'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final hasUnread =
        (ref.watch(whUnreadConversationsProvider).value ?? 0) > 0;
    final me = ref.watch(warehouseMeProvider).value;
    final current = widget.navigationShell.currentIndex;

    return PopScope(
      canPop: current == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && current != 0) _goBranch(0);
      },
      child: Scaffold(
        key: _scaffoldKey,
        drawer: AppDrawer(
          title: me?.warehouseName ?? 'مستودعي',
          subtitle: me?.city.isEmpty ?? true ? null : me!.city,
          avatarIcon: AppIcons.warehouse,
          onHeaderTap: () => _push(TRoutes.whProfile),
          sections: [
            // بلا عنوان: وجهات اليوم — ما يُفتح كل يوم بلا تفكير.
            AppDrawerSection(
              items: [
                AppDrawerItem(
                  icon: AppIcons.home,
                  label: 'الرئيسية',
                  selected: current == 0,
                  onTap: () => _goBranch(0),
                ),
                AppDrawerItem(
                  icon: AppIcons.clipboardList,
                  label: 'الطلبات',
                  selected: current == 1,
                  onTap: () => _goBranch(1),
                ),
                AppDrawerItem(
                  icon: AppIcons.messageSquare,
                  label: 'الرسائل',
                  selected: current == 2,
                  showBadge: hasUnread,
                  onTap: () => _goBranch(2),
                ),
              ],
            ),
            // ما أعرضه على الصيدليات.
            AppDrawerSection(
              label: 'البيع',
              items: [
                AppDrawerItem(
                  icon: AppIcons.tag,
                  label: 'عروضي',
                  onTap: () => _push(TRoutes.whOffers),
                ),
                AppDrawerItem(
                  icon: AppIcons.megaphone,
                  label: 'إعلانات الخصم',
                  onTap: () => _push(TRoutes.whAnnouncements),
                ),
                if (FeatureFlags.tenders)
                  AppDrawerItem(
                    icon: AppIcons.fileText,
                    label: 'طلبات التسعير',
                    onTap: () => _push(TRoutes.whTenders),
                  ),
              ],
            ),
            // ما أملكه وما أختار منه — مخزوني والمرجع الذي يغذّيه.
            AppDrawerSection(
              label: 'الأدوية',
              items: [
                AppDrawerItem(
                  icon: AppIcons.package,
                  label: 'أدويتي',
                  selected: current == 3,
                  onTap: () => _goBranch(3),
                ),
                AppDrawerItem(
                  icon: AppIcons.bookOpen,
                  label: 'الكتالوج العام',
                  onTap: () => _push(TRoutes.whMedicineCatalog),
                ),
                AppDrawerItem(
                  icon: AppIcons.scanBarcode,
                  label: 'استيراد أدويتك بالذكاء الاصطناعي',
                  onTap: () => _push(TRoutes.whImportInventory),
                ),
              ],
            ),
            AppDrawerSection(
              label: 'الإعدادات',
              items: [
                AppDrawerItem(
                  icon: AppIcons.bell,
                  label: 'الإشعارات',
                  onTap: () => _push(TRoutes.whNotificationSettings),
                ),
                AppDrawerItem(
                  icon: AppIcons.settings,
                  label: 'إعدادات الطلبيات',
                  onTap: () => _push(TRoutes.whOrderSettings),
                ),
              ],
            ),
          ],
          // الذيل: «حسابي» ثم الخروج — ما يخصّ الحساب نفسه مجتمعٌ في
          // قاع الدرج، بعيداً عن مجموعات العمل اليومي.
          footer: [
            AppDrawerItem(
              icon: AppIcons.user,
              label: 'حسابي',
              selected: current == 4,
              onTap: () => _goBranch(4),
            ),
            AppDrawerItem(
              icon: AppIcons.logOut,
              label: 'تسجيل الخروج',
              tone: AppDrawerItemTone.danger,
              onTap: _confirmLogout,
            ),
          ],
        ),
        body: AppDrawerScope(
          openDrawer: () => _scaffoldKey.currentState?.openDrawer(),
          child: AnimatedBuilder(
            animation: _ctrl,
            builder: (_, child) => FadeTransition(
              opacity: _fade,
              child: SlideTransition(
                position:
                    Tween<Offset>(
                      begin: Offset(_slideDir, 0),
                      end: Offset.zero,
                    ).animate(
                      CurvedAnimation(parent: _ctrl, curve: Curves.easeOut),
                    ),
                child: child,
              ),
            ),
            child: widget.navigationShell,
          ),
        ),
      ),
    );
  }
}
