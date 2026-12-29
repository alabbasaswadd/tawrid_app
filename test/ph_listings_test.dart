// بطاقة الإعلان الجديدة، وصفحة التفاصيل بالتعليقات بدل الحجز.
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tawrid_app/app/theme/app_theme.dart';
import 'package:tawrid_app/core/session/pharmacy_session.dart';
import 'package:tawrid_app/core/session/session_state.dart';
import 'package:image/image.dart' as img;
import 'package:tawrid_app/features/ph_listings/ph_create_listing_page.dart';
import 'package:tawrid_app/features/ph_listings/ph_listing_detail_page.dart';
import 'package:tawrid_app/features/ph_listings/ph_listings_browse_page.dart';
import 'package:tawrid_app/features/ph_listings/widgets/ph_listing_card.dart';
import 'package:tawrid_app/features/ph_listings/widgets/ph_listing_form_fields.dart';
import 'package:tawrid_app/models/enums.dart';
import 'package:tawrid_app/models/pharmacy_auth_models.dart';
import 'package:tawrid_app/models/ph_listing_models.dart';
import 'package:tawrid_app/repositories/ph_listing_repository.dart';
import 'package:tawrid_app/repositories/pharmacy_profile_repository.dart';
import 'package:tawrid_app/shared/ui/ui.dart';

final _listing = PhListingSummary(
  id: 'L1',
  medicineName: 'أموكسيسيلين ٥٠٠ ملغ',
  manufacturer: 'الفارابي',
  quantity: 20,
  pricePerUnit: 12500,
  expiryDate: DateTime(2027, 3, 1),
  reason: PhListingReason.nearExpiry,
  notes: 'الكمية كاملة فقط',
  governorate: 'إدلب',
  city: 'إدلب',
  pharmacyId: 'OWNER',
  pharmacyName: 'صيدلية العباس',
  status: PhListingStatus.available,
  createdOn: DateTime.now().subtract(const Duration(hours: 3)),
  listingExpiresAt: DateTime.now().add(const Duration(days: 2)),
);

/// إعلان مطلوب بأقلّ ما يُقبل: اسمٌ ووصفٌ ووسوم — لا سعر ولا كمية.
final _wanted = PhListingSummary(
  id: 'L2',
  kind: PhListingKind.wanted,
  medicineName: 'كونكور ٥ ملغ',
  notes: 'أحتاج علبتين لمريضٍ مزمن',
  tags: const ['ألماني', 'حليب أطفال'],
  governorate: 'حلب',
  city: 'حلب',
  pharmacyId: 'OTHER',
  pharmacyName: 'صيدلية الشفاء',
  status: PhListingStatus.available,
  createdOn: DateTime.now().subtract(const Duration(hours: 1)),
  listingExpiresAt: DateTime.now().add(const Duration(days: 2)),
);

const _me = PharmacyMe(
  tenantId: 'ME',
  pharmacyName: 'صيدلية الأمل',
  email: '',
  phone: '',
  governorate: 'حلب',
  city: 'حلب',
  address: '',
);

PhListingComment _c(String id, String who, String whoId, String body) =>
    PhListingComment(
      id: id,
      authorType: CommentAuthorType.pharmacy,
      authorId: whoId,
      authorName: who,
      content: body,
      createdOn: DateTime.now().subtract(const Duration(minutes: 20)),
    );

class _FakeRepo implements PhListingRepository {
  List<PhListingComment> comments = [
    _c('c1', 'صيدلية النور', 'VIEWER2', 'هل السعر قابل للتفاوض؟'),
    _c('c2', 'صيدلية العباس', 'OWNER', 'نعم للكمية كاملة.'),
  ];
  String? lastPosted;
  CreatePhListingRequest? created;
  final queries = <(PhListingKind?, String?)>[];

  @override
  Future<List<PhListingSummary>> getListings({
    String? governorate,
    String? city,
    PhListingKind? kind,
    String? tag,
    String? search,
    int limit = 30,
    int offset = 0,
  }) async {
    queries.add((kind, tag));
    return [
      for (final l in [_listing, _wanted])
        if ((kind == null || l.kind == kind) &&
            (tag == null || l.tags.contains(tag)))
          l,
    ];
  }

  @override
  Future<List<PhListingSummary>> getMyListings() async => const [];

  @override
  Future<PhListingSummary> createListing(CreatePhListingRequest req) async {
    created = req;
    return _wanted;
  }

  @override
  Future<PhListingSummary> getListing(String id) async => _listing;

