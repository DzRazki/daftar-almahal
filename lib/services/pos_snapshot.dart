import 'package:sqflite/sqflite.dart';

import '../db/app_database.dart';
import 'pos_sync.dart';
import 'pos_uuid.dart';

/// لقطة من بيانات المتجر المحلية لرفعها إلى المركز مرة واحدة (بمعاينة قبل الإرسال).
class LocalSnapshot {
  final List<Map<String, Object?>> products;
  final List<Map<String, Object?>> customers;
  const LocalSnapshot(this.products, this.customers);

  double get stockQty =>
      products.fold<double>(0, (s, p) => s + ((p['quantity'] as num?)?.toDouble() ?? 0));
  double get balances =>
      customers.fold<double>(0, (s, c) => s + ((c['balance'] as num?)?.toDouble() ?? 0));
}

String? _dateOnly(Object? v) {
  final s = (v as String?)?.trim() ?? '';
  return s.length >= 10 ? s.substring(0, 10) : null;
}

bool _uuidsGenerated = false;

/// بعد توليد معرّفات جديدة تُحفظ نسخة محلية وتُرفع، كي لا تتغير المعرّفات بعد أي استعادة.
Future<void> _backupIfUuidsGenerated() async {
  if (!_uuidsGenerated) return;
  _uuidsGenerated = false;
  await AppDatabase.instance.refreshBackupAfterExternalWrite();
}

/// يضمن وجود معرّف ثابت حتى للسجلات القديمة التي أُنشئت قبل تفعيل المزامنة.
Future<void> _ensureSyncUuids(DatabaseExecutor db, String table) async {
  final missing = await db.rawQuery(
    'SELECT id FROM "$table" WHERE sync_uuid IS NULL OR trim(sync_uuid)=?',
    [''],
  );
  if (missing.isNotEmpty) _uuidsGenerated = true;
  for (final row in missing) {
    await db.update(
      table,
      {'sync_uuid': newUuid()},
      where: 'id=? AND (sync_uuid IS NULL OR trim(sync_uuid)=?)',
      whereArgs: [row['id'], ''],
    );
  }
}

/// يبني اللقطة من قاعدة المتجر. المعرّف السحابي = sync_uuid المحلي.
Future<LocalSnapshot> buildLocalSnapshot(DatabaseExecutor db) async {
  await _ensureSyncUuids(db, 'products');
  await _ensureSyncUuids(db, 'customers');
  await _backupIfUuidsGenerated();
  final batches = await db.rawQuery(
      'SELECT product_id, remaining_quantity, unit_cost, expiry_date FROM stock_batches WHERE remaining_quantity > 0');
  final byProduct = <int, List<Map<String, Object?>>>{};
  for (final b in batches) {
    byProduct.putIfAbsent(b['product_id'] as int, () => []).add({
      'qty': (b['remaining_quantity'] as num).toDouble(),
      'unit_cost': (b['unit_cost'] as num).toDouble(),
      'expiry_date': _dateOnly(b['expiry_date']),
    });
  }
  final productRows = await db.rawQuery(
      'SELECT id, sync_uuid, name, barcode, buy_price, sell_price, quantity, '
      'COALESCE(is_archived, 0) AS archived FROM products WHERE sync_uuid IS NOT NULL');
  final products = productRows
      .map((r) => <String, Object?>{
            'id': r['sync_uuid'],
            'name': r['name'],
            'barcode': (r['barcode'] as String?)?.isEmpty ?? true ? null : r['barcode'],
            'sale_price': (r['sell_price'] as num).toDouble(),
            'buy_price': (r['buy_price'] as num).toDouble(),
            'quantity': (r['quantity'] as num).toDouble(),
            'active': (r['archived'] as num) == 0,
            'batches': byProduct[r['id'] as int] ?? const [],
          })
      .toList();
  final customerRows = await db.rawQuery(
      "SELECT c.sync_uuid, c.name, c.phone, "
      "COALESCE(SUM(CASE WHEN e.type='debt' THEN e.amount ELSE -e.amount END), 0) AS balance "
      'FROM customers c LEFT JOIN entries e ON e.customer_id = c.id '
      'WHERE c.sync_uuid IS NOT NULL GROUP BY c.id');
  final customers = customerRows
      .map((r) => <String, Object?>{
            'id': r['sync_uuid'],
            'name': r['name'],
            'phone': (r['phone'] as String?)?.isEmpty ?? true ? null : r['phone'],
            'balance': (r['balance'] as num).toDouble(),
          })
      .toList();
  return LocalSnapshot(products, customers);
}

