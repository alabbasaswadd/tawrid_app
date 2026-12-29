// نماذج «إعلانات الصيادلة» — دواءٌ موجود يعرضه صيدلي أو مطلوبٌ يبحث عنه،
// باسمٍ ووصفٍ ووسوم وصورةٍ اختيارية. للصيادلة وحدهم.
//
// التفاوض يجري بتعليقات علنية تحت الإعلان لا بحجزٍ ومحادثة خاصة: السؤال
// الواحد يُجاب مرة واحدة أمام الجميع، ولا يُقفَل الإعلان على أول طالب.

import 'dart:convert';
import 'dart:typed_data';

import 'enums.dart';

/// جهة الإعلان: موجودٌ عند صاحبه، أو مطلوبٌ يبحث عنه.
enum PhListingKind {
  offer('offer', 'موجود'),
  wanted('wanted', 'مطلوب');

  const PhListingKind(this.code, this.label);
  final String code;
  final String label;

  static PhListingKind fromCode(String? code) =>
      code == 'wanted' ? PhListingKind.wanted : PhListingKind.offer;
}

/// قواعد الوسوم — تطابق حدود الخادم (٨ وسوم، ٣٠ حرفاً).
abstract final class PhListingTags {
  static const suggested = [
    'أجنبي',
    'وطني',
    'ألماني',
    'هندي',
    'تركي',
    'فرنسي',
    'سويسري',
    'إيراني',
    'مقطوع',
    'مبرّد',
  ];
  static const maxCount = 8;
  static const maxLength = 30;

  /// يزيل «#» والفراغ الزائد، ويردّ «الماني» إلى «ألماني» المقترحة: وسمان
  /// لمعنىً واحد يشطران نتائج التصفية.
  static String normalize(String raw) {
    final tag = raw.replaceAll('#', ' ').trim().replaceAll(RegExp(r'\s+'), ' ');
    final folded = _fold(tag);
    for (final s in suggested) {
      if (_fold(s) == folded) return s;
    }
    return tag;
  }

  static String _fold(String s) => s
      .replaceAll(RegExp('[أإآ]'), 'ا')
      .replaceAll(RegExp('[\u064B-\u0652]'), '')
      .toLowerCase();

  /// القائمة بعد الإضافة، أو سبب الرفض. الفارغ والمكرّر لا يغيّران شيئاً.
  static (List<String>, String?) add(List<String> tags, String raw) {
    final tag = normalize(raw);
    if (tag.isEmpty || tags.any((t) => _fold(t) == _fold(tag))) {
      return (tags, null);
    }
    if (tag.length > maxLength) {
      return (tags, 'الوسم لا يتجاوز $maxLength حرفاً');
    }
    if (tags.length >= maxCount) {
      return (tags, 'الحدّ الأقصى $maxCount وسوم للإعلان');
    }
    return ([...tags, tag], null);
  }
}

enum PhListingReason {
  slowMoving('slow_moving', 'دواء كاسد'),
  nearExpiry('near_expiry', 'قارب انتهاء الصلاحية'),
  overstocked('overstocked', 'فائض كمية'),
  other('other', 'سبب آخر');

  const PhListingReason(this.code, this.label);
  final String code;
  final String label;

  static PhListingReason fromCode(String? code) => switch (code) {
    'slow_moving' => PhListingReason.slowMoving,
    'near_expiry' => PhListingReason.nearExpiry,
    'overstocked' => PhListingReason.overstocked,
    _ => PhListingReason.other,
  };
}

enum PhListingStatus {
  available('available', 'متاح'),
  booked('booked', 'محجوز'),
  closed('closed', 'مغلق');

  const PhListingStatus(this.code, this.label);
  final String code;
  final String label;

  static PhListingStatus fromCode(String? code) => switch (code) {
    'available' => PhListingStatus.available,
    'booked' => PhListingStatus.booked,
    _ => PhListingStatus.closed,
  };
}

/// إعلان دواء كما يظهر في قائمة التصفح.
class PhListingSummary {
  final String id;
  final String medicineName;
  final String? manufacturer;
  final PhListingKind kind;
  final List<String> tags;
  final bool hasImage;

  /// الصفر في الكمية أو السعر يعني «لم يُذكر».
  final int quantity;
  final double pricePerUnit;

  /// عملة [pricePerUnit] — عملة الصيدلية العارضة، بلا تحويل.
  final String currency;
  final DateTime? expiryDate;
  final PhListingReason reason;
  final String? notes;
  final String governorate;
  final String city;
  final String pharmacyId;
  final String pharmacyName;
  final PhListingStatus status;
  final DateTime createdOn;
  final int pendingBookingsCount;

  /// تاريخ انتهاء الإعلان تلقائياً (3 أيام من الإنشاء إن لم يُحدَّد من الخادم).
  final DateTime listingExpiresAt;

  const PhListingSummary({
    required this.id,
    required this.medicineName,
    this.manufacturer,
    this.kind = PhListingKind.offer,
    this.tags = const [],
    this.hasImage = false,
    this.quantity = 0,
    this.pricePerUnit = 0,
    this.currency = 'SYP',
    this.expiryDate,
    this.reason = PhListingReason.other,
    this.notes,
    required this.governorate,
    required this.city,
    required this.pharmacyId,
    required this.pharmacyName,
    required this.status,
    required this.createdOn,
    this.pendingBookingsCount = 0,
    required this.listingExpiresAt,
  });