  @override
  Future<List<PhListingComment>> getComments(String listingId) async =>
      comments;

  @override
  Future<PhListingComment> addComment(
    String listingId,
    String content, {
    String? parentId,
  }) async {
    lastPosted = content;
    return _c('c3', 'صيدلية الأمل', 'ME', content);
  }

  @override
  Future<void> deleteComment(String listingId, String commentId) async {}

  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _Session extends PharmacySessionNotifier {
  _Session(this.tenant);
  final String tenant;
  @override
  Future<SessionState> build() async =>
      SessionAuthenticated(token: 't', tenantId: tenant);
}

Widget _app(Widget home, String tenant, _FakeRepo repo) => ProviderScope(
  overrides: [
    phListingRepositoryProvider.overrideWithValue(repo),
    pharmacyMeProvider.overrideWith((_) async => _me),
    pharmacySessionProvider.overrideWith(() => _Session(tenant)),
  ],
  child: MaterialApp(
    theme: AppTheme.light,
    locale: const Locale('ar'),
    home: Directionality(textDirection: TextDirection.rtl, child: home),
  ),
);

void main() {
  testWidgets('بطاقة الإعلان: السعر بارز والإجمالي محسوب', (tester) async {
    tester.view.physicalSize = const Size(393, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(20),
              child: PhListingCard(listing: _listing, onTap: () {}),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('سعر الوحدة'), findsOneWidget);
    expect(find.text('12,500 ل.س'), findsOneWidget);
    expect(find.text('20 وحدة'), findsOneWidget);
    expect(find.text('الإجمالي 250,000 ل.س'), findsOneWidget);
    expect(find.text('صيدلية العباس'), findsOneWidget);
    expect(find.text('إدلب، إدلب'), findsOneWidget);
    // لا أثر للحجز.
    expect(find.textContaining('حجز'), findsNothing);
    expect(find.text('التفاصيل والتعليقات'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('التفاصيل: التعليقات باسم الصيدلية + النشر', (tester) async {
    tester.view.physicalSize = const Size(393, 2200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final repo = _FakeRepo();
    await tester.pumpWidget(
      _app(const PhListingDetailPage(listingId: 'L1'), 'ME', repo),
    );
    await tester.pumpAndSettle();

    // قسم التعليقات بعددها، وأسماء الصيدليات ظاهرة.
    expect(find.text('التعليقات (2)'), findsOneWidget);
    expect(find.text('صيدلية النور'), findsOneWidget);
    expect(find.text('هل السعر قابل للتفاوض؟'), findsOneWidget);
    expect(find.text('نعم للكمية كاملة.'), findsOneWidget);
    // تعليق صاحب الإعلان مُميَّز.
    expect(find.text('صاحب الإعلان'), findsOneWidget);

    // لا حجز ولا محادثة.
    expect(find.textContaining('احجز'), findsNothing);
    expect(find.textContaining('طلبات الحجز'), findsNothing);

    // انشر تعليقاً.
    await tester.enterText(find.byType(TextField), 'هل تقبل نصف الكمية؟');
    await tester.pumpAndSettle();
    await tester.tap(find.text('نشر التعليق'));
    await tester.pumpAndSettle();

    expect(repo.lastPosted, 'هل تقبل نصف الكمية؟');
    expect(find.text('التعليقات (3)'), findsOneWidget);
    expect(find.text('صيدلية الأمل (أنت)'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  void tall(WidgetTester tester, [double height = 2600]) {
    tester.view.physicalSize = Size(393, height);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
  }

  testWidgets('بطاقة «مطلوب» بلا سعر: لا شريط صفقة، والوسوم ظاهرة', (
    tester,
  ) async {
    tall(tester, 900);
    await tester.pumpWidget(
      _app(
        Scaffold(
          body: PhListingCard(listing: _wanted, onTap: () {}),
        ),
        'ME',
        _FakeRepo(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('مطلوب'), findsOneWidget);
    expect(find.text('أحتاج علبتين لمريضٍ مزمن'), findsOneWidget);
    expect(find.text('#ألماني'), findsOneWidget);
    expect(find.text('سعر الوحدة'), findsNothing);
    expect(find.textContaining('وحدة'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('التصفّح: المفتاح يصفّي بالنوع والشريحة بالوسم', (tester) async {
    tall(tester);
    final repo = _FakeRepo();
    await tester.pumpWidget(_app(const PhListingsBrowsePage(), 'ME', repo));
    await tester.pumpAndSettle();
    expect(find.byType(PhListingCard), findsNWidgets(2));
    await tester.tap(
      find.descendant(
        of: find.byType(AppSegmentedToggle),
        matching: find.text('مطلوب'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('كل الوسوم'));
    await tester.pumpAndSettle();
    // وسمٌ كتبه معلِن يظهر في القائمة مع المقترحة.
    expect(find.widgetWithText(CityRow, 'حليب أطفال'), findsOneWidget);
    await tester.tap(find.widgetWithText(CityRow, 'ألماني'));
    await tester.pumpAndSettle();
    expect(find.byType(CityRow), findsNothing);

    expect(repo.queries.last, (PhListingKind.wanted, 'ألماني'));
    expect(find.text('كونكور ٥ ملغ'), findsOneWidget);
    expect(find.text(_listing.medicineName), findsNothing);
  });

  testWidgets('النشر: اسمٌ ووصفٌ يكفيان، والوسم المكتوب لا يضيع', (
    tester,
  ) async {
    tall(tester);
    final repo = _FakeRepo();
    await tester.pumpWidget(_app(const PhCreateListingPage(), 'ME', repo));
    await tester.pumpAndSettle();

    await tester.tap(find.text('مطلوب'));
    await tester.pumpAndSettle();
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'دواء خارج الكتالوج');

    // بلا وصف: لا يُنشر.
    await tester.tap(find.text('نشر الإعلان'));
    await tester.pumpAndSettle();
    expect(repo.created, isNull);
    expect(find.text('اكتب وصفاً مختصراً'), findsOneWidget);

    await tester.enterText(fields.at(1), 'علبتان');
    await tester.tap(find.text('اختر من القائمة أو أضف وسماً'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(CityRow, 'هندي'));
    final tagInput = find.widgetWithText(TextFormField, 'اكتب وسماً آخر…');
    await tester.enterText(tagInput, 'حليب أطفال');
    await tester.tap(find.text('إضافة'));
    await tester.pumpAndSettle();
    await tester.enterText(tagInput, '#الماني');
    await tester.tap(find.text('تم (2)'));
    await tester.pumpAndSettle();
    expect(find.byType(AppFilterChip), findsNWidgets(3));
    await tester.tap(find.text('نشر الإعلان'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();

    final req = repo.created!;
    expect(req.kind, PhListingKind.wanted);
    expect(req.medicineName, 'دواء خارج الكتالوج');
    expect(req.tags, ['هندي', 'حليب أطفال', 'ألماني']);
    final json = req.toJson();
    expect(json['notes'], 'علبتان');
    for (final k in ['image', 'quantity', 'pricePerUnit']) {
      expect(json.containsKey(k), isFalse, reason: k);
    }
    expect(tester.takeException(), isNull);
  });

  test('الوسوم: الحدود والتكرار والهمزات', () {
    expect(PhListingTags.normalize(' #الماني '), 'ألماني');
    expect(PhListingTags.add(['ألماني'], 'الماني').$1, ['ألماني']);
    expect(PhListingTags.add([], 'ا' * 31).$2, isNotNull);
    expect(
      PhListingTags.add([for (var i = 0; i < 8; i++) 'و$i'], 'تاسع').$2,
      isNotNull,
    );
  });

  test('الصورة تُصغَّر وتُجرَّد من EXIF، وغير الصورة تُرفض', () {
    final big = img.Image(width: 3000, height: 1500);
    big.exif.imageIfd['Make'] = 'Camera';
    final out = compressListingPhoto(img.encodeJpg(big))!;
    final back = img.decodeJpg(out)!;
    expect((back.width, back.height), (1280, 640));
    expect(back.exif.imageIfd.containsKey(0x010F), isFalse);
    expect(compressListingPhoto(utf8.encode('ليست صورة')), isNull);
    expect(out, isA<Uint8List>());
  });

  test('إعلان من خادمٍ أقدم بلا الحقول الجديدة يُقرأ', () {
    final l = PhListingSummary.fromJson({
      'id': '1',
      'medicineName': 'x',
      'quantity': 0,
      'pricePerUnit': 0,
      'reason': 'other',
      'pharmacyId': 'p',
      'pharmacyName': 'n',
      'status': 'available',
      'createdOn': '2026-12-01T00:00:00Z',
    });
    expect(l.kind, PhListingKind.offer);
    expect(l.tags, isEmpty);
    expect(l.hasImage || l.hasPrice || l.hasQuantity, isFalse);
  });
}
