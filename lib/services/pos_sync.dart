import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'pos_cart.dart';
import 'pos_session.dart';
import 'pos_store.dart';
import 'pos_uuid.dart';

/// فشل مؤقت (لا إنترنت، انتهاء مهلة، جلسة منتهية): يبقى الأمر في الطابور ويُعاد لاحقاً.
class PosTransientException implements Exception {
  final String message;
  const PosTransientException(this.message);
  @override
  String toString() => 'PosTransientException($message)';
}

/// رفض منطقي من الخادم (صنف غير موجود، نقطة موقوفة...): لا فائدة من إعادة المحاولة.
class PosRejectedException implements Exception {
  final String message;
  const PosRejectedException(this.message);
  @override
  String toString() => 'PosRejectedException($message)';
}

/// منع البيع دون إنترنت بسبب انخفاض المخزون.
class PosOfflineBlockedException implements Exception {
  final String reason;
  const PosOfflineBlockedException(this.reason);
  @override
  String toString() => reason;
}

/// واجهة الاتصال بالخادم (حقيقية في التطبيق، ومزيفة في الاختبارات).
abstract class PosRemote {
  Future<dynamic> rpc(String fn, Map<String, Object?> params);
  Future<void> insertCustomer(Map<String, Object?> row);
  Future<List<Map<String, Object?>>> fetchProducts();
  Future<List<Map<String, Object?>>> fetchCustomers();
  Future<List<Map<String, Object?>>> fetchSales({int limit = 200});
}

class PosSaleOutcome {
  final String commandId;
  final String? saleNo;
  final bool queued;
  final double shortfall;
  const PosSaleOutcome(
      {required this.commandId, this.saleNo, required this.queued, this.shortfall = 0});
}

/// المزامنة: أوامر idempotent في طابور محلي تُرسل عند توفر الإنترنت.
class PosSync {
  PosSync(this.store, this.remote);

  final PosStore store;
  final PosRemote remote;

  final ValueNotifier<int> pending = ValueNotifier<int>(0);
  final ValueNotifier<DateTime?> lastSync = ValueNotifier<DateTime?>(null);

  bool _flushing = false;
  Timer? _timer;

  static PosSync? _instance;
  static PosSync? get current => _instance;
  static void install(PosSync sync) => _instance = sync;

  void startPeriodic({Duration every = const Duration(seconds: 45)}) {
    _timer?.cancel();
    _timer = Timer.periodic(every, (_) => unawaited(syncAll().catchError((_) {})));
    unawaited(syncAll().catchError((_) {}));
  }

  void stopPeriodic() {
    _timer?.cancel();
    _timer = null;
  }

  Future<void> _refreshPending() async => pending.value = await store.pendingCount();

  // ---------- إرسال الطابور ----------

  /// يرسل الأوامر المعلّقة بالترتيب. يتوقف عند أول فشل مؤقت. يرجع true إذا فرغ الطابور.
  Future<bool> flush() async {
    if (_flushing) return false;
    _flushing = true;
    try {
      for (final row in await store.pendingCommands()) {
        final id = row['command_uuid'] as String;
        final kind = row['kind'] as String;
        final payload = Map<String, Object?>.from(jsonDecode(row['payload'] as String) as Map);
        try {
          final result = await _send(kind, payload);
          await store.markSent(id, result);
          await _onSent(id, kind, payload, result);
        } on PosRejectedException catch (e) {
          await store.markFailed(id, e.message);
          if (kind == 'create_sale') await store.markSaleFailed(id, e.message);
        } on PosTransientException {
          await _refreshPending();
          return false;
        }
      }
      await _refreshPending();
      return true;
    } finally {
      _flushing = false;
    }
  }

  Future<Map<String, Object?>?> _send(String kind, Map<String, Object?> payload) async {
    if (kind == 'create_customer') {
      await remote.insertCustomer(payload);
      return null;
    }
    final res = await remote.rpc(kind, payload);
    return res is Map ? Map<String, Object?>.from(res) : null;
  }

  Future<void> _onSent(
      String id, String kind, Map<String, Object?> payload, Map<String, Object?>? result) async {
    if (kind == 'create_sale') {
      final shortfall = (result?['shortfall'] as num?)?.toDouble() ?? 0;
      await store.markSaleSynced(id, result?['sale_no'] as String?,
          note: shortfall > 0 ? 'عجز في المخزون: $shortfall' : null);
    } else if (kind == 'create_customer') {
      await store.markCustomerSynced(payload['id'] as String);
    }
  }

  // ---------- السحب من المركز ----------

  /// يسحب الأصناف والزبائن والمبيعات. لا يسحب إذا بقيت أوامر معلّقة حتى لا يمسح أثرها المحلي.
  Future<bool> pull() async {
    if (await store.pendingCount() > 0) return false;
    try {
      final products = await remote.fetchProducts();
      final customers = await remote.fetchCustomers();
      final sales = await remote.fetchSales();
      await store.replaceCatalog(products);
      await store.replaceCustomers(customers);
      await store.mergeRemoteSales(sales);
      lastSync.value = DateTime.now();
      return true;
    } on PosTransientException {
      return false;
    }
  }

  Future<void> syncAll() async {
    await _refreshPending();
    if (await flush()) await pull();
  }

  // ---------- العمليات ----------

  /// يضيف أمراً للطابور ويحاول إرساله فوراً (بلا قاعدة منع: للأدمن ومخزون الشراء).
  Future<void> enqueueAndTry(String kind, Map<String, Object?> payload, {String? commandId}) async {
    await store.enqueue(commandId ?? newUuid(), kind, payload);
    await _refreshPending();
    try {
      await flush();
    } catch (_) {}
  }

