import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

/// قاعدة محلية مستقلة (pos_data.db) لوضع نقاط البيع: نسخة الأصناف والزبائن، وطابور الأوامر،
/// ومبيعات النقطة. منفصلة عن قاعدة المتجر الأساسية فلا تمسّ بياناتها أبداً.
class PosStore {
  PosStore._(this._db);
  final Database _db;

  static PosStore? _instance;

  static Future<PosStore> get instance async {
    final existing = _instance;
    if (existing != null) return existing;
    final path = p.join(await getDatabasesPath(), 'pos_data.db');
    return _instance = await openAt(path);
  }

  static Future<PosStore> openAt(String path) async =>
      PosStore._(await openDatabase(path, version: 1, onCreate: _create));

  static Future<void> _create(Database db, int version) async {
    await db.execute('''CREATE TABLE pos_catalog(
      id TEXT PRIMARY KEY, name TEXT NOT NULL, barcode TEXT,
      sale_price REAL NOT NULL DEFAULT 0, stock_qty REAL NOT NULL DEFAULT 0,
      min_offline_stock REAL NOT NULL DEFAULT 0, active INTEGER NOT NULL DEFAULT 1)''');
    await db.execute('CREATE INDEX idx_pos_catalog_barcode ON pos_catalog(barcode)');
    await db.execute('''CREATE TABLE pos_customers(
      id TEXT PRIMARY KEY, name TEXT NOT NULL, phone TEXT,
      balance REAL NOT NULL DEFAULT 0, pending INTEGER NOT NULL DEFAULT 0)''');
    await db.execute('''CREATE TABLE pos_outbox(
      command_uuid TEXT PRIMARY KEY, kind TEXT NOT NULL, payload TEXT NOT NULL,
      status TEXT NOT NULL DEFAULT 'pending', error TEXT, result TEXT,
      created_at TEXT NOT NULL, sent_at TEXT)''');
    await db.execute('''CREATE TABLE pos_sales(
      id TEXT PRIMARY KEY, sale_no TEXT, total REAL NOT NULL, paid REAL NOT NULL,
      customer_id TEXT, created_at TEXT NOT NULL, synced INTEGER NOT NULL DEFAULT 0,
      failed INTEGER NOT NULL DEFAULT 0, note TEXT)''');
  }

  Future<void> close() => _db.close();

  /// يمسح كل بيانات الحساب المحلية. المبيعات/الأوامر التي لم تُرسل بعد تُحفظ أولاً في ملف
  /// استرداد بجانب قاعدة البيانات حتى لا تضيع بصمت.
  Future<void> clearAll() async {
    final unsent = await _db.query('pos_outbox', where: "status != 'sent'");
    if (unsent.isNotEmpty && _db.path != inMemoryDatabasePath) {
      try {
        final file = File(p.join(p.dirname(_db.path),
            'pos_unsent_before_logout_${DateTime.now().millisecondsSinceEpoch}.json'));
        await file.writeAsString(jsonEncode(unsent), flush: true);
      } catch (_) {
        return; // لا نمسح إن تعذّر حفظ نسخة الاسترداد
      }
    }
    await _db.transaction((txn) async {
      for (final table in ['pos_catalog', 'pos_customers', 'pos_outbox', 'pos_sales']) {
        await txn.delete(table);
      }
    });
  }

  // ---------- الأصناف ----------
  Future<void> replaceCatalog(List<Map<String, Object?>> rows) async {
    await _db.transaction((txn) async {
      await txn.delete('pos_catalog');
      final batch = txn.batch();
      for (final r in rows) {
        batch.insert('pos_catalog', {
          'id': r['id'],
          'name': r['name'],
          'barcode': r['barcode'],
          'sale_price': (r['sale_price'] as num?)?.toDouble() ?? 0,
          'stock_qty': (r['stock_qty'] as num?)?.toDouble() ?? 0,
          'min_offline_stock': (r['min_offline_stock'] as num?)?.toDouble() ?? 0,
          'active': r['active'] == false ? 0 : 1,
        }, conflictAlgorithm: ConflictAlgorithm.replace);
      }
      await batch.commit(noResult: true);
    });
  }

  Future<List<Map<String, Object?>>> searchProducts(String query, {int limit = 60}) {
    final q = query.trim();
    if (q.isEmpty) {
      return _db.query('pos_catalog', where: 'active=1', orderBy: 'name', limit: limit);
    }
    return _db.query('pos_catalog',
        where: 'active=1 AND (name LIKE ? OR barcode LIKE ?)',
        whereArgs: ['%$q%', '%$q%'],
        orderBy: 'name',
        limit: limit);
  }

  Future<Map<String, Object?>?> productByBarcode(String code) async {
    final rows = await _db.query('pos_catalog',
        where: 'active=1 AND barcode=?', whereArgs: [code.trim()], limit: 1);
    return rows.isEmpty ? null : rows.first;
  }

  Future<Map<String, Object?>?> productById(String id) async {
    final rows = await _db.query('pos_catalog', where: 'id=?', whereArgs: [id], limit: 1);
    return rows.isEmpty ? null : rows.first;
  }

  Future<int> catalogCount() async =>
      Sqflite.firstIntValue(await _db.rawQuery('SELECT COUNT(*) FROM pos_catalog')) ?? 0;