class UploadReport {
  int productsNew = 0, productsUpdated = 0, customersNew = 0, customersUpdated = 0;
  double stockAdded = 0, balanceAdded = 0;
  Map<String, Object?> centerTotals = const {};
}

/// يرفع اللقطة على دفعات. كل دفعة أمر idempotent، وإعادة الرفع لا تمسّ المخزون المركزي لأي صنف موجود.
Future<UploadReport> uploadSnapshot(
  PosRemote remote,
  String shopId,
  LocalSnapshot snapshot, {
  int chunkSize = 150,
  void Function(int done, int total)? onProgress,
}) async {
  final report = UploadReport();
  final total = snapshot.products.length + snapshot.customers.length;
  var done = 0;

  Future<void> send(List<Map<String, Object?>> products, List<Map<String, Object?>> customers) async {
    final res = await remote.rpc('import_snapshot', {
      'p_shop': shopId,
      'p_command': newUuid(),
      'p_payload': {'products': products, 'customers': customers},
    }) as Map;
    report.productsNew += (res['products_new'] as num).toInt();
    report.productsUpdated += (res['products_updated'] as num).toInt();
    report.customersNew += (res['customers_new'] as num).toInt();
    report.customersUpdated += (res['customers_updated'] as num).toInt();
    report.stockAdded += (res['stock_added'] as num).toDouble();
    report.balanceAdded += (res['balance_added'] as num).toDouble();
    done += products.length + customers.length;
    onProgress?.call(done, total);
  }

  for (var i = 0; i < snapshot.products.length; i += chunkSize) {
    final end = i + chunkSize > snapshot.products.length ? snapshot.products.length : i + chunkSize;
    await send(snapshot.products.sublist(i, end), const []);
  }
  for (var i = 0; i < snapshot.customers.length; i += chunkSize * 2) {
    final end =
        i + chunkSize * 2 > snapshot.customers.length ? snapshot.customers.length : i + chunkSize * 2;
    await send(const [], snapshot.customers.sublist(i, end));
  }
  final totals = await remote.rpc('shop_totals', {'p_shop': shopId});
  report.centerTotals = Map<String, Object?>.from(totals as Map);
  return report;
}

/// بعد حفظ فاتورة شراء محلياً: يرسل تعريف كل صنف ثم استلام الدفعة إلى المركز.
/// معرّف أمر الاستلام = sync_uuid للدفعة، فلا يتضاعف المخزون مهما أعيد الإرسال.
Future<void> pushPurchaseToCenter(
  DatabaseExecutor db,
  PosSync sync,
  String shopId,
  int invoiceId,
) async {
  await _ensureSyncUuids(db, 'stock_batches');
  await _ensureSyncUuids(db, 'products');
  await _backupIfUuidsGenerated();
  final rows = await db.rawQuery(
      'SELECT b.sync_uuid AS batch_uuid, b.original_quantity AS qty, b.unit_cost AS unit_cost, '
      'b.expiry_date AS expiry, p.sync_uuid AS product_uuid, p.name AS name, p.barcode AS barcode, '
      'p.sell_price AS sell_price, p.buy_price AS buy_price '
      'FROM stock_batches b JOIN purchase_items i ON i.id = b.purchase_item_id '
      'JOIN products p ON p.id = b.product_id WHERE i.invoice_id = ?',
      [invoiceId]);
  final defined = <String>{};
  for (final r in rows) {
    final productId = r['product_uuid'] as String?;
    final batchId = r['batch_uuid'] as String?;
    if (productId == null || batchId == null) continue;
    if (defined.add(productId)) {
      await sync.enqueueAndTry('import_snapshot', {
        'p_shop': shopId,
        'p_command': newUuid(),
        'p_payload': {
          'products': [
            {
              'id': productId,
              'name': r['name'],
              'barcode': (r['barcode'] as String?)?.isEmpty ?? true ? null : r['barcode'],
              'sale_price': (r['sell_price'] as num).toDouble(),
              'buy_price': (r['buy_price'] as num).toDouble(),
              'quantity': 0,
            }
          ],
        },
      });
    }
    await sync.enqueueAndTry('receive_stock', {
      'p_shop': shopId,
      'p_command': batchId,
      'p_product': productId,
      'p_qty': (r['qty'] as num).toDouble(),
      'p_unit_cost': (r['unit_cost'] as num).toDouble(),
      'p_expiry': _dateOnly(r['expiry']),
      'p_ref': 'purchase:$invoiceId',
    }, commandId: batchId);
  }
}