  /// بيع: يُرسل مباشرة إن توفر الإنترنت، وإلا يُحفظ في الطابور بشرط سياسة المنع دون إنترنت.
  Future<PosSaleOutcome> checkout({
    required PosSession session,
    required PosCart cart,
    String? posId,
    String? customerId,
    double? paid,
    String paymentMethod = 'cash',
  }) async {
    if (cart.isEmpty) throw ArgumentError('السلة فارغة');
    final total = cart.total;
    final paidAmount = paid ?? total;
    if (paidAmount < 0 || paidAmount > total) throw ArgumentError('المبلغ المدفوع غير صالح');
    if (paidAmount < total && customerId == null) {
      throw ArgumentError('اختر زبوناً للمبلغ غير المدفوع');
    }
    final pos = session.isSeller ? session.posId : posId;
    if (pos == null) throw ArgumentError('اختر نقطة البيع');

    final commandId = newUuid();
    final params = <String, Object?>{
      'p_shop': session.shopId,
      'p_command': commandId,
      'p_pos': pos,
      'p_customer': customerId,
      'p_payment': paymentMethod,
      'p_paid': paidAmount,
      'p_items': cart.toItems(),
    };
    // البيع المباشر (متصل) صارم: إن لم يكف المخزون يرفضه الخادم. أما المؤجَّل فيُقبل مع تسجيل العجز.
    final liveParams = {...params, 'p_allow_shortfall': false};
    final debt = double.parse((total - paidAmount).toStringAsFixed(2));

    Future<void> applyLocal({required bool synced, String? saleNo, double shortfall = 0}) async {
      for (final line in cart.lines) {
        await store.adjustStock(line.productId, -line.qty);
      }
      if (customerId != null && debt > 0) await store.adjustCustomerBalance(customerId, debt);
      await store.upsertSale({
        'id': commandId,
        'sale_no': saleNo,
        'total': total,
        'paid': paidAmount,
        'customer_id': customerId,
        'created_at': DateTime.now().toUtc().toIso8601String(),
        'synced': synced ? 1 : 0,
        'failed': 0,
        'note': shortfall > 0 ? 'عجز في المخزون: $shortfall' : null,
      });
    }

    try {
      final res = await remote.rpc('create_sale', liveParams);
      final map = res is Map ? Map<String, Object?>.from(res) : <String, Object?>{};
      final shortfall = (map['shortfall'] as num?)?.toDouble() ?? 0;
      await applyLocal(synced: true, saleNo: map['sale_no'] as String?, shortfall: shortfall);
      return PosSaleOutcome(
          commandId: commandId, saleNo: map['sale_no'] as String?, queued: false, shortfall: shortfall);
    } on PosTransientException {
      await primeOfflineInfo(cart);
      final reason = offlineBlockReason(cart, (id) => _cachedInfo[id]);
      if (reason != null) throw PosOfflineBlockedException(reason);
      await store.enqueue(commandId, 'create_sale', {...params, 'p_allow_shortfall': true});
      await applyLocal(synced: false);
      await _refreshPending();
      return PosSaleOutcome(commandId: commandId, queued: true);
    }
  }

  /// معلومات الأصناف المخزّنة للقرار دون إنترنت. تُحمَّل قبل الدفع.
  final Map<String, ({double stock, double minOffline})> _cachedInfo = {};

  Future<void> primeOfflineInfo(PosCart cart) async {
    _cachedInfo.clear();
    for (final line in cart.lines) {
      final row = await store.productById(line.productId);
      if (row == null) continue;
      _cachedInfo[line.productId] = (
        stock: (row['stock_qty'] as num?)?.toDouble() ?? 0,
        minOffline: (row['min_offline_stock'] as num?)?.toDouble() ?? 0,
      );
    }
  }

  /// تسديد دين زبون: يُرسل مباشرة أو يُحفظ في الطابور (مسموح دون إنترنت).
  Future<bool> recordPayment({
    required PosSession session,
    required String customerId,
    required double amount,
    String? posId,
    String method = 'cash',
  }) async {
    if (amount <= 0) throw ArgumentError('مبلغ غير صالح');
    final customer = await store.customerById(customerId);
    if (customer == null) throw StateError('الزبون غير موجود');
    if (amount > ((customer['balance'] as num?)?.toDouble() ?? 0) + 0.0001) {
      throw ArgumentError('المبلغ أكبر من الدين');
    }
    final pos = session.isSeller ? session.posId : posId;
    if (pos == null) throw ArgumentError('اختر نقطة البيع');
    final commandId = newUuid();
    final params = <String, Object?>{
      'p_shop': session.shopId,
      'p_command': commandId,
      'p_pos': pos,
      'p_customer': customerId,
      'p_amount': amount,
      'p_method': method,
    };
    try {
      await remote.rpc('record_payment', params);
      await store.adjustCustomerBalance(customerId, -amount);
      return true;
    } on PosTransientException {
      await store.enqueue(commandId, 'record_payment', params);
      await store.adjustCustomerBalance(customerId, -amount);
      await _refreshPending();
      return false;
    }
  }

  /// زبون جديد: يظهر فوراً محلياً ويُرسل عند توفر الإنترنت.
  Future<String> createCustomer({
    required PosSession session,
    required String userId,
    required String name,
    String phone = '',
  }) async {
    final id = newUuid();
    await store.addPendingCustomer(id, name.trim(), phone.trim());
    await enqueueAndTry('create_customer', {
      'id': id,
      'shop_id': session.shopId,
      'name': name.trim(),
      'phone': phone.trim(),
      'created_by': userId,
    }, commandId: id);
    return id;
  }
}
