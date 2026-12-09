import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tawrid_app/app/theme/app_spacing.dart';
import 'package:tawrid_app/app/theme/app_tokens_ext.dart';
import 'package:tawrid_app/app/theme/tokens.dart';
import 'package:tawrid_app/core/network/api_exception.dart';
import 'package:tawrid_app/core/realtime/inventory_import_hub.dart';
import 'package:tawrid_app/models/ai_import_models.dart';
import 'package:tawrid_app/models/sales_offer_models.dart';
import 'package:tawrid_app/repositories/inventory_import_repository.dart';
import 'package:tawrid_app/repositories/warehouse_profile_repository.dart';
import 'package:tawrid_app/repositories/warehouse_service_area_repository.dart';
import 'package:tawrid_app/shared/ui/ui.dart';
import 'package:tawrid_app/shared/utils/money.dart';
import 'package:tawrid_app/shared/utils/relative_time.dart';
import 'package:tawrid_app/shared/widgets/app_states.dart';

// استيراد المخزون بالوكيل — نسخة الموبايل.
//
// ثلاث خطوات في شاشةٍ واحدة لا ثلاث شاشات: **اختر** ملفاً، **انتظر**
// الوكيل وهو يقرؤه، ثم **راجع وأضف**. والخطوة الحالية وحدها هي ما يُعرض،
// فلا يُطلب من صاحب المستودع أن يفهم المسار قبل أن يسلكه.
//
// ما لا تفعله هذه الشاشة عمداً — وهو في نسخة سطح المكتب: تصحيح خريطة
// الأعمدة، واختيار بديلٍ من الكتالوج لكل صفّ، وإنشاء العروض بعد التطبيق.
// تلك ثلاث شاشاتٍ من جداول عريضة لا تُقرأ على هاتف، ومن احتاجها فمكانه
// الحاسوب. والنواة واحدة: نفس المهمّة على الخادم، فما يبدأ هنا يُكمَل
// هناك ولا يضيع.
/// خطوات الاستيراد كما يراها صاحب المستودع.
///
/// الخطوات ليست تزييناً فوق الشاشة القديمة: الملف يحمل قرارين مختلفين
/// — ماذا أبيع وبأي شروط (العروض)، وماذا يدخل مخزوني (الأصناف) —
/// وكانا مدموجين في شاشةٍ واحدة تنتهي بزرٍّ واحد. فمن ضغطه لم يكن
/// يعرف أنه ينشر عروضاً، ومن أراد العروض وحدها لم يجد لها مدخلاً.
///
/// والعروض قبل الأصناف لأنها القرار التجاري: ما يراه الصيدلي ويطلب
/// منه. والأصناف بعدها تفصيلٌ في مخزونٍ لا يراه أحدٌ سواه.
enum _Step {
  /// ارفع الملف، واتركه يُقرأ.
  file,

  /// العروض المستخرَجة — شركةً شركة.
  offers,

  /// ما تغيّر في «أدويتي».
  items,

  /// ما سيحدث، قبل أن يحدث.
  summary;

  String get label => switch (this) {
    file => 'الملف',
    offers => 'العروض',
    items => 'الأصناف',
    summary => 'المراجعة',
  };
}

class WhImportInventoryPage extends ConsumerStatefulWidget {
  const WhImportInventoryPage({super.key});

  @override
  ConsumerState<WhImportInventoryPage> createState() =>
      _WhImportInventoryPageState();
}

class _WhImportInventoryPageState extends ConsumerState<WhImportInventoryPage> {
  /// مهمة جارية أو جاهزة للمراجعة. null = لا شيء بعد، فتُعرض خطوة الاختيار.
  ImportJob? _job;

  /// تقرير ما كُتب فعلاً — آخر خطوة.
  ImportReport? _report;

  /// الخطوة المعروضة الآن.
  _Step _step = _Step.file;

  /// مجموعات العروض المستخرَجة من الملف، شركةً شركة.
  List<_OfferGroup> _offerGroups = const [];

  /// مناطق نشر العروض — من تغطية المستودع، وإلا من ملفه الشخصي.
  ///
  /// تُحسَب مرّةً عند دخول المراجعة لا عند الإرسال: المستخدم يوافق على
  /// «يُنشَر في إدلب» لا على المجهول.
  List<TargetRegion> _regions = const [];
  bool _regionsLoading = false;
  String? _regionsProblem;

  /// ما اختاره المستخدم منها (باسم الشركة). الكلّ مُفعَّل ابتداءً.
  final _offerOn = <String>{};

  /// نتيجة إنشاء العروض — تُعرض في التقرير.
  ImportOffersResult? _offersResult;

  bool _busy = false;
  String? _busyLabel;
  ApiException? _error;

  /// ما اختاره المستخدم للإضافة — يبدأ بما تغيّر.
  final _selected = <String>{};

  /// يعرض المتغيّر وحده. الكلّ خلف مفتاحٍ لمن أراد التدقيق.
  bool _changedOnly = true;

  /// خبرٌ لا عطل — يُعرض على شاشة البداية بعد إلغاءٍ ناجح، فلا يظنّ
  /// صاحبه أن الشاشة عادت من تلقائها.
  String? _notice;

  /// شبكة أمانٍ لا محرّكٌ أساسي — انظر [_watch].
  Timer? _poll;

  final _subs = <StreamSubscription<dynamic>>[];

  /// آخر تقدّمٍ وصل من القناة. يُدمَج فوق حالة المهمة فيتحرّك الشريط
  /// بلا انتظار ردٍّ من الخادم.
  double? _liveProgress;
  String? _liveActivity;
  int _liveDone = 0;

  /// سجلّ ما جرى على الخادم، الأحدث أوّلاً.
  ///
  /// سطرٌ واحد يتبدّل لا يُشعر بالتقدّم: المستخدم يرى نصّاً يتغيّر ولا
  /// يعرف أخطا الخادم خطوةً أم أعاد الأولى. والسجلّ يُراكم الخطوات
  /// فيصير الانتظار مشهداً يُتابَع.
  final _feed = <String>[];

  /// يُدرج خطوةً جديدة — والمكرّرة المتتالية تُطرح.
  void _pushFeed(String? line) {
    final text = line?.trim() ?? '';
    if (text.isEmpty || (_feed.isNotEmpty && _feed.first == text)) return;
    _feed.insert(0, text);
    // ثلاثون تكفي للمراجعة بالتمرير، وما فوقها ذاكرةٌ بلا قارئ.
    if (_feed.length > 30) _feed.removeLast();
  }

  InventoryImportRepository get _repo =>
      ref.read(inventoryImportRepositoryProvider);

  @override
  void initState() {
    super.initState();
    _listen();
    _resume();
  }

  @override
  void dispose() {
    _poll?.cancel();
    for (final sub in _subs) {
      sub.cancel();
    }
    ref.read(inventoryImportHubProvider).disconnect();
    super.dispose();
  }

  /// يفتح قناة التقدّم ويربط أحداثها.
  ///
  /// **القناة تدفع، والاستطلاع احتياط.** الخادم يبثّ كل خطوة فور
  /// وقوعها، فلا حاجة إلى سؤالٍ كل ثانيتين عن حالةٍ لم تتغيّر. ويبقى
  /// الاستطلاع بإيقاعٍ بطيء تحتها: القناة قد تسقط أو لا تُفتح أصلاً،
  /// وحينها تُكمل الشاشة بالسؤال بدل أن تتجمّد.
  Future<void> _listen() async {
    final hub = ref.read(inventoryImportHubProvider);

    _subs.add(
      hub.progress.listen((e) {
        if (!mounted || e.jobId != _job?.jobId) return;
        setState(() {
          _liveProgress = e.total > 0 ? e.done / e.total : null;
          _liveActivity = e.activity;
          _liveDone = e.done;
          _pushFeed(e.activity);
        });
      }),
    );

    _subs.add(
      hub.ready.listen((jobId) {
        if (!mounted || jobId != _job?.jobId) return;
        _finish(jobId);
      }),
    );

    _subs.add(
      hub.failed.listen((e) {
        if (!mounted || e.jobId != _job?.jobId) return;
        _poll?.cancel();
        _refreshJob(e.jobId);
      }),
    );

    // بعد عودة الاتصال تُقرأ الحالة من الخادم بدل تعويض ما فات.
    _subs.add(
      hub.onReconnected.listen((_) {
        final id = _job?.jobId;
        if (id != null) _refreshJob(id);
      }),
    );

    await hub.connect();
  }

  /// المهمة جاهزة: تُجلب بصفوفها مرّةً واحدة.
  Future<void> _finish(String jobId) async {
    _poll?.cancel();
    try {
      final full = await _repo.get(jobId);
      if (!mounted) return;
      setState(() {
        _job = full;
        _liveProgress = null;
        _liveActivity = null;
      });
      _seedSelection(full);
    } catch (_) {
      // تعذّر الجلب: الاستطلاع يُعيد المحاولة.
      _startPolling();
    }
  }

  /// قراءةٌ واحدة لحالة المهمة — بعد انقطاعٍ أو عطل.
  Future<void> _refreshJob(String jobId) async {
    try {
      final fresh = await _repo.get(jobId, includeRows: false);
      if (!mounted) return;
      if (fresh.status.isRunning) {
        setState(() => _job = fresh);
        return;
      }
      await _finish(jobId);
    } catch (_) {
      // تُترَك للاستطلاع.
    }
  }

