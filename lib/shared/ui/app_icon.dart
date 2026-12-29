import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

// أيقونات نظام التصميم — SVG مُصدَّرة من Figma (٢٤×٢٤، خط ٢px).
// تُلوَّن ديناميكياً عبر color، وبلون IconTheme الحالي عند إغفاله.
enum AppIcons {
  search('search'),
  scanBarcode('scan_barcode'),
  bell('bell'),
  home('home'),
  tag('tag'),
  clipboardList('clipboard_list'),
  fileText('file_text'),
  user('user'),
  sliders('sliders'),
  gift('gift'),
  plus('plus'),
  chevronBackRtl('chevron_back_rtl'),
  chevronForwardRtl('chevron_forward_rtl'),
  clock('clock'),
  mapPin('map_pin'),
  warehouse('warehouse'),
  package('package'),
  truck('truck'),
  pill('pill'),
  check('check'),
  x('x'),
  alertTriangle('alert_triangle'),
  pencil('pencil'),
  calendar('calendar'),
  eye('eye'),
  chevronDown('chevron_down'),
  chevronUp('chevron_up'),
  shoppingCart('shopping_cart'),
  logOut('log_out'),
  messageSquare('message_square'),
  menu('menu'),
  megaphone('megaphone'),
  bookOpen('book_open'),
  barChart('bar_chart'),
  settings('settings'),
  // طائرةُ الإرسال تشير إلى اليسار — جهة الإرسال في RTL.
  // المرآة في الملف نفسه كما chevron_back_rtl.
  sendRtl('send_rtl'),
  fileUp('file_up'),
  fileDown('file_down'),
  info('info'),

  // ── دفعةٌ ثانية: ما كانت الشاشات تستعيره من Material ──────────────────
  // نفس مجموعة Lucide ونفس المقاس والخط (٢٤×٢٤، ٢px): المجموعة الأولى
  // صُدِّرت من Figma، وهذه أُلحقت بها بالهندسة نفسها لأن الملف لا يحملها.
  trash('trash'),
  lock('lock'),
  phone('phone'),
  mail('mail'),
  refreshCw('refresh_cw'),
  moreVertical('more_vertical'),
  eyeOff('eye_off'),
  users('users'),
  userPlus('user_plus'),
  link('link'),
  // سهم الردّ يشير إلى اليمين — جهة الرجوع في RTL، كما chevronBackRtl.
  replyRtl('reply_rtl'),
  wifiOff('wifi_off'),
  cloudOff('cloud_off'),
  banknote('banknote'),
  zap('zap'),
  switchCamera('switch_camera'),
  arrowLeftRight('arrow_left_right'),
  inbox('inbox'),
  checkCheck('check_check'),
  arrowUpDown('arrow_up_down'),
  building('building'),
  badgeCheck('badge_check'),
  image('image');

  const AppIcons(this._name);
  final String _name;

  String get asset => 'assets/icons/$_name.svg';
}

class AppIcon extends StatelessWidget {
  const AppIcon(this.icon, {this.size, this.color, super.key});

  final AppIcons icon;

  /// المقاس. يُغفَل فيُؤخَذ من [IconTheme] المحيط كما يفعل [Icon] — وهذا
  /// هو المقصود داخل الأزرار: TextButton.icon يفرض ١٨ و IconButton ٢٤،
  /// ومقاسٌ صلبٌ هنا كان يتجاهلهما فتكبر الأيقونة عن إطارها بلا أن يشكو
  /// المحلّل. و٢٤ آخرُ ملاذ لا أوّل خيار.
  final double? size;

  final Color? color;

  @override
  Widget build(BuildContext context) {
    final iconTheme = IconTheme.of(context);
    final effective = color ?? iconTheme.color;
    final effectiveSize = size ?? iconTheme.size ?? 24;
    return SvgPicture.asset(
      icon.asset,
      width: effectiveSize,
      height: effectiveSize,
      colorFilter: effective != null
          ? ColorFilter.mode(effective, BlendMode.srcIn)
          : null,
    );
  }
}