  bool get hasQuantity => quantity > 0;
  bool get hasPrice => pricePerUnit > 0;

  /// ما يُعرض وسوماً — وسبب البيع في إعلانات النسخ السابقة واحدٌ منها.
  List<String> get displayTags => [
    if (reason != PhListingReason.other) reason.label,
    ...tags,
  ];

  /// الإعلان منتهي إذا تجاوز تاريخ الانتهاء وما زال بحالة «متاح».
  bool get isListingExpired =>
      status == PhListingStatus.available &&
      listingExpiresAt.isBefore(DateTime.now());

  factory PhListingSummary.fromJson(Map<String, dynamic> j) {
    final createdOn = DateTime.parse(j['createdOn'] as String);
    return PhListingSummary(
      id: j['id'] as String,
      medicineName: j['medicineName'] as String,
      manufacturer: j['manufacturer'] as String?,
      kind: PhListingKind.fromCode(j['kind'] as String?),
      tags: (j['tags'] as List?)?.cast<String>() ?? const [],
      hasImage: j['hasImage'] as bool? ?? false,
      quantity: j['quantity'] as int? ?? 0,
      pricePerUnit: (j['pricePerUnit'] as num?)?.toDouble() ?? 0,
      currency: j['currency'] as String? ?? 'SYP',
      expiryDate: j['expiryDate'] == null
          ? null
          : DateTime.tryParse(j['expiryDate'] as String),
      reason: PhListingReason.fromCode(j['reason'] as String?),
      notes: j['notes'] as String?,
      governorate: j['governorate'] as String? ?? '',
      city: j['city'] as String? ?? '',
      pharmacyId: j['pharmacyId'] as String,
      pharmacyName: j['pharmacyName'] as String,
      status: PhListingStatus.fromCode(j['status'] as String?),
      createdOn: createdOn,
      pendingBookingsCount: j['pendingBookingsCount'] as int? ?? 0,
      listingExpiresAt: j['listingExpiresAt'] != null
          ? DateTime.parse(j['listingExpiresAt'] as String)
          : createdOn.add(const Duration(days: 3)),
    );
  }
}

/// تعليق تحت إعلان — يحمل اسم الصيدلية المعلِّقة ومدينتها، فالتعليق المجهول
/// لا يُبنى عليه قرار بيع.
class PhListingComment {
  final String id;
  final CommentAuthorType authorType;
  final String authorId;
  final String authorName;
  final String authorCity;
  final String authorGovernorate;

  /// معرّف التعليق الأب — إن وُجد فهذا التعليق ردٌّ على غيره.
  final String? parentId;
  final String content;
  final DateTime createdOn;

  const PhListingComment({
    required this.id,
    required this.authorType,
    required this.authorId,
    required this.authorName,
    this.authorCity = '',
    this.authorGovernorate = '',
    this.parentId,
    required this.content,
    required this.createdOn,
  });

  factory PhListingComment.fromJson(Map<String, dynamic> j) {
    // الخادم قد يُرسل الاسم تحت authorName أو pharmacyName — نجرّب كليهما
    // ونرفض الفارغ فلا نعرض فقاعة بلا هوية.
    String resolveName(String key, [String? fallbackKey]) {
      final v = (j[key] as String?)?.trim();
      if (v != null && v.isNotEmpty) return v;
      if (fallbackKey != null) {
        final f = (j[fallbackKey] as String?)?.trim();
        if (f != null && f.isNotEmpty) return f;
      }
      return 'صيدلية';
    }

    return PhListingComment(
      id: j['id'] as String,
      authorType: CommentAuthorType.fromCode(j['authorType'] as int? ?? 1),
      authorId: (j['authorId'] as String?)?.trim() ?? '',
      authorName: resolveName('authorName', 'pharmacyName'),
      authorCity: (j['authorCity'] as String?)?.trim() ?? '',
      authorGovernorate: (j['authorGovernorate'] as String?)?.trim() ?? '',
      parentId: j['parentId'] as String?,
      content: (j['content'] as String?)?.trim() ?? '',
      createdOn: DateTime.parse(j['createdOn'] as String),
    );
  }
}

class CreatePhListingRequest {
  final PhListingKind kind;
  final String medicineName;
  final String description;
  final List<String> tags;

  /// JPEG مصغّر. يُرسل مع الإعلان في طلبٍ واحد: يُحفظان معاً أو لا يُحفظ شيء.
  final Uint8List? image;
  final String? manufacturer;
  final int? quantity;
  final double? pricePerUnit;
  final DateTime? expiryDate;
  final String governorate;
  final String city;

  const CreatePhListingRequest({
    required this.kind,
    required this.medicineName,
    required this.description,
    this.tags = const [],
    this.image,
    this.manufacturer,
    this.quantity,
    this.pricePerUnit,
    this.expiryDate,
    required this.governorate,
    required this.city,
  });

  Map<String, dynamic> toJson() => {
    'kind': kind.code,
    'medicineName': medicineName,
    'notes': description,
    'tags': tags,
    if (image != null) 'image': base64Encode(image!),
    'manufacturer': ?manufacturer,
    'quantity': ?quantity,
    'pricePerUnit': ?pricePerUnit,
    if (expiryDate != null)
      'expiryDate': expiryDate!.toIso8601String().split('T').first,
    'governorate': governorate,
    'city': city,
    'listingExpiresAt': DateTime.now()
        .add(const Duration(days: 3))
        .toIso8601String()
        .split('T')
        .first,
  };
}
