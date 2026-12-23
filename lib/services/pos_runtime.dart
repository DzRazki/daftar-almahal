import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../db/app_database.dart';
import 'pos_backend.dart';
import 'pos_session.dart';
import 'pos_snapshot.dart';
import 'pos_store.dart';
import 'pos_sync.dart';

/// الاتصال الحقيقي بخادم نقاط البيع، مع تصنيف الأخطاء إلى مؤقتة ومرفوضة.
class SupabasePosRemote implements PosRemote {
  SupabaseClient get _c => PosBackend.instance.client;
  static const _timeout = Duration(seconds: 10);

  Future<T> _guard<T>(Future<T> Function() action) async {
    try {
      return await action().timeout(_timeout);
    } on PostgrestException catch (e) {
      final code = e.code ?? '';
      // أخطاء الجلسة والبوابة مؤقتة. أما أخطاء القاعدة (P0001 وغيرها) فرفض منطقي.
      if (code.startsWith('PGRST3') || code == '401' || code == '503' || code == '502' || code == '504') {
        throw PosTransientException(e.message);
      }
      throw PosRejectedException(e.message);
    } on PosRejectedException {
      rethrow;
    } on PosTransientException {
      rethrow;
    } catch (e) {
      throw PosTransientException(e.toString());
    }
  }

  @override
  Future<dynamic> rpc(String fn, Map<String, Object?> params) =>
      _guard(() async => await _c.rpc(fn, params: params));

  @override
  Future<void> insertCustomer(Map<String, Object?> row) async {
    try {
      await _guard(() async {
        await _c.from('customers').insert(row);
      });
    } on PosRejectedException catch (e) {
      // الزبون موجود مسبقاً (إعادة إرسال): نجاح فعلي
      if (!e.message.toLowerCase().contains('duplicate')) rethrow;
    }
  }

  Future<List<Map<String, Object?>>> _all(String table, String columns,
      {String? filterIsNullColumn, String? orderBy}) async {
    final out = <Map<String, Object?>>[];
    var from = 0;
    const page = 1000;
    while (true) {
      final rows = await _guard(() async {
        var q = _c.from(table).select(columns);
        if (filterIsNullColumn != null) q = q.filter(filterIsNullColumn, 'is', null);
        final ordered = orderBy == null ? q : q.order(orderBy);
        return await ordered.range(from, from + page - 1);
      });
      for (final r in rows) {
        out.add(Map<String, Object?>.from(r));
      }
      if (rows.length < page) break;
      from += page;
    }
    return out;
  }

  @override
  Future<List<Map<String, Object?>>> fetchProducts() => _all(
      'products', 'id,name,barcode,sale_price,stock_qty,min_offline_stock,active',
      filterIsNullColumn: 'deleted_at', orderBy: 'name');

  @override
  Future<List<Map<String, Object?>>> fetchCustomers() => _all(
      'customers', 'id,name,phone,balance',
      filterIsNullColumn: 'deleted_at', orderBy: 'name');

  @override
  Future<List<Map<String, Object?>>> fetchSales({int limit = 200}) async {
    final rows = await _guard(() async => await _c
        .from('sales')
        .select('id,sale_no,total,paid,customer_id,created_at')
        .order('created_at', ascending: false)
        .limit(limit));
    return rows.map((r) => Map<String, Object?>.from(r)).toList();
  }
}

/// تشغيل المزامنة بعد تسجيل الدخول وإيقافها عند الخروج.
class PosRuntime {
  const PosRuntime._();

  static Future<PosSync> start() async {
    final existing = PosSync.current;
    if (existing != null) return existing;
    final store = await PosStore.instance;
    final sync = PosSync(store, SupabasePosRemote());
    PosSync.install(sync);
    sync.startPeriodic();
    return sync;
  }

  static void stop() => PosSync.current?.stopPeriodic();

  /// عند فتح التطبيق بجلسة محفوظة.
  static Future<void> startIfSignedIn() async {
    if (PosSessionStore.instance.session.value != null) {
      try {
        await start();
      } catch (_) {}
    }
  }

  /// بعد حفظ فاتورة شراء محلياً: يرسل المخزون الجديد إلى المركز (للأدمن فقط، ويُعاد لاحقاً عند انقطاع الإنترنت).
  static Future<void> afterPurchase(int invoiceId) async {
    final session = PosSessionStore.instance.session.value;
    if (session == null || !session.isAdmin) return;
    try {
      final sync = await start();
      final db = await AppDatabase.instance.database;
      await pushPurchaseToCenter(db, sync, session.shopId, invoiceId);
    } catch (_) {}
  }
}