  /// خصم محلي فوري من المخزون المخزّن مؤقتاً (يصحّحه السحب التالي من المركز).
  Future<void> adjustStock(String productId, double delta) => _db.rawUpdate(
      'UPDATE pos_catalog SET stock_qty = stock_qty + ? WHERE id = ?', [delta, productId]);

  // ---------- الزبائن ----------
  Future<void> replaceCustomers(List<Map<String, Object?>> rows) async {
    await _db.transaction((txn) async {
      await txn.delete('pos_customers', where: 'pending=0');
      final batch = txn.batch();
      for (final r in rows) {
        batch.insert('pos_customers', {
          'id': r['id'],
          'name': r['name'],
          'phone': r['phone'],
          'balance': (r['balance'] as num?)?.toDouble() ?? 0,
          'pending': 0,
        }, conflictAlgorithm: ConflictAlgorithm.replace);
      }
      await batch.commit(noResult: true);
    });
  }

  Future<void> addPendingCustomer(String id, String name, String phone) => _db.insert(
      'pos_customers', {'id': id, 'name': name, 'phone': phone, 'balance': 0, 'pending': 1},
      conflictAlgorithm: ConflictAlgorithm.replace);

  Future<void> markCustomerSynced(String id) =>
      _db.update('pos_customers', {'pending': 0}, where: 'id=?', whereArgs: [id]);

  Future<void> adjustCustomerBalance(String id, double delta) => _db.rawUpdate(
      'UPDATE pos_customers SET balance = balance + ? WHERE id = ?', [delta, id]);

  Future<List<Map<String, Object?>>> searchCustomers(String query, {int limit = 100}) {
    final q = query.trim();
    if (q.isEmpty) return _db.query('pos_customers', orderBy: 'name', limit: limit);
    return _db.query('pos_customers',
        where: 'name LIKE ? OR phone LIKE ?',
        whereArgs: ['%$q%', '%$q%'],
        orderBy: 'name',
        limit: limit);
  }

  Future<Map<String, Object?>?> customerById(String id) async {
    final rows = await _db.query('pos_customers', where: 'id=?', whereArgs: [id], limit: 1);
    return rows.isEmpty ? null : rows.first;
  }

  // ---------- طابور الأوامر ----------
  Future<void> enqueue(String commandUuid, String kind, Map<String, Object?> payload) =>
      _db.insert(
          'pos_outbox',
          {
            'command_uuid': commandUuid,
            'kind': kind,
            'payload': jsonEncode(payload),
            'status': 'pending',
            'created_at': DateTime.now().toUtc().toIso8601String(),
          },
          conflictAlgorithm: ConflictAlgorithm.ignore);

  Future<List<Map<String, Object?>>> pendingCommands() =>
      _db.query('pos_outbox', where: "status='pending'", orderBy: 'created_at, rowid');

  Future<List<Map<String, Object?>>> failedCommands() =>
      _db.query('pos_outbox', where: "status='failed'", orderBy: 'created_at, rowid');

  Future<int> pendingCount() async =>
      Sqflite.firstIntValue(
          await _db.rawQuery("SELECT COUNT(*) FROM pos_outbox WHERE status='pending'")) ??
      0;

  Future<void> markSent(String commandUuid, Map<String, Object?>? result) => _db.update(
      'pos_outbox',
      {
        'status': 'sent',
        'result': result == null ? null : jsonEncode(result),
        'sent_at': DateTime.now().toUtc().toIso8601String(),
        'error': null,
      },
      where: 'command_uuid=?',
      whereArgs: [commandUuid]);

  Future<void> markFailed(String commandUuid, String error) => _db.update(
      'pos_outbox', {'status': 'failed', 'error': error},
      where: 'command_uuid=?', whereArgs: [commandUuid]);

  // ---------- مبيعات النقطة ----------
  Future<void> upsertSale(Map<String, Object?> sale) =>
      _db.insert('pos_sales', sale, conflictAlgorithm: ConflictAlgorithm.replace);

  Future<void> markSaleSynced(String id, String? saleNo, {String? note}) => _db.update(
      'pos_sales', {'synced': 1, 'failed': 0, 'sale_no': saleNo, 'note': note},
      where: 'id=?', whereArgs: [id]);

  Future<void> markSaleFailed(String id, String reason) => _db.update(
      'pos_sales', {'failed': 1, 'note': reason}, where: 'id=?', whereArgs: [id]);

  Future<List<Map<String, Object?>>> listSales({int limit = 200}) =>
      _db.query('pos_sales', orderBy: 'created_at DESC', limit: limit);

  /// يستبدل المبيعات المتزامنة بما في المركز، ويُبقي غير المتزامنة والفاشلة.
  Future<void> mergeRemoteSales(List<Map<String, Object?>> rows) async {
    await _db.transaction((txn) async {
      for (final r in rows) {
        await txn.insert(
            'pos_sales',
            {
              'id': r['id'],
              'sale_no': r['sale_no'],
              'total': (r['total'] as num?)?.toDouble() ?? 0,
              'paid': (r['paid'] as num?)?.toDouble() ?? 0,
              'customer_id': r['customer_id'],
              'created_at': r['created_at'],
              'synced': 1,
              'failed': 0,
            },
            conflictAlgorithm: ConflictAlgorithm.replace);
      }
    });
  }
}
