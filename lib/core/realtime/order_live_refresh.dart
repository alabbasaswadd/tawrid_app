import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tawrid_app/core/realtime/conversation_hub.dart';

/// يُبقي شاشة الطلبيات حيّة بلا تحديثٍ يدوي.
///
/// ثلاثة أبواب لا واحد: الحدث الفوري هو الأصل؛ وعودة الاتصال تسدّ ما فات
/// أثناء انقطاعه؛ والجلب الدوري يعمل ما دامت القناة مقطوعة — فلا تختفي
/// طلبيةٌ خلف شبكةٍ تحجب المقابس الحيّة.
mixin OrderLiveRefresh<T extends ConsumerStatefulWidget> on ConsumerState<T> {
  static const _fallbackEvery = Duration(seconds: 30);

  final _liveSubs = <StreamSubscription<void>>[];
  Timer? _fallback;

  /// طلبيةٌ بعينها، أو null لكل الطلبيات.
  String? get liveOrderId => null;

  /// جلبٌ صامت: لا هيكل تحميل، ولا شاشة خطأ فوق بياناتٍ معروضة.
  Future<void> refreshOrders();

  @override
  void initState() {
    super.initState();
    final hub = ref.read(conversationHubProvider);
    _liveSubs
      ..add(
        hub.orders
            .where((e) => liveOrderId == null || e.orderId == liveOrderId)
            .listen((_) => _refresh()),
      )
      ..add(hub.onReconnected.listen((_) => _refresh()));
    _fallback = Timer.periodic(_fallbackEvery, (_) {
      if (!hub.isConnected) _refresh();
    });
  }

  void _refresh() {
    if (mounted) unawaited(refreshOrders());
  }

  @override
  void dispose() {
    for (final s in _liveSubs) {
      s.cancel();
    }
    _fallback?.cancel();
    super.dispose();
  }
}
