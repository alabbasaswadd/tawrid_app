// عدّادات الشارات — الجرس والدردشة والفلاتر — طرازٌ واحد: Cairo ١٠ Regular.
// كانت كلٌّ منها تكتبه بيدها: labelSmall + fontSize + height بقيمٍ متقاربة،
// وواحدةٌ منها بـ TextStyle خام بلا Cairo أصلاً — فالرقم فيها يخرج بخطٍّ
// آخر. الطراز صار واحداً، وهذا ما يحرسه: اللون يختلف باختلاف سطح الشارة،
// وما عداه لا يختلف.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tawrid_app/app/theme/app_theme.dart';
import 'package:tawrid_app/app/theme/app_typography.dart';
import 'package:tawrid_app/features/ph_medicines/widgets/catalog_filter_widgets.dart';
import 'package:tawrid_app/repositories/conversation_repository.dart';
import 'package:tawrid_app/repositories/notification_repository.dart';
import 'package:tawrid_app/shared/widgets/conv_fab.dart';
import 'package:tawrid_app/shared/widgets/notification_bell.dart';

class _FakeUnreadConversations extends PhUnreadConversations {
  @override
  Future<int> build() async => 7;
}

Future<void> _pump(WidgetTester tester, Widget scoped) async {
  await tester.pumpWidget(MaterialApp(
    theme: AppTheme.light,
    home: Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(body: Center(child: scoped)),
    ),
  ));
  await tester.pumpAndSettle();
}

// الطراز هو طراز الشارة أياً كان لونه — فاللون يُؤخذ منه ويُقارَن الباقي.
void _expectBadgeStyle(WidgetTester tester, String count) {
  final style = tester.widget<Text>(find.text(count)).style;
  expect(style, isNotNull, reason: 'عدّاد $count بلا طراز صريح');
  expect(style, AppTypography.badge(style!.color!));
}

void main() {
  testWidgets('شارة الفلاتر', (tester) async {
    await _pump(
      tester,
      ProviderScope(child: FiltersBtn(count: 3, onTap: () {})),
    );
    _expectBadgeStyle(tester, '3');
  });

  testWidgets('شارة الدردشة', (tester) async {
    await _pump(
      tester,
      ProviderScope(
        overrides: [
          phUnreadConversationsProvider
              .overrideWith(_FakeUnreadConversations.new),
        ],
        child: ConvFab(isWarehouse: false, onTap: () {}),
      ),
    );
    _expectBadgeStyle(tester, '7');
  });

  testWidgets('شارة الجرس', (tester) async {
    await _pump(
      tester,
      ProviderScope(
        overrides: [phUnreadCountProvider.overrideWith((ref) async => 5)],
        child: const NotificationBellButton(isWarehouse: false),
      ),
    );
    _expectBadgeStyle(tester, '5');
  });
}