  /// مهمةٌ لم تنتهِ من جلسةٍ سابقة: تُستأنف بدل أن يُعاد رفع الملف.
  Future<void> _resume() async {
    setState(() => _busy = true);
    try {
      var job = await _repo.active();
      if (!mounted) return;

      // `/active` يعود بلا صفوف عمداً — فالجاهزة تُجلب كاملةً قبل عرضها،
      // وإلا بدت «مراجعةً» بصفرِ أصناف.
      if (job != null && !job.status.isRunning) {
        job = await _repo.get(job.jobId);
        if (!mounted) return;
        // جاهزةٌ بلا صفوف ليست مهمةً تُستأنف — الشاشة تبدأ من الاختيار.
        if (job.rows.isEmpty) job = null;
      }

      setState(() {
        _job = job;
        _busy = false;
      });
      if (job != null) {
        _seedSelection(job);
        if (job.status.isRunning) _startPolling();
      }
    } catch (_) {
      // غياب مهمةٍ سابقة ليس خطأً يُعرض — الشاشة تبدأ من الاختيار.
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pickAndStart() async {
    final picked = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['xlsx', 'xls', 'csv'],
      withData: true,
    );
    final file = picked?.files.firstOrNull;
    if (file == null) return;

    final bytes = file.bytes;
    if (bytes == null) {
      if (mounted) AppSnackbar.error(context, 'تعذّرت قراءة الملف');
      return;
    }

    setState(() {
      _busy = true;
      _busyLabel = 'يُرفع الملف…';
      _error = null;
      _report = null;
      _notice = null;
      _liveProgress = null;
      _liveActivity = null;
      _liveDone = 0;
      _feed.clear();
    });

    try {
      // المزامنة مع «أدويتي» لا مع النشرة الوطنية: الخادم يقارن كل صفٍّ
      // بمخزون صاحبه (GetOwnedFreeMapAsync) فيعرف المملوك من الجديد
      // ويحمل سعره السابق — وهو سؤال المستودع: «ماذا تبدّل عندي؟».
      //
      // ومطابقةُ الكتالوج هنا ضارّة لا ناقصة: تُخرج مئات الصفوف
      // «تحتاج تأكيداً» (٥٦٧ من ٧٥٧ في ملفٍ حقيقي)، وحلُّها اختيارُ
      // بديلٍ لكل صفّ — شاشةٌ عمداً ليست في نسخة الهاتف. فتبقى معلّقة
      // لا تُضاف ولا تُحَلّ.
      final started = await _repo.start(
        bytes: bytes,
        fileName: file.name,
        skipCatalogMatching: true,
      );
      if (!mounted) return;
      final job = await _repo.get(started.jobId, includeRows: false);
      if (!mounted) return;
      setState(() {
        _job = job;
        _busy = false;
        _busyLabel = null;
      });
      _startPolling();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = ApiException.from(e);
        _busy = false;
        _busyLabel = null;
      });
    }
  }

  /// احتياطُ القناة لا بديلها.
  ///
  /// كان كل ثانيتين وهو المحرّك الوحيد — أي ثلاثون طلباً في الدقيقة على
  /// مهمةٍ قد تطول خمس دقائق. والقناة تدفع كل خطوة فور وقوعها، فلم يبقَ
  /// للاستطلاع إلا أن يلتقط ما يفوتها حين تسقط: خمس عشرة ثانية تكفي،
  /// ويُسكَت أصلاً ما دامت القناة موصولة.
  void _startPolling() {
    _poll?.cancel();
    _poll = Timer.periodic(const Duration(seconds: 15), (_) async {
      final id = _job?.jobId;
      if (id == null) return;
      // القناة حيّة؟ لا سؤال.
      if (ref.read(inventoryImportHubProvider).isConnected) return;
      await _refreshJob(id);
    });
  }

  /// الاختيار الافتراضي: ما حدّده الخادم **ممّا يُعرض**.
  ///
  /// `row.selected` من الخادم أدقّ في ذاته — يستثني ما ضعُفت ثقة الذكاء
  /// الاصطناعي أنه دواء، وتلك معلومةٌ لا تصل إلى الشاشة. لكنّه يُحسَب
  /// على الملف كلّه بينما الشاشة تعرض المتغيّر وحده.
  ///
  /// وتقاطعُهما شرطُ صدق: زرٌّ يقول «أضف ٤٧٨» فوق قائمةٍ فيها صنفٌ
  /// واحد يَعِد بكتابةِ ما لم يره صاحبه — وهو نقضُ القاعدة التي قامت
  /// عليها الشاشة: لا يُكتب في «أدويتي» إلا ما رآه ووافق عليه.
  void _seedSelection(ImportJob job) {
    _selected
      ..clear()
      ..addAll(
        job.rows
            .where((r) => r.selected && r.changesSomething)
            .map((r) => r.id),
      );

    // ── العروض تُستخرَج من الملف كلّه، لا ممّا كُتب في «أدويتي» ─────────
    // كانت تُحسَب بعد التطبيق من الصفوف المطبَّقة وحدها، والمطبَّق
    // افتراضاً هو المتغيّر فقط — فعرضُ شركةٍ بأربعمئة صنف كان يخرج
    // ببندين لأن سعرَيهما وحدهما تبدّلا. والعرض قائمةُ أسعارٍ كاملة لا
    // قائمةُ تغييرات.
    _offerGroups = _OfferGroup.from(job.rows);
    _offerOn
      ..clear()
      ..addAll(_offerGroups.map((g) => g.company));

    if (mounted) {
      setState(() {
        // الملف قُرئ: الخطوة التالية هي قرار العروض.
        if (job.status == ImportStatus.ready && job.rows.isNotEmpty) {
          _step = _Step.offers;
        }
      });
    }
  }

  /// يجلب مناطق النشر — التغطية أولاً، ثم المدينة من الملف الشخصي.
  Future<void> _loadRegions() async {
    if (_regions.isNotEmpty || _regionsLoading) return;
    setState(() {
      _regionsLoading = true;
      _regionsProblem = null;
    });
    try {
      final govs = await ref.read(myServiceGovernoratesProvider.future);
      var regions = [
        for (final g in govs)
          for (final c in g.cities)
            TargetRegion(governorate: g.name, city: c.name),
      ];

      // ولم يحدّد تغطيته بعد: محافظته ومدينته من ملفه الشخصي. والخادم
      // يقبلها — حارسُه يقول «مستودع لم يحدّد مناطقه يخدم الجميع فلا
      // يُقيَّد» — ومنعُ الاستيراد لأن صفحةً أخرى لم تُملأ عقوبةٌ بلا ذنب.
      if (regions.isEmpty) {
        final me = ref.read(warehouseMeProvider).value;
        final gov = me?.governorate.trim() ?? '';
        if (gov.isNotEmpty) {
          final city = me!.city.trim();
          regions = [
            TargetRegion(governorate: gov, city: city.isEmpty ? null : city),
          ];
        }
      }

      if (!mounted) return;
      setState(() {
        _regions = regions;
        _regionsLoading = false;
        _regionsProblem = regions.isEmpty
            ? 'حدّد مناطق تغطيتك أو مدينتك في ملفك — العرض بلا مناطق '
                  'لا يراه أحد'
            : null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _regionsLoading = false;
        _regionsProblem = ApiException.from(e).message;
      });
    }
  }

  /// صفوف الشركات المختارة التي تدخل الكتابة لأجل العروض وحدها.
  ///
  /// بند العرض لا يُبنى إلا من صفٍّ «محدَّد» عند الخادم، والصفّ المملوك
  /// الذي لم يتبدّل سعره ليس في اختيار الأصناف — فكان عرضُ الشركة يخرج
  /// ببنودٍ معدودة. ويُضمّ هنا وهو آمنٌ تماماً: الخادم يَسِمه «متخطّى»
  /// ولا يكتب فيه حرفاً، ويعدّه مع ذلك بنداً صالحاً — والعرض وعدٌ بالسعر
  /// لا بتغييره.
  ///
  /// والمتغيّر الذي رفضه صاحبه لا يدخل: ضمُّه يكتب سعراً رُفض.
  Set<String> _offerOnlyRowIds(ImportJob job) {
    final companies = _offerGroups
        .where((g) => _offerOn.contains(g.company))
        .map((g) => g.company)
        .toSet();
    if (companies.isEmpty) return const {};

    return job.rows
        .where(
          (r) =>
              companies.contains(r.company?.trim() ?? '') &&
              r.matchStatus == ImportMatch.owned &&
              !r.changesSomething &&
              (r.price ?? 0) > 0,
        )
        .map((r) => r.id)
        .toSet();
  }

  /// يوقف المهمة الجارية بعد تأكيد.
  ///
  /// التأكيد ليس تزيّناً: الملف رُفع والتحليل قطع شوطاً، وإلغاؤه بنقرةٍ
  /// واحدة يُضيّع دقائق — لكنّ الإلغاء نفسه آمنٌ بلا تراجع، فلا شيء
  /// كُتب في «أدويتي» قبل خطوة التطبيق.
  Future<void> _cancel() async {
    final id = _job?.jobId;
    if (id == null) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('إلغاء الاستيراد؟'),
        content: const Text(
          'سيتوقّف التحليل ولن يُضاف شيء إلى مخزونك. يمكنك رفع الملف '
          'من جديد في أي وقت.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('متابعة التحليل'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(
              'إلغاء الاستيراد',
              style: TextStyle(color: context.tokens.danger),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    // الاستطلاع يتوقّف قبل النداء: استجابةٌ متأخّرة قد تُعيد الحالة
    // «جارية» بعد الإلغاء فتعود الشاشة إلى التحليل أمام صاحبها.
    _poll?.cancel();
    setState(() {
      _busy = true;
      _busyLabel = 'يوقف الاستيراد…';
    });

    try {
      await _repo.cancel(id);
      if (!mounted) return;
      // عودةٌ إلى شاشة الاختيار لا عرضٌ لمهمةٍ ملغاة: الملغاة لا شيء
      // فيها يُراجَع، وخبرُ الإلغاء يكفي سطراً.
      setState(() {
        _job = null;
        _report = null;
        _busy = false;
        _busyLabel = null;
        _selected.clear();
        _notice = 'أُلغي الاستيراد — لم يُضَف شيء إلى مخزونك';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = ApiException.from(e);
        _busy = false;
        _busyLabel = null;
      });
      // فشل الإلغاء يعني أنها ما زالت تعمل — فيعود الاستطلاع.
      _startPolling();
    }
  }

  /// ينفّذ ما وافق عليه المستخدم: الأصناف أولاً ثم العروض.
  ///
  /// الترتيب ليس اختياراً: الخادم يرفض إنشاء عرضٍ قبل مزامنة المخزون —
  /// «بندٌ على صنفٍ لم يدخل أدويتي وعدٌ بما لا يُسلَّم». فالشاشة تجمع
  /// القرارين في خطواتها ثم تنفّذهما بالترتيب الذي يقبله الخادم، وتبقى
  /// للمستخدم موافقةٌ واحدة.
  ///
  /// وتعذُّر العروض لا يُسقط المزامنة: المخزون كُتب وحُفظ، والتقرير
  /// يعرض ما تعذّر منها باسمه.
  Future<void> _run() async {
    final id = _job?.jobId;
    final job = _job;
    if (id == null || job == null) return;

    final ids = <String>{..._chosenRowIds(job), ..._offerOnlyRowIds(job)};
    if (ids.isEmpty) return;

    setState(() {
      _busy = true;
      _busyLabel = 'يُزامن مخزونك…';
      _error = null;
    });

    try {
      final report = await _repo.apply(id, selectedRowIds: ids.toList());
      if (!mounted) return;
      setState(() {
        _report = report;
        _busyLabel = 'يُنشئ عروضك…';
      });

      final chosen = _offerGroups
          .where((g) => _offerOn.contains(g.company))
          .toList();
      ImportOffersResult? offers;
      if (chosen.isNotEmpty && _regions.isNotEmpty) {
        final now = DateTime.now();
        try {
          offers = await _repo.createOffers(id, [
            for (final g in chosen)
              ImportOfferPlan(
                company: g.company,
                title: g.defaultTitle(now),
                startsAt: now,
                expiresAt: now.add(const Duration(days: 30)),
                isPublicInRegion: true,
                targetRegions: _regions,
              ),
          ]);
        } catch (e) {
          // العروض وحدها تعثّرت — تُقال ولا تُسقط ما كُتب.
          if (mounted) AppSnackbar.error(context, ApiException.from(e).message);
        }
      }

      if (!mounted) return;
      setState(() {
        _offersResult = offers;
        _busy = false;
        _busyLabel = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = ApiException.from(e);
        _busy = false;
        _busyLabel = null;
      });
    }
  }

  /// ما اختاره المستخدم من **المعروض** في خطوة الأصناف.
  ///
  /// الحصر هنا لا في الزرّ: ما اختير ثم خرج من العرض بتبديل المرشّح
  /// لا يُكتب خلسةً.
  Set<String> _chosenRowIds(ImportJob job) {
    final shown = _changedOnly
        ? job.rows.where((r) => r.changesSomething)
        : job.rows;
    return shown
        .where((r) => _selected.contains(r.id))
        .map((r) => r.id)
        .toSet();
  }

  void _reset() {
    _poll?.cancel();
    setState(() {
      _job = null;
      _report = null;
      _error = null;
      _notice = null;
      _selected.clear();
      _offerGroups = const [];
      _offerOn.clear();
      _offersResult = null;
      _step = _Step.file;
      _regions = const [];
      _regionsProblem = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const InnerTopBar(
        title: 'استيراد أدويتك',
        subtitle: 'بالذكاء الاصطناعي',
      ),
      body: Column(
        children: [
          // الشريط يُعرض ما دامت هناك خطواتٌ أمامه — ويختفي عند التقرير،
          // إذ لم يعد ثمّة ما يُتنقَّل إليه.
          if (_report == null && _error == null && _job != null)
            _StepBar(current: _step, onTap: (t) => setState(() => _step = t)),
          Expanded(child: _buildBody()),
        ],
      ),
      bottomNavigationBar: _buildAction(),
    );
  }

  Widget _buildBody() {
    if (_error != null) {
      return ErrorState.of(_error!, onRetry: _reset);
    }
    if (_report != null) {
      return _ReportView(report: _report!, result: _offersResult);
    }

    final job = _job;
    // الملغاة والمطبَّقة سواء: كلتاهما مهمةٌ انتهت، وعرضُ صفوفها
    // «للمراجعة» يَعِد بقرارٍ لم يعد له أثر. الشاشة تبدأ من جديد.
    if (job == null ||
        job.status == ImportStatus.cancelled ||
        job.status == ImportStatus.applied ||
        job.status == ImportStatus.applying) {
      return _PickView(
        busy: _busy,
        label: _busyLabel,
        notice: _notice,
        onPick: _pickAndStart,
      );
    }
    if (job.status.isRunning) {
      return _RunningView(
        job: job,
        liveProgress: _liveProgress,
        liveActivity: _liveActivity,
        liveDone: _liveDone,
        feed: _feed,
      );
    }
    if (job.status == ImportStatus.failed) {
      return UiEmpty(
        appIcon: AppIcons.alertTriangle,
        message: job.failureMessage ?? 'تعذّر تحليل الملف',
        description: 'جرّب ملفاً آخر أو تحقّق من تنسيق الأعمدة.',
      );
    }
    if (job.rows.isEmpty) {
      return const UiEmpty(
        appIcon: AppIcons.fileText,
        message: 'لم يستخرج الذكاء الاصطناعي أي صنف من هذا الملف',
      );
    }

    return switch (_step) {
      // الملف قُرئ والخطوة لم تتقدّم بعد — يقع عند استئناف مهمةٍ سابقة.
      _Step.file || _Step.offers => _OffersStep(
        groups: _offerGroups,
        enabled: _offerOn,
        onToggle: _toggleOffer,
        onToggleAll: _toggleAllOffers,
      ),
      _Step.items => _ReviewView(
        job: job,
        selected: _selected,
        changedOnly: _changedOnly,
        onFilter: (v) => setState(() => _changedOnly = v),
        onToggle: (id) => setState(
          () =>
              _selected.contains(id) ? _selected.remove(id) : _selected.add(id),
        ),
        // يعمل على المعروض لا على الملف كلّه: «تحديد الكل» وأنت ترى
        // خمسةً لا يجوز أن يُعلّم سبعمئة.
        onToggleAll: (all) => setState(() {
          final shown = _changedOnly
              ? job.rows.where((r) => r.changesSomething)
              : job.rows;
          final ids = shown.map((r) => r.id);
          all ? _selected.addAll(ids) : _selected.removeAll(ids);
        }),
      ),
      _Step.summary => _SummaryStep(
        items: _chosenRowIds(job).length,
        offerRows: _offerOnlyRowIds(job).length,
        // ما سيُرسَل فعلاً — به تُعدّ بنود كل عرض. وعددُ صفوف المجموعة
        // أكبر منه دائماً: فيها أصنافٌ ليست عندك ولم تخترها، ولا تصير
        // بنوداً. فعرضُ رقم الملف هنا وعدٌ لا يُوفى.
        sending: {..._chosenRowIds(job), ..._offerOnlyRowIds(job)},
        groups: _offerGroups
            .where((g) => _offerOn.contains(g.company))
            .toList(),
        regions: _regions,
        regionsLoading: _regionsLoading,
        problem: _regionsProblem,
      ),
    };
  }

  void _toggleOffer(String company) => setState(
    () => _offerOn.contains(company)
        ? _offerOn.remove(company)
        : _offerOn.add(company),
  );

  void _toggleAllOffers(bool all) => setState(() {
    _offerOn.clear();
    if (all) _offerOn.addAll(_offerGroups.map((g) => g.company));
  });

  /// ينتقل خطوةً للأمام، ويُحضّر ما تحتاجه التالية.
  void _next() {
    switch (_step) {
      case _Step.file:
      case _Step.offers:
        setState(() => _step = _Step.items);
      case _Step.items:
        setState(() => _step = _Step.summary);
        // المناطق تُجلب الآن لتُعرض في المراجعة — لا عند الإرسال.
        if (_offerOn.isNotEmpty) _loadRegions();
      case _Step.summary:
        _run();
    }
  }

  void _back() => setState(() {
    _step = switch (_step) {
      _Step.summary => _Step.items,
      _Step.items => _Step.offers,
      _ => _Step.file,
    };
  });

  /// شريطٌ سفلي بإجراءٍ واحد — هو ما تفعله الخطوة الحالية.
  Widget? _buildAction() {
    if (_error != null) return null;

    if (_report != null) {
      return _ActionBar(
        child: AppButton(label: 'استيراد ملف آخر', onPressed: _reset),
      );
    }

    final job = _job;
    if (job == null ||
        job.status == ImportStatus.cancelled ||
        job.status == ImportStatus.applied ||
        job.status == ImportStatus.applying) {
      // لا شريط سفلي هنا: منطقة الرفع نفسها هي الزرّ، وزرٌّ ثانٍ
      // بنفس الفعل يسأل المستخدم أيَّهما يضغط.
      return null;
    }

    if (job.status.isRunning) {
      return _ActionBar(
        child: AppButton(
          label: 'إلغاء',
          variant: AppButtonVariant.outline,
          onPressed: _busy ? null : _cancel,
        ),
      );
    }

    if (job.status == ImportStatus.failed) {
      return _ActionBar(
        child: AppButton(label: 'ابدأ من جديد', onPressed: _reset),
      );
    }

    // ملفٌ لم يُستخرج منه شيء: الزرّ المعطَّل يترك المستخدم عالقاً،
    // والمخرج هو ملفٌ آخر.
    if (job.rows.isEmpty) {
      return _ActionBar(
        child: AppButton(label: 'اختر ملفاً آخر', onPressed: _reset),
      );
    }

    final items = _chosenRowIds(job).length;
    final offers = _offerOn.length;

    // ── نصّ الزرّ يقول الخطوة التالية باسمها ──────────────────────────
    // «التالي» وحدها تُخفي ما ينتظر، و«أضف ٤٧٨» كانت تَعِد بالكتابة في
    // خطوةٍ لا تكتب. فكلٌّ يُسمّى بما يفعل.
    final (label, enabled) = switch (_step) {
      _Step.file || _Step.offers => (
        offers == 0 ? 'بلا عروض — تابع إلى الأصناف' : 'التالي · الأصناف',
        true,
      ),
      _Step.items => (
        items == 0 && offers == 0
            ? 'اختر أصنافاً أو عروضاً'
            : 'التالي · المراجعة',
        items > 0 || offers > 0,
      ),
      _Step.summary => (
        _regionsLoading ? 'لحظة…' : 'ابدأ المزامنة',
        !_regionsLoading && (items > 0 || _offerOn.isNotEmpty),
      ),
    };

    return _ActionBar(
      child: Row(
        children: [
          Expanded(
            child: AppButton(
              // الخطوة الأولى لا رجوع فيها — مخرجُها إلغاء المهمة.
              label: _step == _Step.offers || _step == _Step.file
                  ? 'إلغاء'
                  : 'السابق',
              variant: AppButtonVariant.outline,
              onPressed: _busy
                  ? null
                  : (_step == _Step.offers || _step == _Step.file
                        ? _cancel
                        : _back),
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            flex: 2,
            child: AppButton(
              label: label,
              onPressed: enabled && !_busy ? _next : null,
              loading: _busy,
            ),
          ),
        ],
      ),
    );
  }
}

// ── شريط الخطوات ────────────────────────────────────────────────────────
//
// أربع نقاطٍ موصولة لا أربع بطاقات: الشريط يقول «أين أنا وكم بقي» في
// سطرٍ واحد، والهاتف لا يحتمل أكثر. والمنجَز يُعلَّم بصحٍّ لا برقمه —
// فيُقرأ التقدّم بلمحة.
class _StepBar extends StatelessWidget {
  const _StepBar({required this.current, required this.onTap});

  final _Step current;
  final ValueChanged<_Step> onTap;

  @override
  Widget build(BuildContext context) {
    final cs = context.colors;
    const steps = _Step.values;

    return Container(
      decoration: BoxDecoration(
        color: cs.surface,
        border: Border(bottom: BorderSide(color: cs.outline)),
      ),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: AppSpacing.md,
      ),
      child: Row(
        children: [
          for (var i = 0; i < steps.length; i++) ...[
            if (i > 0)
              Expanded(
                child: Container(
                  height: 1.5,
                  margin: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
                  color: steps[i].index <= current.index
                      ? cs.primary
                      : cs.outline,
                ),
              ),
            _StepDot(
              step: steps[i],
              index: i,
              current: current,
              // الرجوع إلى ما مضى متاح؛ القفز إلى ما لم يُبلَغ لا.
              onTap: steps[i].index < current.index
                  ? () => onTap(steps[i])
                  : null,
            ),
          ],
        ],
      ),
    );
  }
}

class _StepDot extends StatelessWidget {
  const _StepDot({
    required this.step,
    required this.index,
    required this.current,
    this.onTap,
  });

  final _Step step;
  final int index;
  final _Step current;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final cs = context.colors;
    final tk = context.tokens;

    final done = step.index < current.index;
    final now = step == current;
    final bg = done || now ? cs.primary : cs.surface;
    final fg = done || now ? cs.onPrimary : tk.hint;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadius.sm),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 24,
              height: 24,
              decoration: BoxDecoration(
                color: bg,
                shape: BoxShape.circle,
                border: Border.all(
                  color: done || now ? cs.primary : cs.outline,
                ),
              ),
              child: Center(
                child: done
                    ? AppIcon(AppIcons.check, size: 13, color: fg)
                    : Text(
                        '${index + 1}',
                        style: context.text.labelSmall?.copyWith(color: fg),
                      ),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              step.label,
              style: context.text.labelSmall?.copyWith(
                color: now ? cs.primary : tk.hint,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── الخطوة ٢: أيُّ عروضٍ تُنشَر؟ ─────────────────────────────────────────
//
// الملف يحمل الشروط التجارية (خصمٌ أو بونص) مع الأصناف، و«أدويتي» تحفظ
// السعر وحده — فما لم يُنشَر عرضاً لم يره صيدليٌّ قط. وكان يُعرَض بعد
// الكتابة في بطاقةٍ ذيلية يسهل تخطّيها؛ وصار قراراً قائماً بذاته.
class _OffersStep extends StatelessWidget {
  const _OffersStep({
    required this.groups,
    required this.enabled,
    required this.onToggle,
    required this.onToggleAll,
  });

  final List<_OfferGroup> groups;
  final Set<String> enabled;
  final ValueChanged<String> onToggle;
  final ValueChanged<bool> onToggleAll;

  @override
  Widget build(BuildContext context) {
    final tk = context.tokens;

    if (groups.isEmpty) {
      return const UiEmpty(
        appIcon: AppIcons.tag,
        message: 'لا عروض في هذا الملف',
        description:
            'لم يجد الذكاء الاصطناعي خصماً ولا بونصاً مع أصنافه — '
            'تابع إلى الأصناف.',
      );
    }

    final all = enabled.length == groups.length;
    final items = groups
        .where((g) => enabled.contains(g.company))
        .fold(0, (n, g) => n + g.rows.length);

    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.page,
        AppSpacing.md,
        AppSpacing.page,
        AppSpacing.lg,
      ),
      children: [
        Container(
          padding: const EdgeInsets.all(AppSpacing.md),
          decoration: BoxDecoration(
            color: tk.goldSurface,
            borderRadius: BorderRadius.circular(AppRadius.md),
            border: Border.all(color: tk.gold),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AppIcon(AppIcons.tag, size: 18, color: tk.goldStrong),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  'الخصوم والبونص لا تُحفَظ في «أدويتي» — تُنشَر في عروض. '
                  'عرضٌ لكل شركة يسري شهراً على مناطق تغطيتك، وتعدّله من '
                  '«عروضي» متى شئت.',
                  style: context.text.labelSmall?.copyWith(color: tk.hint),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        Row(
          children: [
            Expanded(
              child: Text(
                enabled.isEmpty
                    ? 'لم تختر عرضاً'
                    : '${enabled.length} من ${groups.length} · $items بنداً',
                style: context.text.bodySmall?.copyWith(color: tk.hint),
              ),
            ),
            TextButton(
              onPressed: () => onToggleAll(!all),
              child: Text(all ? 'إلغاء الكل' : 'تحديد الكل'),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.xs),
        for (final g in groups)
          _OfferRow(
            group: g,
            on: enabled.contains(g.company),
            onTap: () => onToggle(g.company),
          ),
      ],
    );
  }
}

// ── الخطوة ٤: ما سيحدث، قبل أن يحدث ─────────────────────────────────────
//
// موافقةٌ واحدة على فعلين — كتابةٌ في المخزون ونشرٌ للصيادلة — توجب أن
// يُقرأ الفعلان في شاشةٍ واحدة. وبلا هذه الخطوة كان المستخدم يضغط «أضف»
// فتُنشَر عروضٌ لم يُسأل عنها.
class _SummaryStep extends StatelessWidget {
  const _SummaryStep({
    required this.items,
    required this.offerRows,
    required this.sending,
    required this.groups,
    required this.regions,
    required this.regionsLoading,
    this.problem,
  });

  final int items;
  final int offerRows;
  final Set<String> sending;
  final List<_OfferGroup> groups;
  final List<TargetRegion> regions;
  final bool regionsLoading;
  final String? problem;

  @override
  Widget build(BuildContext context) {
    final tk = context.tokens;

    final govs = {for (final r in regions) r.governorate};

    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.page,
        AppSpacing.lg,
        AppSpacing.page,
        AppSpacing.x3l,
      ),
      children: [
        _SummaryCard(
          icon: AppIcons.pill,
          title: 'أدويتي',
          lines: [
            items == 0
                ? 'لا تغيير — لم تختر صنفاً'
                : '$items صنفاً سيُضاف أو يُحدَّث سعره',
            if (offerRows > 0)
              '$offerRows صنفاً آخر يدخل بنود العروض بسعره الحالي '
                  '(لا يُكتب فيه شيء)',
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        _SummaryCard(
          icon: AppIcons.tag,
          title: 'العروض',
          gold: true,
          lines: groups.isEmpty
              ? const ['لن يُنشَر عرض']
              : [
                  for (final g in groups)
                    '${g.label} — '
                        '${g.rows.where((r) => sending.contains(r.id)).length}'
                        ' بنداً',
                  'تسري شهراً من اليوم',
                ],
        ),
        if (groups.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.md),
          _SummaryCard(
            icon: AppIcons.mapPin,
            title: 'مناطق النشر',
            lines: regionsLoading
                ? const ['لحظة…']
                : problem != null
                ? [problem!]
                : govs.isEmpty
                ? const ['—']
                : [
                    govs.join('، '),
                    if (regions.length > govs.length) '${regions.length} مدينة',
                  ],
            tone: problem != null ? tk.danger : null,
          ),
        ],
        const SizedBox(height: AppSpacing.lg),
        Text(
          'ما لم تختره يبقى كما هو — لا يُحذف من «أدويتي» شيء.',
          textAlign: TextAlign.center,
          style: context.text.labelSmall?.copyWith(color: tk.hint),
        ),
      ],
    );
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({
    required this.icon,
    required this.title,
    required this.lines,
    this.gold = false,
    this.tone,
  });

  final AppIcons icon;
  final String title;
  final List<String> lines;
  final bool gold;
  final Color? tone;

  @override
  Widget build(BuildContext context) {
    final cs = context.colors;
    final tk = context.tokens;
    final accent = gold ? tk.goldStrong : cs.primary;

    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: gold ? tk.goldSurface : cs.surface,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: gold ? tk.gold : cs.outline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              AppIcon(icon, size: 18, color: accent),
              const SizedBox(width: AppSpacing.sm),
              Text(
                title,
                style: context.text.titleSmall?.copyWith(color: accent),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          for (final line in lines)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.xs),
              child: Text(
                line,
                style: context.text.bodySmall?.copyWith(
                  color: tone ?? cs.onSurface,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// ── شريط الإجراء الثابت ──────────────────────────────────────────────────
class _ActionBar extends StatelessWidget {
  const _ActionBar({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: Container(
      decoration: BoxDecoration(
        color: context.colors.surface,
        border: Border(top: BorderSide(color: context.colors.outline)),
      ),
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: child,
    ),
  );
}

// ── الخطوة ١: اختر ملفاً ─────────────────────────────────────────────────
//
// منطقة رفعٍ لا زرٌّ في شريطٍ سفلي: الحدّ المتقطّع والأيقونة في وسطه
// شكلٌ يعرفه كل من رفع ملفاً مرّة، فيُفهم قبل قراءة سطرٍ واحد. والمنطقة
// كلّها تُضغط — لا ركنٌ صغير منها.
class _PickView extends StatelessWidget {
  const _PickView({
    required this.busy,
    required this.onPick,
    this.label,
    this.notice,
  });

  final bool busy;
  final VoidCallback onPick;
  final String? label;

  /// خبرُ ما جرى قبل العودة إلى هنا — إلغاءٌ مثلاً.
  final String? notice;

  @override
  Widget build(BuildContext context) {
    final cs = context.colors;
    final tk = context.tokens;

    if (busy) return _Waiting(label: label ?? 'لحظة…');

    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.page,
        AppSpacing.lg,
        AppSpacing.page,
        AppSpacing.x3l,
      ),
      children: [
        Text('حدّث مخزونك بالذكاء الاصطناعي', style: context.text.titleMedium),
        const SizedBox(height: AppSpacing.xs),
        Text(
          'ارفع ملف جردك كما هو — يقرؤه الذكاء الاصطناعي ويستخرج الاسم '
          'والعيار والشركة والسعر، ثم يقارنها بأدويتك ليُريك ما تغيّر '
          'قبل أن يُضاف.',
          style: context.text.bodySmall?.copyWith(color: tk.hint),
        ),
        const SizedBox(height: AppSpacing.lg),

        // ── منطقة الرفع ────────────────────────────────────────────────
        Material(
          color: tk.brandSurfaceSubtle,
          borderRadius: BorderRadius.circular(AppRadius.lg),
          child: InkWell(
            onTap: onPick,
            borderRadius: BorderRadius.circular(AppRadius.lg),
            child: CustomPaint(
              painter: _DashedBorder(
                color: cs.primary.withValues(alpha: 0.45),
                radius: AppRadius.lg,
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.lg,
                  vertical: AppSpacing.x2l,
                ),
                child: Column(
                  children: [
                    Container(
                      width: 64,
                      height: 64,
                      decoration: BoxDecoration(
                        color: cs.surface,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: cs.primary.withValues(alpha: 0.25),
                        ),
                      ),
                      child: Center(
                        child: AppIcon(
                          AppIcons.fileUp,
                          size: 28,
                          color: cs.primary,
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    Text(
                      'اضغط لاختيار ملف الجرد',
                      style: context.text.titleSmall?.copyWith(
                        color: cs.primary,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Wrap(
                      spacing: AppSpacing.xs,
                      children: const [
                        _FormatChip('XLSX'),
                        _FormatChip('XLS'),
                        _FormatChip('CSV'),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),

        const SizedBox(height: AppSpacing.xl),
        const _HowToStep(n: '١', text: 'اختر الملف من جهازك'),
        const _HowToStep(n: '٢', text: 'ينسخ الذكاء الاصطناعي بيانات ملفك'),
        const _HowToStep(n: '٣', text: 'راجع ما تغيّر وأضفه'),

        const SizedBox(height: AppSpacing.md),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AppIcon(AppIcons.info, size: 15, color: tk.hint),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Text(
                'المقارنة مع أدويتك أنت، لا مع الكتالوج الوطني. ولا شيء '
                'يُكتب في «أدويتي» قبل أن توافق — ومطابقة الكتالوج '
                'وإنشاء العروض من الملف في نسخة الحاسوب.',
                style: context.text.labelSmall?.copyWith(color: tk.hint),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

// صيغة مقبولة — شارة صغيرة تقول ماذا يُرفع بلا جملة.
class _FormatChip extends StatelessWidget {
  const _FormatChip(this.label);
  final String label;

  @override
  Widget build(BuildContext context) {
    final cs = context.colors;
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm,
        vertical: 2,
      ),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(AppRadius.full),
        border: Border.all(color: cs.outline),
      ),
      child: Text(
        label,
        style: context.text.labelSmall?.copyWith(color: context.tokens.hint),
      ),
    );
  }
}

// حدٌّ متقطّع — إشارةُ «ضع ملفك هنا» المتعارف عليها. لا حزمة له: شرطاتٌ
// على مسارٍ مستطيلٍ مدوَّر، تُرسم بطولٍ ثابتٍ وفجوةٍ مثله.
class _DashedBorder extends CustomPainter {
  const _DashedBorder({required this.color, required this.radius});

  final Color color;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..strokeCap = StrokeCap.round;

    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(0.7, 0.7, size.width - 1.4, size.height - 1.4),
          Radius.circular(radius),
        ),
      );

    const dash = 6.0;
    const gap = 5.0;
    for (final metric in path.computeMetrics()) {
      var d = 0.0;
      while (d < metric.length) {
        final next = (d + dash).clamp(0.0, metric.length);
        canvas.drawPath(metric.extractPath(d, next), paint);
        d = next + gap;
      }
    }
  }

  @override
  bool shouldRepaint(_DashedBorder old) =>
      old.color != color || old.radius != radius;
}

class _HowToStep extends StatelessWidget {
  const _HowToStep({required this.n, required this.text});
  final String n;
  final String text;

  @override
  Widget build(BuildContext context) {
    final cs = context.colors;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: Row(
        children: [
          Container(
            width: 26,
            height: 26,
            decoration: BoxDecoration(
              color: context.tokens.brandSurfaceSubtle,
              shape: BoxShape.circle,
            ),
            child: Center(
              child: Text(
                n,
                style: context.text.labelMedium?.copyWith(color: cs.primary),
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(child: Text(text, style: context.text.bodyMedium)),
        ],
      ),
    );
  }
}

// ── الخطوة ٢: الوكيل يقرأ ────────────────────────────────────────────────
//
// الانتظار هنا دقائق لا ثوانٍ — سبعمئة صنفٍ تمرّ على وكيلٍ ثم على
// الكتالوج. ودوّارةٌ صامتة أمام دقيقتين تُقرأ تعليقاً، فيُغلق المستخدم
// الشاشة ظنّاً أن شيئاً تعطّل.
//
// فما يُعرض ليس «جارٍ…» بل ما يجري فعلاً: حلقة تقدّم بنسبةٍ حقيقية،
// وسطر النشاط الآتي من الخادم («طابق ٧٥٧ من ٧٦٣ صنفاً…»)، وتحتهما
// بثٌّ حيّ لما يجري على الخادم — الأحدث أعلى، والأقدم يخفت تحته.
//
// خمسةٌ تُعرَض لا السجلّ كلّه: الغرض أن يرى المستخدم الحركة لا أن
// يقرأ محضراً. والداخل الجديد ينزلق من فوق ويزيح ما تحته، فيُدرَك
// التقدّم بالحركة قبل قراءة النصّ.
class _LiveFeed extends StatelessWidget {
  const _LiveFeed({required this.lines});

  final List<String> lines;

  static const int _shown = 5;

  @override
  Widget build(BuildContext context) {
    final cs = context.colors;
    final tk = context.tokens;
    final visible = lines.take(_shown).toList();

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm,
      ),
      decoration: BoxDecoration(
        color: tk.surfaceAlt,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: cs.outline),
      ),
      child: AnimatedSize(
        duration: AppMotion.normal,
        curve: Curves.easeOut,
        alignment: Alignment.topCenter,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < visible.length; i++)
              _FeedLine(
                // المفتاح بالنصّ لا بالموضع: الموضع يتبدّل مع كل داخل
                // جديد، فتُعاد حركة الدخول على السطور كلّها.
                key: ValueKey(visible[i]),
                text: visible[i],
                // الأحدث كاملُ الوضوح، وما تحته يخفت تدريجاً.
                opacity: 1 - (i * 0.18),
                current: i == 0,
              ),
          ],
        ),
      ),
    );
  }
}

class _FeedLine extends StatefulWidget {
  const _FeedLine({
    required this.text,
    required this.opacity,
    required this.current,
    super.key,
  });

  final String text;
  final double opacity;
  final bool current;

  @override
  State<_FeedLine> createState() => _FeedLineState();
}

class _FeedLineState extends State<_FeedLine>
    with SingleTickerProviderStateMixin {
  late final AnimationController _in = AnimationController(
    vsync: this,
    duration: AppMotion.normal,
  )..forward();

  @override
  void dispose() {
    _in.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = context.colors;
    final tk = context.tokens;
    final curved = CurvedAnimation(parent: _in, curve: Curves.easeOut);

    return FadeTransition(
      opacity: curved,
      child: SizeTransition(
        sizeFactor: curved,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0, -0.4),
            end: Offset.zero,
          ).animate(curved),
          child: Opacity(
            opacity: widget.opacity.clamp(0.25, 1.0),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 5),
                    child: _Dot(active: widget.current),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Text(
                      widget.text,
                      style: widget.current
                          ? context.text.bodySmall?.copyWith(
                              color: cs.onSurface,
                            )
                          : context.text.labelSmall?.copyWith(color: tk.hint),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// نقطة السطر — الحالية تنبض، والسابقة ساكنة.
class _Dot extends StatefulWidget {
  const _Dot({required this.active});
  final bool active;

  @override
  State<_Dot> createState() => _DotState();
}

class _DotState extends State<_Dot> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  @override
  void initState() {
    super.initState();
    if (widget.active) _c.repeat(reverse: true);
  }

  @override
  void didUpdateWidget(_Dot old) {
    super.didUpdateWidget(old);
    if (widget.active && !_c.isAnimating) {
      _c.repeat(reverse: true);
    } else if (!widget.active && _c.isAnimating) {
      _c.stop();
      _c.value = 0;
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = context.colors;
    if (!widget.active) {
      return Container(
        width: 6,
        height: 6,
        decoration: BoxDecoration(
          color: context.colors.outlineVariant,
          shape: BoxShape.circle,
        ),
      );
    }
    return AnimatedBuilder(
      animation: _c,
      builder: (_, _) => Container(
        width: 7,
        height: 7,
        decoration: BoxDecoration(
          color: cs.primary.withValues(alpha: 0.45 + _c.value * 0.55),
          shape: BoxShape.circle,
        ),
      ),
    );
  }
}

// بطاقةٌ تتبدّل كل أربع ثوانٍ بين ما عرفه الذكاء الاصطناعي عن الملف: الأعمدة التي
// تعرّف عليها، ثم تحذيراته واحداً واحداً، ثم خلاصته.
//
// والتحذيرات هنا وحدها — في الانتظار حيث لا شيء آخر يُقرأ. بعد الجاهزية
// تُزاحم قائمةَ المراجعة على الانتباه، والقرار هناك يخصّ الصفوف لا الملف.
class _RunningView extends StatelessWidget {
  const _RunningView({
    required this.job,
    this.liveProgress,
    this.liveActivity,
    this.liveDone = 0,
    this.feed = const [],
  });

  final ImportJob job;

  /// ما وصل من القناة — أحدث ممّا في [job] دائماً، فيتقدّم عليه.
  final double? liveProgress;
  final String? liveActivity;
  final int liveDone;

  /// سجلّ الخطوات، الأحدث أوّلاً.
  final List<String> feed;

  String get _phase => switch (job.status) {
    ImportStatus.pending => 'في الانتظار…',
    ImportStatus.analyzing => 'الذكاء الاصطناعي يقرأ ملفك…',
    ImportStatus.matching => 'يُقارن أصنافك بأدويتك…',
    _ => 'جارٍ…',
  };

  @override
  Widget build(BuildContext context) {
    final tk = context.tokens;
    final cs = context.colors;

    // نسبة الخادم حين تصل، وإلا تُشتقّ من الصفوف. وصفرٌ يعني «لم يبدأ
    // العدّ» لا «صفر بالمئة» — فتبقى الحلقة دائرةً بلا قيمة.
    final ratio =
        liveProgress?.clamp(0.0, 1.0) ??
        (job.progress > 0
            ? job.progress.clamp(0.0, 1.0)
            : (job.totalRows > 0
                  ? (job.analyzedRows / job.totalRows).clamp(0.0, 1.0)
                  : null));

    final insights = _insightsOf(job);

    // ── الانتظار يتوسّط الشاشة ────────────────────────────────────────
    // المحتوى هنا أقصر من الشاشة في أغلب الملفات، وتثبيتُه في الأعلى
    // يترك فراغاً تحته — فتبدو الشاشة ناقصةً لا هادئة. ويبقى قابلاً
    // للتمرير: التحذيرات قد تطول فتتجاوز الارتفاع.
    return LayoutBuilder(
      builder: (context, box) => SingleChildScrollView(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.page,
          vertical: AppSpacing.x2l,
        ),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minHeight: (box.maxHeight - AppSpacing.x2l * 2).clamp(0, 4000),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(child: _ProgressRing(value: ratio)),
              const SizedBox(height: AppSpacing.lg),
              Text(
                _phase,
                textAlign: TextAlign.center,
                style: context.text.titleSmall,
              ),
              const SizedBox(height: AppSpacing.xs),

              // سطر النشاط من الخادم — يتبدّل نصّه، فيُعبَر إليه بتلاشٍ لا بقفزة.
              AnimatedSwitcher(
                duration: AppMotion.normal,
                child: Text(
                  liveActivity?.isNotEmpty ?? false
                      ? liveActivity!
                      : (job.activity?.isNotEmpty ?? false
                            ? job.activity!
                            : '${liveDone > 0 ? liveDone : job.analyzedRows} '
                                  'من ${job.totalRows} صفّاً'),
                  key: ValueKey(liveActivity ?? job.activity ?? liveDone),
                  textAlign: TextAlign.center,
                  style: context.text.bodySmall?.copyWith(color: tk.hint),
                ),
              ),

              const SizedBox(height: AppSpacing.lg),
              if (feed.length > 1) _LiveFeed(lines: feed),

              const SizedBox(height: AppSpacing.lg),
              if (insights.isNotEmpty) _InsightRotator(insights: insights),

              const SizedBox(height: AppSpacing.lg),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  AppIcon(AppIcons.info, size: 14, color: tk.hint),
                  const SizedBox(width: AppSpacing.xs),
                  Flexible(
                    child: Text(
                      'يمكنك إغلاق الشاشة — المهمة تكمل على الخادم.',
                      style: context.text.labelSmall?.copyWith(color: tk.hint),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              Center(
                child: Text(
                  job.fileName,
                  textAlign: TextAlign.center,
                  style: context.text.labelSmall?.copyWith(
                    color: cs.onSurfaceVariant,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// ما يُعرَض في البطاقة الدوّارة، بترتيب أهميّته: الأعمدة أولاً (خطؤها
  /// يفسد كل الصفوف)، ثم التحذيرات، ثم الخلاصة.
  static List<_Insight> _insightsOf(ImportJob job) {
    final out = <_Insight>[];
    final sum = job.summary;

    if (sum.columns.isNotEmpty) {
      out.add(
        _Insight(
          icon: AppIcons.check,
          tone: _InsightTone.good,
          title: 'تعرّف على ${sum.columns.length} أعمدة',
          chips: sum.columns,
        ),
      );
    }
    for (final w in sum.warnings) {
      out.add(
        _Insight(
          icon: AppIcons.alertTriangle,
          tone: _InsightTone.warn,
          title: 'تنبيه',
          body: w,
        ),
      );
    }
    if (sum.text.isNotEmpty) {
      out.add(
        _Insight(
          icon: AppIcons.fileText,
          tone: _InsightTone.plain,
          title: 'عن الملف',
          body: sum.text,
        ),
      );
    }
    return out;
  }
}

enum _InsightTone { good, warn, plain }

class _Insight {
  const _Insight({
    required this.icon,
    required this.tone,
    required this.title,
    this.body,
    this.chips = const [],
  });

  final AppIcons icon;
  final _InsightTone tone;
  final String title;
  final String? body;
  final List<String> chips;
}

// حلقة التقدّم — نسبةٌ في وسطها، وهالةٌ تنبض خلفها.
//
// النبض ليس زينة: الحلقة ذات القيمة تتجمّد بين حدثين، وقد يمرّ نصف
// دقيقة بين دفعتين على ملفٍ كبير. وحلقةٌ ساكنة ورقمٌ ثابت يُقرآن
// تعليقاً، فيُغلق المستخدم الشاشة. والنبض يقول «ما زال يعمل» بلا أن
// يَعِد بتقدّمٍ لم يحدث.
class _ProgressRing extends StatefulWidget {
  const _ProgressRing({this.value});
  final double? value;

  @override
  State<_ProgressRing> createState() => _ProgressRingState();
}

class _ProgressRingState extends State<_ProgressRing>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = context.colors;
    final value = widget.value;
    return SizedBox(
      width: 108,
      height: 108,
      child: Stack(
        alignment: Alignment.center,
        children: [
          // الهالة: تتّسع وتخفت ثم تعود — تنفُّسٌ بطيء لا وميضٌ يُزعج.
          AnimatedBuilder(
            animation: _pulse,
            builder: (_, _) {
              final t = Curves.easeInOut.transform(_pulse.value);
              return Container(
                width: 84 + t * 20,
                height: 84 + t * 20,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: cs.primary.withValues(alpha: 0.10 - t * 0.07),
                ),
              );
            },
          ),
          SizedBox.expand(
            child: TweenAnimationBuilder<double>(
              // النسبة تقفز مع كل استطلاع، والانتقال يجعلها تزحف.
              duration: AppMotion.slow,
              curve: Curves.easeOut,
              tween: Tween(begin: 0, end: value ?? 0),
              builder: (_, v, _) => CircularProgressIndicator(
                value: value == null ? null : v,
                strokeWidth: 5,
                strokeCap: StrokeCap.round,
                backgroundColor: context.tokens.surfaceAlt,
              ),
            ),
          ),
          if (value != null)
            Text(
              '${(value * 100).round()}%',
              style: context.text.titleMedium?.copyWith(color: cs.primary),
            )
          else
            AppIcon(AppIcons.clock, size: 26, color: cs.primary),
        ],
      ),
    );
  }
}

// بطاقةٌ تتبدّل كل أربع ثوانٍ بين ما عرفه الوكيل — مع نقاطٍ تحتها تقول
// كم بقي. التبديل بتلاشٍ وانزلاقٍ خفيف: قفزةُ النصّ تُقرأ خللاً.
class _InsightRotator extends StatefulWidget {
  const _InsightRotator({required this.insights});
  final List<_Insight> insights;

  @override
  State<_InsightRotator> createState() => _InsightRotatorState();
}

class _InsightRotatorState extends State<_InsightRotator> {
  int _i = 0;
  Timer? _t;

  @override
  void initState() {
    super.initState();
    _arm();
  }

  @override
  void didUpdateWidget(_InsightRotator old) {
    super.didUpdateWidget(old);
    // قائمةٌ تنمو مع وصول التحذيرات: الفهرس يبقى داخل حدودها.
    if (_i >= widget.insights.length) _i = 0;
  }

  void _arm() {
    _t?.cancel();
    _t = Timer.periodic(const Duration(seconds: 4), (_) {
      if (!mounted || widget.insights.length < 2) return;
      setState(() => _i = (_i + 1) % widget.insights.length);
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final items = widget.insights;
    if (items.isEmpty) return const SizedBox.shrink();
    final item = items[_i % items.length];

    return Column(
      children: [
        AnimatedSize(
          duration: AppMotion.normal,
          curve: Curves.easeOut,
          alignment: Alignment.topCenter,
          child: AnimatedSwitcher(
            duration: AppMotion.normal,
            transitionBuilder: (child, anim) => FadeTransition(
              opacity: anim,
              child: SlideTransition(
                position: Tween<Offset>(
                  begin: const Offset(0, 0.06),
                  end: Offset.zero,
                ).animate(anim),
                child: child,
              ),
            ),
            child: _InsightCard(key: ValueKey(_i), item: item),
          ),
        ),
        if (items.length > 1) ...[
          const SizedBox(height: AppSpacing.md),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (var k = 0; k < items.length; k++)
                AnimatedContainer(
                  duration: AppMotion.fast,
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  width: k == _i % items.length ? 16 : 6,
                  height: 6,
                  decoration: BoxDecoration(
                    color: k == _i % items.length
                        ? context.colors.primary
                        : context.colors.outline,
                    borderRadius: BorderRadius.circular(AppRadius.full),
                  ),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

class _InsightCard extends StatelessWidget {
  const _InsightCard({required this.item, super.key});
  final _Insight item;

  @override
  Widget build(BuildContext context) {
    final cs = context.colors;
    final tk = context.tokens;

    final (fg, bg) = switch (item.tone) {
      _InsightTone.good => (tk.success, tk.successSurface),
      _InsightTone.warn => (tk.warning, tk.warningSurface),
      _InsightTone.plain => (cs.onSurfaceVariant, tk.surfaceAlt),
    };

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: fg.withValues(alpha: 0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              AppIcon(item.icon, size: 16, color: fg),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  item.title,
                  style: context.text.titleSmall?.copyWith(color: fg),
                ),
              ),
            ],
          ),
          if (item.body != null) ...[
            const SizedBox(height: AppSpacing.xs),
            Text(
              item.body!,
              style: context.text.bodySmall?.copyWith(color: cs.onSurface),
            ),
          ],
          if (item.chips.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.sm),
            Wrap(
              spacing: AppSpacing.xs,
              runSpacing: AppSpacing.xs,
              children: [
                for (final c in item.chips)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.sm,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: cs.surface,
                      borderRadius: BorderRadius.circular(AppRadius.full),
                      border: Border.all(color: cs.outline),
                    ),
                    child: Text(
                      c,
                      style: context.text.labelSmall?.copyWith(
                        color: cs.onSurface,
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

// انتظارٌ بلا تفاصيل — للرفع واللحظات القصيرة قبل وصول أوّل حالة.
class _Waiting extends StatelessWidget {
  const _Waiting({required this.label});
  final String label;

  @override
  Widget build(BuildContext context) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const SizedBox(
          width: 44,
          height: 44,
          child: CircularProgressIndicator(strokeWidth: 3),
        ),
        const SizedBox(height: AppSpacing.lg),
        Text(label, style: context.text.titleSmall),
      ],
    ),
  );
}

/// هل يُغيّر هذا الصفّ شيئاً في «أدويتي»؟
///
/// الملف يحمل المخزون كلّه في كل مرة — المستودع يرفع نشرته شهرياً،
/// وأغلب أصنافها كما هي. وعرضُها كلّها يدفن ما تبدّل بينها، والسؤال
/// الذي يُفتح له الملف هو «ماذا تغيّر عندي؟».
///
/// والمقياس هو **مخزوني** لا الكتالوج الوطني: `owned` يعني أن الخادم
/// وجد الصنف في «أدويتي» وجلب سعره السابق، وما عداه ليس عندي بعد.
/// **والبونص خارج الحساب عمداً.** `bonusChanged` يقارن بونص الملف بما
/// تعرضه عروضي السارية، ومستودعٌ بلا عروض يُقال عن كل صنفٍ فيه بونص
/// إن بونصه «تبدّل» — ٢٥٦ صفّاً من ٣٦٦ في ملفٍ حقيقي، أسعارُها كما هي.
///
/// وهو صادقٌ حرفياً وكاذبٌ هنا: `apply` يكتب السعر والمخزون وحدهما،
/// والبونص يُكتب في بنود العروض عبر نداءٍ آخر ليس في نسخة الهاتف. فعدُّه
/// «تغييراً» يَعِد بما لا يفعله هذا المسار.
extension _RowChange on ImportRow {
  bool get changesSomething {
    // ليس في «أدويتي» → إضافة.
    if (matchStatus != ImportMatch.owned) return true;
    // عندي، وسعر الملف يخالف سعري. وسعرٌ غائب لا يُغيّر شيئاً.
    return price != null && price != previousPrice;
  }
}

// ── الخطوة ٣: راجع وأضف ──────────────────────────────────────────────────
class _ReviewView extends StatelessWidget {
  const _ReviewView({
    required this.job,
    required this.selected,
    required this.changedOnly,
    required this.onFilter,
    required this.onToggle,
    required this.onToggleAll,
  });

  final ImportJob job;
  final Set<String> selected;
  final bool changedOnly;
  final ValueChanged<bool> onFilter;
  final ValueChanged<String> onToggle;
  final ValueChanged<bool> onToggleAll;

  @override
  Widget build(BuildContext context) {
    final tk = context.tokens;

    if (job.rows.isEmpty) {
      return const UiEmpty(
        appIcon: AppIcons.fileText,
        message: 'لم يستخرج الذكاء الاصطناعي أي صنف من هذا الملف',
      );
    }

    final changed = job.rows.where((r) => r.changesSomething).toList();
    final unchangedCount = job.rows.length - changed.length;
    final rows = changedOnly ? changed : job.rows;

    if (rows.isEmpty) {
      return UiEmpty(
        appIcon: AppIcons.check,
        message: 'لا جديد في هذا الملف',
        description:
            'كل أصنافه موجودة في أدويتك بالسعر والبونص '
            'نفسيهما (${job.rows.length} صنفاً).',
      );
    }

    final selectedShown = rows.where((r) => selected.contains(r.id)).length;
    final allOn = selectedShown == rows.length;

    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.page,
        AppSpacing.sm,
        AppSpacing.page,
        AppSpacing.lg,
      ),
      itemCount: rows.length + 1,
      itemBuilder: (_, i) {
        if (i == 0) {
          return Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.sm),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // المتغيّر أولاً وافتراضاً — وهو سبب فتح الملف.
                AppSegmentedToggle(
                  items: [
                    SegmentItem(label: 'المتغيّر (${changed.length})'),
                    SegmentItem(label: 'الكل (${job.rows.length})'),
                  ],
                  selected: changedOnly ? 0 : 1,
                  onChanged: (v) => onFilter(v == 0),
                ),
                if (changedOnly && unchangedCount > 0) ...[
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    '$unchangedCount صنفاً عندك بلا تغيير — مخفيّة. '
                    'والبونص لا يُزامَن هنا: يُنشأ مع العروض.',
                    style: context.text.labelSmall?.copyWith(color: tk.hint),
                  ),
                ],
                const SizedBox(height: AppSpacing.sm),
                Row(
                  children: [
                    Expanded(
                      // يُعدّ المعروض لا الملف: «مُختار ٤٧٨ من ١» جملةٌ
                      // لا معنى لها، وهي عَرَضُ الخلل لا الخلل نفسه.
                      child: Text(
                        'مُختار $selectedShown من ${rows.length}',
                        style: context.text.bodySmall?.copyWith(color: tk.hint),
                      ),
                    ),
                    TextButton(
                      onPressed: () => onToggleAll(!allOn),
                      child: Text(allOn ? 'إلغاء الكل' : 'تحديد الكل'),
                    ),
                  ],
                ),
              ],
            ),
          );
        }
        final row = rows[i - 1];
        return Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.sm),
          child: _RowCard(
            row: row,
            checked: selected.contains(row.id),
            onTap: () => onToggle(row.id),
          ),
        );
      },
    );
  }
}

class _RowCard extends StatelessWidget {
  const _RowCard({
    required this.row,
    required this.checked,
    required this.onTap,
  });

  final ImportRow row;
  final bool checked;
  final VoidCallback onTap;

  /// الصفّ المملوك تغييرُ سعر، والجديد إضافة — والفرق يُغيّر القرار.
  /// الحالة بلغة المخزون: الصفّ إمّا عندي فتغيّر سعره أو بونصه، وإمّا
  /// ليس عندي فهو إضافة. ولا ذكر للكتالوج — المزامنة لا تمرّ به.
  (String, StatusTone) get _badge => switch (row.matchStatus) {
    ImportMatch.owned when row.price == null => (
      'بلا سعر في الملف',
      StatusTone.neutral,
    ),
    ImportMatch.owned when row.price == row.previousPrice => (
      'بلا تغيير',
      StatusTone.neutral,
    ),
    ImportMatch.owned => ('تحديث سعر', StatusTone.info),

    // المكرّر ليس «جديداً»: إضافته مرّتين تُنشئ صنفاً بسعرٍ واحد
    // يكتبه آخرهما. يُعرَض بشارته ليُقرأ، ويبقى بلا تحديد ليُقرَّر.
    ImportMatch.ambiguous => ('مكرّر — أكّد', StatusTone.warning),
    ImportMatch.matched || ImportMatch.notFound => (
      'جديد',
      StatusTone.success,
    ),
  };

  @override
  Widget build(BuildContext context) {
    final tk = context.tokens;
    final (label, tone) = _badge;

    final facts = <String>[
      if (row.strength != null) '${formatQuantity(row.strength!)} ملغ',
      if (row.manufacturer?.isNotEmpty ?? false) row.manufacturer!,
      if (row.quantity != null) 'كمية ${row.quantity}',
    ];

    return AppCard(
      onTap: onTap,
      color: checked ? tk.brandSurfaceSubtle : null,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppCheckbox(
            selection: checked ? AppCheckState.all : AppCheckState.none,
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  row.sourceLabel?.isNotEmpty ?? false
                      ? row.sourceLabel!
                      : row.name,
                  style: context.text.titleSmall,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                if (facts.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    facts.join(' · '),
                    style: context.text.labelSmall?.copyWith(color: tk.hint),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],

                // ملاحظة الخادم — «مكرّر في ملفك، أيضاً في السطر ٦٤٩».
                // بلا هذا السطر تبقى الشارة لغزاً: يرى «أكّد» ولا يعرف
                // أيَّ سطرٍ يزاحمه.
                if (row.note?.isNotEmpty ?? false) ...[
                  const SizedBox(height: 2),
                  Text(
                    row.note!,
                    style: context.text.labelSmall?.copyWith(
                      color: context.tokens.warning,
                    ),
                  ),
                ],
                const SizedBox(height: AppSpacing.xs),
                Row(
                  children: [
                    StatusBadge(label: label, tone: tone),
                    const Spacer(),
                    if (row.price != null)
                      Text(
                        row.previousPrice != null &&
                                row.previousPrice != row.price
                            ? '${formatQuantity(row.previousPrice!)} ← '
                                  '${formatQuantity(row.price!)}'
                            : formatQuantity(row.price!),
                        style: context.text.bodyMedium,
                      ),
                    // تفاصيل ما تغيّر — السطر الواحد لا يتّسع للبونص
                    // والخصم والكمية معاً، وإخفاؤها يجعل الموافقة عمياء.
                    const SizedBox(width: AppSpacing.xs),
                    InkWell(
                      onTap: () => _showChanges(context, row),
                      borderRadius: BorderRadius.circular(AppRadius.full),
                      child: Padding(
                        padding: const EdgeInsets.all(4),
                        child: AppIcon(
                          AppIcons.info,
                          size: 16,
                          color: context.colors.primary,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// ورقة «ما الذي سيتغيّر في هذا الصنف؟».
///
/// بطاقة الصفّ تقول «تحديث سعر» وتعرض رقمين، ولا تتّسع لأكثر. والبونص
/// والخصم والكمية قد تتبدّل معها، والموافقة على ما لا يُرى ليست موافقة.
void _showChanges(BuildContext context, ImportRow row) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => _ChangesSheet(row: row),
  );
}

class _ChangesSheet extends StatelessWidget {
  const _ChangesSheet({required this.row});

  final ImportRow row;

  /// بونصٌ مصوغاً «١٠ + ٢»، أو null حين لا بونص.
  static String? _bonus(double? buy, double? free) {
    if (buy == null || free == null || buy <= 0 || free <= 0) return null;
    return '${formatQuantity(buy)} + ${formatQuantity(free)}';
  }

  @override
  Widget build(BuildContext context) {
    final cs = context.colors;
    final tk = context.tokens;

    final owned = row.matchStatus == ImportMatch.owned;
    final oldBonus = _bonus(
      row.previousBonusBuyQuantity,
      row.previousBonusFreeQuantity,
    );
    final newBonus = _bonus(row.bonusBuyQuantity, row.bonusFreeQuantity);

    final changes = <Widget>[
      if (owned && row.price != null && row.price != row.previousPrice)
        _Change(
          label: 'السعر',
          from: row.previousPrice == null
              ? 'بلا سعر'
              : formatQuantity(row.previousPrice!),
          to: formatQuantity(row.price!),
        ),
      if (!owned && row.price != null)
        _Change(label: 'السعر', to: formatQuantity(row.price!)),
      if (oldBonus != newBonus)
        _Change(
          label: 'البونص',
          from: oldBonus ?? 'بلا بونص',
          to: newBonus ?? 'بلا بونص',
          note: 'البونص يُنشَر مع العروض لا في «أدويتي»',
        ),
      if ((row.discountPercentage ?? 0) > 0)
        _Change(
          label: 'الخصم',
          to: '${formatQuantity(row.discountPercentage!)}٪',
          note: 'يُنشَر مع العروض',
        ),
    ];

    // ما قرأه الذكاء الاصطناعي من الملف — لا يتغيّر، لكنه يُفسّر القرار.
    final facts = <(String, String)>[
      if (row.company?.isNotEmpty ?? false) ('الشركة', row.company!),
      if (row.manufacturer?.isNotEmpty ?? false) ('المصنّع', row.manufacturer!),
      if (row.strength != null) ('العيار', formatQuantity(row.strength!)),
      if (row.quantity != null) ('الكمية', '${row.quantity}'),
      if (row.unit?.isNotEmpty ?? false) ('الوحدة', row.unit!),
      if (row.expiryDate != null)
        ('الصلاحية', formatSmartTimestamp(row.expiryDate!)),
      ('سطر الملف', '${row.rowNumber}'),
    ];

    return Container(
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(AppSpacing.x2l),
        ),
        border: Border(top: BorderSide(color: cs.outline)),
      ),
      child: SafeArea(
        top: false,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.85,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: AppSpacing.sm),
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: cs.outline,
                    borderRadius: BorderRadius.circular(AppRadius.full),
                  ),
                ),
              ),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.lg,
                    AppSpacing.md,
                    AppSpacing.lg,
                    AppSpacing.lg,
                  ),
                  children: [
                    Text(
                      row.sourceLabel?.isNotEmpty ?? false
                          ? row.sourceLabel!
                          : row.name,
                      style: context.text.titleSmall,
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      owned
                          ? 'هذا الصنف عندك — وهذا ما سيتغيّر فيه'
                          : 'صنفٌ ليس عندك — سيُضاف بهذه القيم',
                      style: context.text.bodySmall?.copyWith(color: tk.hint),
                    ),

                    const SizedBox(height: AppSpacing.lg),
                    if (changes.isEmpty)
                      Container(
                        padding: const EdgeInsets.all(AppSpacing.md),
                        decoration: BoxDecoration(
                          color: tk.surfaceAlt,
                          borderRadius: BorderRadius.circular(AppRadius.md),
                          border: Border.all(color: cs.outline),
                        ),
                        child: Text(
                          'لا شيء يتغيّر — القيم في الملف كما هي عندك.',
                          style: context.text.bodySmall?.copyWith(
                            color: tk.hint,
                          ),
                        ),
                      )
                    else
                      ...changes,

                    const SizedBox(height: AppSpacing.lg),
                    Text(
                      'كما قرأه الذكاء الاصطناعي',
                      style: context.text.labelMedium?.copyWith(
                        color: tk.hint,
                        letterSpacing: 0.5,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    for (final (k, v) in facts)
                      Padding(
                        padding: const EdgeInsets.only(bottom: AppSpacing.xs),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SizedBox(
                              width: 86,
                              child: Text(
                                k,
                                style: context.text.labelSmall?.copyWith(
                                  color: tk.hint,
                                ),
                              ),
                            ),
                            Expanded(
                              child: Text(v, style: context.text.bodySmall),
                            ),
                          ],
                        ),
                      ),

                    if (row.rawCells.isNotEmpty) ...[
                      const SizedBox(height: AppSpacing.md),
                      Text(
                        'السطر كما ورد في ملفك',
                        style: context.text.labelMedium?.copyWith(
                          color: tk.hint,
                          letterSpacing: 0.5,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(AppSpacing.sm),
                        decoration: BoxDecoration(
                          color: tk.surfaceAlt,
                          borderRadius: BorderRadius.circular(AppRadius.sm),
                          border: Border.all(color: cs.outline),
                        ),
                        child: Text(
                          row.rawCells,
                          style: context.text.labelSmall?.copyWith(
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// سطر تغيير: «من ← إلى»، أو «إلى» وحدها لما لا سابق له.
class _Change extends StatelessWidget {
  const _Change({required this.label, required this.to, this.from, this.note});

  final String label;
  final String? from;
  final String to;
  final String? note;

  @override
  Widget build(BuildContext context) {
    final cs = context.colors;
    final tk = context.tokens;

    return Container(
      margin: const EdgeInsets.only(bottom: AppSpacing.sm),
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: tk.brandSurfaceSubtle,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: cs.primary.withValues(alpha: 0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: context.text.labelSmall?.copyWith(color: tk.hint)),
          const SizedBox(height: AppSpacing.xs),
          Row(
            children: [
              if (from != null) ...[
                // القديم مشطوبٌ وخافت — يُقرأ «كان» بلا كلمة.
                Text(
                  from!,
                  style: context.text.bodyMedium?.copyWith(
                    color: tk.hint,
                    decoration: TextDecoration.lineThrough,
                    decorationColor: tk.hint,
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                AppIcon(AppIcons.chevronForwardRtl, size: 14, color: tk.hint),
                const SizedBox(width: AppSpacing.sm),
              ],
              Text(
                to,
                style: context.text.titleSmall?.copyWith(color: cs.primary),
              ),
            ],
          ),
          if (note != null) ...[
            const SizedBox(height: AppSpacing.xs),
            Text(
              note!,
              style: context.text.labelSmall?.copyWith(color: tk.hint),
            ),
          ],
        ],
      ),
    );
  }
}

// ── الخطوة ٤: ماذا حدث، وماذا بعد ───────────────────────────────────────

/// بنود شركةٍ واحدة كما جُمعت من الملف.
///
/// الملف يحمل الشروط التجارية (خصمٌ أو بونص) مع الأصناف، والعرض في
/// «توريد» يُنشأ لشركةٍ واحدة. فالتجميع بالشركة هو ما يحوّل ملفاً إلى
/// عروضٍ صالحة بلا أن يُعيد المستودع إدخالها يدوياً.
class _OfferGroup {
  const _OfferGroup({required this.company, required this.rows});

  final String company;
  final List<ImportRow> rows;

  bool get isUnnamed => company.isEmpty;
  String get label => isUnnamed ? 'بلا شركة' : company;

  int get discounted =>
      rows.where((r) => (r.discountPercentage ?? 0) > 0).length;
  int get bonused => rows.where((r) => r.bonusLabel != null).length;

  /// عنوانٌ يحمل تاريخه: الخادم يرفض عنواناً مستعملاً، والملف نفسه يصل
  /// كل شهر — فعنوانٌ ثابت يُسقط المزامنة الثانية.
  String defaultTitle(DateTime on) {
    final stamp = '${on.day}/${on.month}';
    return isUnnamed ? 'عرض مستورد $stamp' : 'عرض $company $stamp';
  }

  /// يجمع ما يصلح للعرض من صفوفٍ طُبِّقت — ما حمل خصماً أو بونصاً.
  static List<_OfferGroup> from(List<ImportRow> rows) {
    final byCompany = <String, List<ImportRow>>{};
    for (final r in rows) {
      final hasTerms = (r.discountPercentage ?? 0) > 0 || r.bonusLabel != null;
      if (!hasTerms) continue;
      byCompany.putIfAbsent(r.company?.trim() ?? '', () => []).add(r);
    }
    final out = byCompany.entries
        .map((e) => _OfferGroup(company: e.key, rows: e.value))
        .toList();
    // الأكثر بنوداً أولاً — وهو الأرجح أن يُنشَر.
    out.sort((a, b) => b.rows.length.compareTo(a.rows.length));
    return out;
  }
}

class _ReportView extends StatelessWidget {
  const _ReportView({required this.report, this.result});

  final ImportReport report;
  final ImportOffersResult? result;

  @override
  Widget build(BuildContext context) {
    final cs = context.colors;
    final tk = context.tokens;

    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.page,
        AppSpacing.xl,
        AppSpacing.page,
        AppSpacing.x3l,
      ),
      children: [
        Center(
          child: Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              color: tk.successSurface,
              shape: BoxShape.circle,
            ),
            child: Center(
              child: AppIcon(AppIcons.check, size: 28, color: tk.success),
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        Text(
          'تمّت المزامنة',
          textAlign: TextAlign.center,
          style: context.text.titleMedium,
        ),
        const SizedBox(height: AppSpacing.xl),
        _Stat(
          label: 'أصناف أُضيفت',
          value: report.added.length,
          tone: tk.success,
        ),
        _Stat(
          label: 'أسعار حُدِّثت',
          value: report.modified.length,
          tone: tk.info,
        ),
        if (report.skippedCount > 0)
          _Stat(
            label: 'بلا تغيير',
            value: report.skippedCount,
            tone: cs.onSurfaceVariant,
          ),
        if (report.failed.isNotEmpty)
          _Stat(label: 'تعذّرت', value: report.failed.length, tone: tk.danger),

        if (result != null) ...[
          const SizedBox(height: AppSpacing.xl),
          _OffersResultCard(result: result!),
        ],
      ],
    );
  }
}

class _OfferRow extends StatelessWidget {
  const _OfferRow({required this.group, required this.on, required this.onTap});

  final _OfferGroup group;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = context.colors;
    final tk = context.tokens;

    final facts = <String>[
      '${group.rows.length} بنداً',
      if (group.bonused > 0) '${group.bonused} ببونص',
      if (group.discounted > 0) '${group.discounted} بخصم',
    ];

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Material(
        color: cs.surface,
        borderRadius: BorderRadius.circular(AppRadius.sm),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppRadius.sm),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.sm,
              vertical: AppSpacing.sm,
            ),
            child: Row(
              children: [
                AppCheckbox(
                  selection: on ? AppCheckState.all : AppCheckState.none,
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        group.label,
                        style: context.text.bodyMedium,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        facts.join(' · '),
                        style: context.text.labelSmall?.copyWith(
                          color: tk.hint,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// نتيجة الإنشاء — ما نُشر وما تعذّر، فلا يبقى التعذّر صامتاً.
class _OffersResultCard extends StatelessWidget {
  const _OffersResultCard({required this.result});
  final ImportOffersResult result;

  @override
  Widget build(BuildContext context) {
    final tk = context.tokens;
    final ok = result.offers.length;
    final bad = result.failures.length;

    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: bad == 0 ? tk.successSurface : tk.warningSurface,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: bad == 0 ? tk.success : tk.warning),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              AppIcon(
                bad == 0 ? AppIcons.check : AppIcons.alertTriangle,
                size: 18,
                color: bad == 0 ? tk.success : tk.warning,
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  ok == 0
                      ? 'لم يُنشَر أي عرض'
                      : ok == 1
                      ? 'نُشر عرض واحد'
                      : 'نُشرت $ok عروض',
                  style: context.text.titleSmall?.copyWith(
                    color: bad == 0 ? tk.success : tk.warning,
                  ),
                ),
              ),
            ],
          ),
          if (bad > 0) ...[
            const SizedBox(height: AppSpacing.xs),
            for (final f in result.failures)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(
                  '• ${f.company}: ${f.message}',
                  style: context.text.labelSmall?.copyWith(color: tk.hint),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value, required this.tone});
  final String label;
  final int value;
  final Color tone;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpacing.sm),
    child: AppCard(
      child: Row(
        children: [
          Expanded(child: Text(label, style: context.text.bodyMedium)),
          Text(
            '$value',
            style: context.text.titleMedium?.copyWith(color: tone),
          ),
        ],
      ),
    ),
  );
}
