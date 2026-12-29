// إضافة عرض في صفحةٍ واحدة: نقرةٌ على الدواء ثم «نشر العرض».
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:tawrid_app/app/theme/app_theme.dart';
import 'package:tawrid_app/features/wh_offers/wh_create_offer_page.dart';
import 'package:tawrid_app/models/enums.dart';
import 'package:tawrid_app/models/geo_models.dart';
import 'package:tawrid_app/models/sales_offer_models.dart';
import 'package:tawrid_app/models/warehouse_medicine_models.dart';
import 'package:tawrid_app/repositories/geo_repository.dart';
import 'package:tawrid_app/repositories/sales_offer_repository.dart';
import 'package:tawrid_app/repositories/warehouse_medicine_repository.dart';
import 'package:tawrid_app/repositories/warehouse_service_area_repository.dart';
import 'package:tawrid_app/shared/ui/ui.dart';

WarehouseMedicine _med(String name, {double price = 0.62}) =>
    WarehouseMedicine.fromJson({
      'id': name,
      'catalogItemId': null,
      'brandName': name,
      'brandNameArabic': name,
      'genericName': '',
      'strength': 0,
      'dosageForm': DosageForm.values.first.code,
      'manufacturerName': 'الفارابي',
      'pricePharmacist': 0,
      'pricePublic': 0,
      'effectivePrice': price,
      'createdOn': '2026-12-01T00:00:00Z',
    });

class _Medicines implements WarehouseMedicineRepository {
  final all = [for (var i = 1; i <= 60; i++) _med('دواء رقم $i')];

