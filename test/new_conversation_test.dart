// المستودع يبدأ محادثة مع أي صيدلية في النظام — والصيدلية لا ترى الزرّ.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:tawrid_app/app/theme/app_theme.dart';
import 'package:tawrid_app/features/conversations/conversations_page.dart';
import 'package:tawrid_app/models/conversation_models.dart';
import 'package:tawrid_app/repositories/conversation_repository.dart';

class _FakeRepo implements ConversationRepository {
  String? openedWith;
  final searches = <(String, int)>[];

  @override
  Future<(List<PharmacyContact>, int)> searchPharmacies({
    String query = '',
    int page = 1,
  }) async {
    searches.add((query, page));
    if (query == 'لا أحد') return (const <PharmacyContact>[], 0);
    // ٤٠ صيدلية على صفحتين.
    final all = [
      for (var i = 1; i <= 40; i++)
        PharmacyContact(
          id: 'new$i',
          name: 'صيدلية رقم $i',
          governorate: 'حلب',
          city: 'منبج',
        ),
    ];
    return (all.skip((page - 1) * 30).take(30).toList(), 40);
  }

  @override
  Future<Conversation> openConversation({required String otherPartyId}) async {
    openedWith = otherPartyId;
    return Conversation(
      id: 'fresh',
      otherPartyId: otherPartyId,
      otherPartyName: 'صيدلية رقم 2',
      otherPartyType: 'pharmacy',
      unreadCount: 0,
      updatedAt: DateTime(2026, 12, 29),
    );
  }

  @override
  Future<List<Conversation>> getConversations() async => const [];

  @override
  Future<int> getUnreadCount() async => 0;

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

Future<void> _pump(
  WidgetTester tester,
  _FakeRepo repo, {
  required bool isWarehouse,
}) async {
  tester.view.physicalSize = const Size(393, 850);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  final router = GoRouter(
    routes: [
      GoRoute(
        path: '/',
        builder: (_, _) => ConversationsPage(isWarehouse: isWarehouse),
      ),
      GoRoute(
        path: '/wh/conversations/:id',
        builder: (_, s) => Text('chat ${s.pathParameters['id']}'),
      ),
    ],
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        whConversationRepositoryProvider.overrideWithValue(repo),
        phConversationRepositoryProvider.overrideWithValue(repo),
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
}

void main() {
  testWidgets('المستودع يختار صيدلية فتُفتح محادثتها', (tester) async {
    final repo = _FakeRepo();
    await _pump(tester, repo, isWarehouse: true);

    await tester.tap(find.text('محادثة جديدة'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('صيدلية رقم 2'));
    await tester.pumpAndSettle();

    expect(repo.openedWith, 'new2');
    expect(find.text('chat fresh'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('الدليل يُكمَل بالتمرير', (tester) async {
    final repo = _FakeRepo();
    await _pump(tester, repo, isWarehouse: true);
    await tester.tap(find.text('محادثة جديدة'));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('صيدلية رقم 40'),
      300,
      scrollable: find.byType(Scrollable).last,
    );
    expect(repo.searches, [('', 1), ('', 2)]);
  });

  testWidgets('الصيدلية لا ترى الزرّ', (tester) async {
    await _pump(tester, _FakeRepo(), isWarehouse: false);
    expect(find.text('محادثة جديدة'), findsNothing);
  });
}
