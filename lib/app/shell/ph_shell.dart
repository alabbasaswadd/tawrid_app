import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:tawrid_app/app/feature_flags.dart';
import 'package:tawrid_app/app/router/routes.dart';
import 'package:tawrid_app/app/theme/app_tokens_ext.dart';
import 'package:tawrid_app/core/session/pharmacy_session.dart';
import 'package:tawrid_app/repositories/conversation_repository.dart';
import 'package:tawrid_app/repositories/pharmacy_profile_repository.dart';
import 'package:tawrid_app/shared/ui/ui.dart';
import 'package:tawrid_app/shared/widgets/app_states.dart';

// قشرة الصيدلية — التنقّل كلّه في درج جانبي يُفتح من زرّ القائمة في
// الشريط العلوي أو بالسحب من حافّة اليمين (بداية القراءة في RTL).
class PhShell extends ConsumerStatefulWidget {
  const PhShell({required this.navigationShell, super.key});

  final StatefulNavigationShell navigationShell;

  @override
  ConsumerState<PhShell> createState() => _PhShellState();
}

class _PhShellState extends ConsumerState<PhShell>
    with SingleTickerProviderStateMixin {
  final _scaffoldKey = GlobalKey<ScaffoldState>();

  late final AnimationController _ctrl;
  late final Animation<double> _fade;
  // اتجاه الانزلاق: سالب = من اليسار، موجب = من اليمين (RTL: فهرس أعلى = يسار)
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
        content: const Text('هل تريد تسجيل الخروج من حساب الصيدلية؟'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: context.colors.error),
            onPressed: () async {
              Navigator.pop(ctx);
              await ref.read(pharmacySessionProvider.notifier).clear();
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
        (ref.watch(phUnreadConversationsProvider).value ?? 0) > 0;
    final me = ref.watch(pharmacyMeProvider).value;
    final current = widget.navigationShell.currentIndex;

    return PopScope(
      canPop: current == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && current != 0) _goBranch(0);
      },
      child: Scaffold(
        key: _scaffoldKey,
        drawer: AppDrawer(
          title: me?.pharmacyName ?? 'صيدليتي',
          subtitle: me == null
              ? null
              : [me.areaLabel, me.phone].where((s) => s.isNotEmpty).join(' · '),
          avatarIcon: AppIcons.pill,
          onHeaderTap: () => _push(TRoutes.phProfile),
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
                  label: 'الطلبيات',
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
            // مهمّةٌ واحدة: «أين أجد الدواء وبكم؟» — من البحث عن السعر
            // إلى العرض الجاهز إلى المرجع الدوائي.
            AppDrawerSection(
              label: 'الشراء',
              items: [
                AppDrawerItem(
                  icon: AppIcons.search,
                  label: 'بحث الأسعار',
                  onTap: () => _push(TRoutes.phPriceSearch),
                ),
                AppDrawerItem(
                  icon: AppIcons.warehouse,
                  label: 'كاتالوج المستودعات',
                  onTap: () => _push(TRoutes.phWarehouseCatalog),
                ),
                AppDrawerItem(
                  icon: AppIcons.tag,
                  label: 'العروض',
                  selected: current == 3,
                  onTap: () => _goBranch(3),
                ),
                AppDrawerItem(
                  icon: AppIcons.pill,
                  label: 'كتالوج الأدوية',
                  onTap: () => _push(TRoutes.phMedicineSearch),
                ),
              ],
            ),
            // سوقٌ بين الزملاء لا بين صيدليةٍ ومستودع — مهمّةٌ أخرى
            // بطرفٍ آخر، فلها عنوانها ولو كان تحتها سطرٌ واحد.
            AppDrawerSection(
              label: 'صيدلي إلى صيدلي',
              items: [
                AppDrawerItem(
                  icon: AppIcons.megaphone,
                  label: 'إعلانات الصيادلة',
                  onTap: () => _push(TRoutes.phListings),
                ),
                if (FeatureFlags.tenders)
                  AppDrawerItem(
                    icon: AppIcons.fileText,
                    label: 'طلبات التسعير',
                    onTap: () => _push(TRoutes.phTenders),
                  ),
                if (FeatureFlags.purchaseReports)
                  AppDrawerItem(
                    icon: AppIcons.barChart,
                    label: 'تقرير مشترياتي',
                    onTap: () => _push(TRoutes.phReports),
                  ),
              ],
            ),
            AppDrawerSection(
              label: 'الإعدادات',
              items: [
                AppDrawerItem(
                  icon: AppIcons.bell,
                  label: 'الإشعارات',
                  onTap: () => _push(TRoutes.phNotificationSettings),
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