  @override
  Future<List<WarehouseMedicine>> getMine({
    String? search,
    int limit = 50,
    int offset = 0,
  }) async => all
      .where((m) => search == null || m.displayName.contains(search))
      .take(limit)
      .toList();

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _Offers implements SalesOfferRepository {
  Map<Symbol, dynamic>? sent;
  int creates = 0;
  String? published;
  bool failPublish = false;

  @override
  dynamic noSuchMethod(Invocation i) {
    if (i.memberName == #createOffer) {
      creates++;
      sent = i.namedArguments;
      return Future.value(
        SalesOfferDetail.fromJson({
          'id': 'o1',
          'title': i.namedArguments[#title],
          'status': 1,
          'supplyWarehouseId': 'w',
          'warehouseName': 'مستودعي',
          'warehousePhone': '',
          'warehouseCity': '',
          'warehouseGovernorate': '',
          'startsAt': '2026-12-30T00:00:00Z',
          'currency': 'USD',
          'isPublicInRegion': true,
          'createdOn': '2026-12-30T00:00:00Z',
          'targetRegions': <dynamic>[],
          'items': <dynamic>[],
        }),
      );
    }
    if (i.memberName == #publishOffer) {
      if (failPublish) return Future<void>.error(Exception('انقطاع'));
      published = i.positionalArguments.first as String;
      return Future<void>.value();
    }
    return super.noSuchMethod(i);
  }
}

Governorate _gov(String name, List<String> cities) => Governorate(
  id: name,
  name: name,
  cities: [for (final c in cities) City(id: c, name: c)],
);

Future<_Offers> _pump(
  WidgetTester tester, {
  Size size = const Size(1300, 1400),
  _Offers? offers,
  bool noRegions = false,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  final repo = offers ?? _Offers();
  final router = GoRouter(
    initialLocation: '/create',
    routes: [
      GoRoute(
        path: '/',
        builder: (_, _) => const Scaffold(body: Text('القائمة')),
        routes: [
          GoRoute(
            path: 'create',
            builder: (_, _) => const WhCreateOfferPage(),
          ),
        ],
      ),
    ],
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        salesOfferRepositoryProvider.overrideWithValue(repo),
        warehouseMedicineRepositoryProvider.overrideWithValue(_Medicines()),
        governoratesProvider.overrideWith(
          (_) async => [
            _gov('إدلب', ['إدلب', 'سراقب']),
            _gov('حلب', ['حلب', 'منبج']),
          ],
        ),
        myServiceGovernoratesProvider.overrideWith(
          (_) async => noRegions
              ? const <Governorate>[]
              : [
                  _gov('إدلب', ['إدلب', 'سراقب']),
                  _gov('حلب', ['منبج']),
                ],
        ),
      ],
      child: MaterialApp.router(
        theme: AppTheme.light,
        routerConfig: router,
        builder: (_, child) =>
            Directionality(textDirection: TextDirection.rtl, child: child!),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return repo;
}

bool _enabled(WidgetTester tester, String label) =>
    tester.widget<AppButton>(find.widgetWithText(AppButton, label)).onPressed !=
    null;

Finder _field(String label) => find.descendant(
  of: find.ancestor(of: find.text(label), matching: find.byType(Column)).first,
  matching: find.byType(TextField),
);

Future<void> _finish(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(seconds: 5));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('ضغطتان: الدواء ثم النشر، والبقية مملوءة', (tester) async {
    final repo = await _pump(tester);
    expect(_enabled(tester, 'نشر العرض'), isFalse);
    expect(find.text('أضف دواءً واحداً على الأقل'), findsOneWidget);

    await tester.tap(find.text('دواء رقم 1'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('نشر العرض'));
    await _finish(tester);

    expect(repo.published, 'o1');
    expect(find.text('القائمة'), findsOneWidget);
    final sent = repo.sent!;
    expect(sent[#title], 'عرض دواء رقم 1');
    // محافظةٌ مخدومةٌ كلُّها منطقةٌ واحدة، والناقصةُ بمدنها.
    expect((sent[#targetRegions] as List<TargetRegion>).map((r) => r.label), [
      'إدلب',
      'حلب - منبج',
    ]);
    final days = (sent[#expiresAt] as DateTime).difference(
      sent[#startsAt] as DateTime,
    );
    expect(days.inDays, 7);
    // السعرُ بلا تقريب: كان ٠٫٦٢ يُكتب «1».
    final item = (sent[#items] as List<SalesOfferItem>).single;
    expect((item.unitPrice, item.quantity, item.unit), (0.62, 100, 'علبة'));
  });

  testWidgets('البونصُ يُكتب مباشرة، والكميةُ الفارغة مفتوحة', (tester) async {
    final repo = await _pump(tester);
    await tester.tap(find.text('دواء رقم 1'));
    await tester.pumpAndSettle();

    await tester.enterText(_field('بونص: عند شراء'), '١٠');
    await tester.pumpAndSettle();
    expect(_enabled(tester, 'نشر العرض'), isFalse);
    expect(
      find.text('أكمل البونص: كمية الشراء والكمية المجانية معاً'),
      findsOneWidget,
    );
    await tester.enterText(_field('مجاناً'), '2');
    await tester.enterText(_field('الكمية'), '');
    await tester.pumpAndSettle();
    expect(find.text('+ بونص آخر'), findsOneWidget);

    await tester.tap(find.text('حفظ مسودة'));
    await _finish(tester);
    expect(repo.published, isNull);
    final item = (repo.sent![#items] as List<SalesOfferItem>).single;
    expect(item.quantity, 0);
    expect(
      (item.bonusTiers.single.buyQuantity, item.bonusTiers.single.freeQuantity),
      (10, 2),
    );
  });

  testWidgets('البحثُ يصل ما بعد الخمسين، وEnter يُضيف', (tester) async {
    await _pump(tester);
    expect(find.text('دواء رقم 57'), findsNothing);
    final search = find.descendant(
      of: find.byType(AppSearchBar),
      matching: find.byType(TextField),
    );
    await tester.enterText(search, 'رقم 57');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    expect(find.text('أصناف العرض (1)'), findsOneWidget);
    expect(find.byTooltip('إزالة «دواء رقم 57»'), findsOneWidget);
  });

  testWidgets('فشلُ النشر: يبقى مسودةً ولا يُنشأ مرّتين', (tester) async {
    final repo = await _pump(tester, offers: _Offers()..failPublish = true);
    await tester.tap(find.text('دواء رقم 1'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('نشر العرض'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.textContaining('حُفظ العرض كمسودة وتعذّر نشره'), findsWidgets);
    await _finish(tester);
    expect(repo.creates, 1);
    expect(find.text('القائمة'), findsOneWidget);
  });

  testWidgets('بلا مناطق خدمة: يُطلب الاختيار', (tester) async {
    await _pump(tester, noRegions: true);
    await tester.tap(find.text('دواء رقم 1'));
    await tester.pumpAndSettle();
    expect(find.text('اختر المناطق التي يصلها العرض'), findsOneWidget);
    expect(_enabled(tester, 'نشر العرض'), isFalse);
  });

  testWidgets('عرضٌ ثابت بلا تاريخ انتهاء', (tester) async {
    final repo = await _pump(tester);
    await tester.tap(find.text('دواء رقم 1'));
    await tester.tap(find.text('ثابت بلا انتهاء'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('نشر العرض'));
    await _finish(tester);
    expect(repo.sent![#expiresAt], isNull);
  });

  for (final w in <double>[393, 700, 1100]) {
    testWidgets('لا فيض عند ${w.toInt()} بكسل', (tester) async {
      await _pump(tester, size: Size(w, 1600));
      await tester.tap(find.text('دواء رقم 1'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.textContaining('خيارات إضافية'));
      await tester.tap(find.textContaining('خيارات إضافية'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }
}
