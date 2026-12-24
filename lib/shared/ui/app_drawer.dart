import 'package:flutter/material.dart';
import 'package:tawrid_app/app/theme/app_spacing.dart';
import 'package:tawrid_app/app/theme/app_tokens_ext.dart';
import 'package:tawrid_app/app/theme/tokens.dart';

import 'app_icon.dart';

// درج التنقّل الجانبي — بديل شريط التبويبات السفلي. في RTL ينزلق من اليمين
// (جهة بداية القراءة) لأن Scaffold.drawer يتبع اتجاه النص.
//
// المكوّن «أخرس»: لا يعرف المسارات ولا الجلسة. القشرة (PhShell/WhShell) هي
// من تبني الأقسام وتمرّر ما تختاره، فيبقى الدرج واحداً للجهتين.

/// سطر واحد في الدرج.
class AppDrawerItem {
  const AppDrawerItem({
    required this.icon,
    required this.label,
    required this.onTap,
    this.selected = false,
    this.showBadge = false,
    this.tone = AppDrawerItemTone.normal,
  });

  final AppIcons icon;
  final String label;
  final VoidCallback onTap;

  /// الوجهة الحالية — تُبرَز بحبّة لونية وشريط في بداية القراءة.
  final bool selected;

  /// نقطة حمراء فوق الأيقونة (رسائل غير مقروءة مثلاً).
  final bool showBadge;

  final AppDrawerItemTone tone;
}

/// نبرة السطر: عادي أو تحذيري (تسجيل الخروج).
enum AppDrawerItemTone { normal, danger }

/// مجموعة أسطر تحت عنوان صغير. العنوان اختياري — مجموعة التنقّل الرئيسية
/// تستغني عنه.
class AppDrawerSection {
  const AppDrawerSection({required this.items, this.label});

  final String? label;
  final List<AppDrawerItem> items;
}

class AppDrawer extends StatelessWidget {
  const AppDrawer({
    required this.title,
    required this.sections,
    this.subtitle,
    this.avatarIcon = AppIcons.user,
    this.onHeaderTap,
    this.preferences,
    this.footer,
    super.key,
  });

  /// اسم الجهة — الصيدلية أو المستودع.
  final String title;

  /// سطر سياق خافت تحته (المدينة، الهاتف…).
  final String? subtitle;

  final AppIcons avatarIcon;

  /// يجعل الترويسة مدخلاً إلى الملف الشخصي. تُغفَل حين تكون null.
  final VoidCallback? onHeaderTap;

  final List<AppDrawerSection> sections;

  /// تفضيلٌ يُضبَط هنا ولا يُفتَح له شاشة (مبدّل المظهر) — تحت عنوان
  /// «المظهر» في كتلة الذيل. يُمرَّر من القشرة لا يُبنى هنا: الدرج لا
  /// يعرف Riverpod.
  final Widget? preferences;

  /// أسطر الذيل (تسجيل الخروج) — تحت فاصل، خارج القائمة المتمرّرة.
  final List<AppDrawerItem>? footer;

  @override
  Widget build(BuildContext context) {
    final cs = context.colors;
    final width = MediaQuery.sizeOf(context).width;

    return Drawer(
      backgroundColor: cs.surface,
      // زاويةٌ واحدة في نهاية القراءة، ومقدارها ١٢ لا ٢٤: الحافّة بطول
      // الشاشة، فالانحناء الكبير عليها يُقرأ لعباً لا تفصيلاً.
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadiusDirectional.horizontal(
          end: Radius.circular(AppRadius.md),
        ),
      ),
      width: width * 0.82 > 304 ? 304 : width * 0.82,
      child: Column(
        children: [
          _Header(
            title: title,
            subtitle: subtitle,
            avatarIcon: avatarIcon,
            onTap: onHeaderTap,
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
              children: [
                for (var i = 0; i < sections.length; i++) ...[
                  if (sections[i].label != null)
                    _SectionLabel(sections[i].label!),
                  for (final item in sections[i].items) _Row(item: item),
                  if (i != sections.length - 1)
                    const SizedBox(height: AppSpacing.md),
                ],
              ],
            ),
          ),
          if (preferences != null || (footer != null && footer!.isNotEmpty))
            Divider(height: 1, color: cs.outline),
          if (preferences != null) ...[
            // Align: العمود هنا يوسّط أبناءه (تذييل العلامة في أسفله
            // موسَّطٌ عمداً)، وعنوانُ القسم يبدأ من بداية القراءة كنظائره
            // داخل القائمة.
            const Align(
              alignment: AlignmentDirectional.centerStart,
              child: _SectionLabel('المظهر'),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.md,
                0,
                AppSpacing.md,
                AppSpacing.xs,
              ),
              child: preferences,
            ),
          ],
          if (footer != null && footer!.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.sm),
            for (final item in footer!) _Row(item: item),
            const SizedBox(height: AppSpacing.sm),
          ],
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.sm),
              child: Text(
                'توريد — منصة التوريد الدوائي',
                style: context.text.labelSmall?.copyWith(
                  color: context.tokens.hint,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ترويسة الدرج — تدرّج بلون العلامة يحمل هوية الجهة، فيُعرف صاحب الحساب
// قبل قراءة أي سطر.
class _Header extends StatelessWidget {
  const _Header({
    required this.title,
    required this.subtitle,
    required this.avatarIcon,
    this.onTap,
  });

  final String title;
  final String? subtitle;
  final AppIcons avatarIcon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;

    return Container(
      width: double.infinity,
      // لونٌ مصمت لا تدرّج: التدرّج على مساحةٍ صغيرة يُقرأ أثراً بصرياً
      // زائداً، والهويّة يحملها اللون نفسه لا انتقالُه.
      // headerSurface لا primary: هذا الرأس والشريط العلوي للرئيسية سطحٌ
      // واحد في عين المستخدم — يُفتح الدرج فوق الشريط فيتجاوران. و primary
      // يصير في الوضع الداكن تيلاً فاتحاً فينفصلان.
      decoration: BoxDecoration(
        color: t.headerSurface,
        border: Border(bottom: BorderSide(color: t.brandDeep)),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          child: SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.lg,
                vertical: AppSpacing.lg,
              ),
              child: Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: t.onHeaderFill,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: t.onHeaderOutline,
                      ),
                    ),
                    child: Center(
                      child: AppIcon(avatarIcon, size: 20, color: t.onHeader),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          title,
                          style: context.text.titleMedium?.copyWith(
                            color: t.onHeader,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        if (subtitle != null && subtitle!.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            subtitle!,
                            style: context.text.bodySmall?.copyWith(
                              color: t.onHeaderMuted,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (onTap != null) ...[
                    const SizedBox(width: AppSpacing.xs),
                    AppIcon(
                      AppIcons.chevronForwardRtl,
                      size: 18,
                      color: t.onHeaderMuted,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(
      AppSpacing.x2l,
      AppSpacing.md,
      AppSpacing.x2l,
      AppSpacing.xs,
    ),
    child: Text(
      text,
      style: context.text.labelMedium?.copyWith(
        color: context.tokens.hint,
        letterSpacing: 0.5,
      ),
    ),
  );
}

// السطر: حبّة مدوّرة حين يكون وجهةَ الشاشة الحالية، وشريط في بداية القراءة
// يسبق الأيقونة — فالحالة النشطة تُقرأ باللون والشكل معاً لا باللون وحده.
class _Row extends StatelessWidget {
  const _Row({required this.item});

  final AppDrawerItem item;

  @override
  Widget build(BuildContext context) {
    final cs = context.colors;
    final t = context.tokens;

    final danger = item.tone == AppDrawerItemTone.danger;
    final fg = danger
        ? cs.error
        : item.selected
        ? cs.primary
        : cs.onSurface;

    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: 2,
      ),
      child: Material(
        // السطح الأخفت: الحبّة علامةُ موضعٍ لا شارةُ تنبيه، ومعها الشريط
        // في بداية القراءة يكفيان للدلالة بلا أن يصرخا.
        color: item.selected ? t.brandSurfaceSubtle : Colors.transparent,
        borderRadius: BorderRadius.circular(AppRadius.sm),
        child: InkWell(
          borderRadius: BorderRadius.circular(AppRadius.sm),
          onTap: item.onTap,
          child: SizedBox(
            height: 48,
            child: Row(
              children: [
                const SizedBox(width: AppSpacing.sm),
                AnimatedContainer(
                  duration: AppMotion.fast,
                  width: 3,
                  height: item.selected ? 22 : 0,
                  decoration: BoxDecoration(
                    color: cs.primary,
                    borderRadius: BorderRadius.circular(AppRadius.full),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    AppIcon(item.icon, size: 20, color: fg),
                    if (item.showBadge)
                      PositionedDirectional(
                        end: -2,
                        top: -2,
                        child: Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: t.danger,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: item.selected
                                  ? t.brandSurfaceSubtle
                                  : cs.surface,
                              width: 1.5,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Text(
                    item.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: item.selected
                        ? context.text.titleSmall?.copyWith(color: fg)
                        : context.text.bodyMedium?.copyWith(color: fg),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ── فتح الدرج من داخل التبويبات ──────────────────────────────────────────
// كل تبويب يبني Scaffold خاصاً به، فـ Scaffold.of يرى الداخليّ لا قشرةَ
// الدرج. هذا النطاق يمرّر مفتاح الفتح إلى أي عمق في الشجرة.
class AppDrawerScope extends InheritedWidget {
  const AppDrawerScope({
    required this.openDrawer,
    required super.child,
    super.key,
  });

  final VoidCallback openDrawer;

  static AppDrawerScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppDrawerScope>();

  /// يفتح الدرج إن كانت الشاشة داخل قشرة تحمله، ولا يفعل شيئاً خارجها.
  static void open(BuildContext context) => maybeOf(context)?.openDrawer();

  /// هل هذه الشاشة داخل قشرةٍ ذات درج؟ — لإظهار زرّ القائمة أو إخفائه.
  static bool isAvailable(BuildContext context) => maybeOf(context) != null;

  @override
  bool updateShouldNotify(AppDrawerScope old) => openDrawer != old.openDrawer;
}

// زرّ فتح الدرج — نفس الزرّ الدائري ٤٠×٤٠ في الأشرطة العلوية، وأيقونته
// الهامبرغر المعتاد: لا شيء يُعلّم المستخدمَ معناه، فهو يعرفه سلفاً. يختفي
// تلقائياً خارج القشرة (شاشةٌ مدفوعة فوقها) فلا يترك خانةً معطّلة.
class DrawerMenuButton extends StatelessWidget {
  const DrawerMenuButton({
    this.bordered = false,
    this.onBrand = false,
    super.key,
  });

  /// حدّ رمادي رفيع — حين يقع الزرّ على خلفية الصفحة لا على سطح.
  final bool bordered;

  /// الزرّ على الشريط العلوي الأخضر — دائرةٌ شفّافة بحدٍّ أبيض خافت.
  final bool onBrand;

  @override
  Widget build(BuildContext context) {
    if (!AppDrawerScope.isAvailable(context)) return const SizedBox.shrink();
    final cs = context.colors;
    final tk = context.tokens;

    return Tooltip(
      message: 'القائمة',
      child: Material(
        color: onBrand ? tk.onHeaderFill : cs.surface,
        shape: onBrand
            ? CircleBorder(side: BorderSide(color: tk.onHeaderOutline))
            : bordered
                ? CircleBorder(side: BorderSide(color: cs.outline))
                : const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: () => AppDrawerScope.open(context),
          child: SizedBox(
            width: AppSizes.iconButton,
            height: AppSizes.iconButton,
            child: Center(
              child: AppIcon(
                AppIcons.menu,
                size: 20,
                color: onBrand ? tk.onHeader : cs.onSurface,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
