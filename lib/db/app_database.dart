import 'dart:convert';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import '../models/customer.dart';
import '../models/ledger_entry.dart';

class AppDatabase {
  AppDatabase._();
  static final AppDatabase instance = AppDatabase._();
  Database? _db;

  Future<Database> get database async {
    if (_db != null) return _db!;
    final root = await getDatabasesPath();
    _db = await openDatabase(
      p.join(root, 'daftar_almahal.db'),
      version: 2,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE customers(
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            name TEXT NOT NULL,
            phone TEXT NOT NULL DEFAULT '',
            note TEXT NOT NULL DEFAULT '',
            created_at TEXT NOT NULL
          )
        ''');
        await db.execute('''
          CREATE TABLE entries(
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            customer_id INTEGER NOT NULL,
            type TEXT NOT NULL CHECK(type IN ('debt','payment')),
            amount REAL NOT NULL CHECK(amount > 0),
            note TEXT NOT NULL DEFAULT '',
            created_at TEXT NOT NULL,
            FOREIGN KEY(customer_id) REFERENCES customers(id) ON DELETE CASCADE
          )
        ''');
        await db.execute('CREATE INDEX idx_entries_customer ON entries(customer_id)');
        await db.execute('CREATE INDEX idx_entries_date ON entries(created_at)');
        await _createBusinessTables(db);
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) await _createBusinessTables(db);
      },
      onConfigure: (db) async => db.execute('PRAGMA foreign_keys = ON'),
    );
    return _db!;
  }

  Future<void> _createBusinessTables(DatabaseExecutor db) async {
    await db.execute("""CREATE TABLE IF NOT EXISTS products(
      id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL,
      category TEXT NOT NULL DEFAULT '', barcode TEXT NOT NULL DEFAULT '',
      buy_price REAL NOT NULL DEFAULT 0 CHECK(buy_price >= 0),
      sell_price REAL NOT NULL DEFAULT 0 CHECK(sell_price >= 0),
      quantity REAL NOT NULL DEFAULT 0 CHECK(quantity >= 0),
      min_quantity REAL NOT NULL DEFAULT 0 CHECK(min_quantity >= 0),
      created_at TEXT NOT NULL, updated_at TEXT NOT NULL)""");
    await db.execute("""CREATE TABLE IF NOT EXISTS stock_movements(
      id INTEGER PRIMARY KEY AUTOINCREMENT, product_id INTEGER NOT NULL,
      type TEXT NOT NULL CHECK(type IN ('in','out')),
      quantity REAL NOT NULL CHECK(quantity > 0), note TEXT NOT NULL DEFAULT '',
      created_at TEXT NOT NULL,
      FOREIGN KEY(product_id) REFERENCES products(id) ON DELETE CASCADE)""");
    await db.execute("""CREATE TABLE IF NOT EXISTS expenses(
      id INTEGER PRIMARY KEY AUTOINCREMENT, title TEXT NOT NULL,
      category TEXT NOT NULL DEFAULT '', amount REAL NOT NULL CHECK(amount > 0),
      note TEXT NOT NULL DEFAULT '', created_at TEXT NOT NULL)""");
    await db.execute('CREATE INDEX IF NOT EXISTS idx_stock_product ON stock_movements(product_id)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_expenses_date ON expenses(created_at)');
  }

  Future<List<Map<String, Object?>>> getProducts({String query = ''}) async {
    final db = await database;
    return db.query('products',
      where: 'name LIKE ? OR category LIKE ? OR barcode LIKE ?',
      whereArgs: ['%$query%', '%$query%', '%$query%'],
      orderBy: 'name COLLATE NOCASE');
  }

  Future<int> saveProduct(Map<String, Object?> product) async {
    final db = await database;
    final now = DateTime.now().toIso8601String();
    final values = <String, Object?>{...product, 'updated_at': now};
    if (values['id'] == null) {
      values['created_at'] = now;
      return db.insert('products', values..remove('id'));
    }
    final id = values.remove('id') as int;
    await db.update('products', values, where: 'id=?', whereArgs: [id]);
    return id;
  }

  Future<void> adjustStock(int productId, String type, double quantity, String note) async {
    if (quantity <= 0 || (type != 'in' && type != 'out')) throw ArgumentError('حركة مخزون غير صالحة');
    final db = await database;
    await db.transaction((txn) async {
      final rows = await txn.query('products', where: 'id=?', whereArgs: [productId]);
      if (rows.isEmpty) throw StateError('المنتج غير موجود');
      final current = (rows.first['quantity'] as num).toDouble();
      if (type == 'out' && quantity > current) throw StateError('الكمية المطلوبة أكبر من المخزون المتوفر');
      final next = type == 'in' ? current + quantity : current - quantity;
      await txn.update('products', {'quantity': next, 'updated_at': DateTime.now().toIso8601String()},
        where: 'id=?', whereArgs: [productId]);
      await txn.insert('stock_movements', {'product_id': productId, 'type': type,
        'quantity': quantity, 'note': note, 'created_at': DateTime.now().toIso8601String()});
    });
  }

  Future<double> getExpensesTotal() async {
    final db = await database;
    final rows = await db.rawQuery('SELECT COALESCE(SUM(amount),0) total FROM expenses');
    return (rows.first['total'] as num).toDouble();
  }

  Future<List<Map<String, Object?>>> getExpenses() async {
    final db = await database;
    return db.query('expenses', orderBy: 'created_at DESC, id DESC');
  }

  Future<int> addExpense({required String title, required String category, required double amount, required String note}) async {
    final db = await database;
    return db.insert('expenses', {'title': title, 'category': category, 'amount': amount,
      'note': note, 'created_at': DateTime.now().toIso8601String()});
  }

  Future<void> deleteExpense(int id) async {
    final db = await database;
    await db.delete('expenses', where: 'id=?', whereArgs: [id]);
  }

  Future<List<Customer>> getCustomers({String query = ''}) async {
    final db = await database;
    final rows = await db.rawQuery('''
      SELECT c.*,
        COALESCE(SUM(CASE WHEN e.type='debt' THEN e.amount ELSE -e.amount END),0) AS balance,
        MAX(e.created_at) AS last_activity
      FROM customers c
      LEFT JOIN entries e ON e.customer_id=c.id
      WHERE c.name LIKE ? OR c.phone LIKE ?
      GROUP BY c.id
      ORDER BY c.name COLLATE NOCASE
    ''', ['%$query%', '%$query%']);
    return rows.map(Customer.fromMap).toList();
  }

  Future<Customer?> getCustomer(int id) async {
    final db = await database;
    final rows = await db.rawQuery('''
      SELECT c.*,
        COALESCE(SUM(CASE WHEN e.type='debt' THEN e.amount ELSE -e.amount END),0) AS balance,
        MAX(e.created_at) AS last_activity
      FROM customers c LEFT JOIN entries e ON e.customer_id=c.id
      WHERE c.id=? GROUP BY c.id
    ''', [id]);
    return rows.isEmpty ? null : Customer.fromMap(rows.first);
  }

  Future<int> addCustomer(Customer customer) async {
    final db = await database;
    return db.insert('customers', customer.toMap()..remove('id'));
  }

  Future<void> updateCustomer(Customer customer) async {
    if (customer.id == null) return;
    final db = await database;
    await db.update('customers', customer.toMap()..remove('id'),
        where: 'id=?', whereArgs: [customer.id]);
  }

  Future<void> deleteCustomer(int id) async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.delete('entries', where: 'customer_id=?', whereArgs: [id]);
      await txn.delete('customers', where: 'id=?', whereArgs: [id]);
    });
  }

  Future<List<LedgerEntry>> getEntries(int customerId) async {
    final db = await database;
    final rows = await db.query('entries',
        where: 'customer_id=?', whereArgs: [customerId],
        orderBy: 'created_at DESC, id DESC');
    return rows.map(LedgerEntry.fromMap).toList();
  }

  Future<int> addEntry(LedgerEntry entry) async {
    final db = await database;
    return db.insert('entries', entry.toMap()..remove('id'));
  }

  Future<void> updateEntry(LedgerEntry entry) async {
    if (entry.id == null) return;
    final db = await database;
    await db.update('entries', entry.toMap()..remove('id'),
        where: 'id=?', whereArgs: [entry.id]);
  }

  Future<void> deleteEntry(int id) async {
    final db = await database;
    await db.delete('entries', where: 'id=?', whereArgs: [id]);
  }

  Future<double> getTotalDebt() async {
    final db = await database;
    final rows = await db.rawQuery('''
      SELECT COALESCE(SUM(CASE WHEN type='debt' THEN amount ELSE -amount END),0) total
      FROM entries
    ''');
    return (rows.first['total'] as num).toDouble();
  }

  Future<double> getCollectedToday() async {
    final db = await database;
    final now = DateTime.now();
    final start = DateTime(now.year, now.month, now.day).toIso8601String();
    final end = DateTime(now.year, now.month, now.day + 1).toIso8601String();
    final rows = await db.rawQuery('''
      SELECT COALESCE(SUM(amount),0) total FROM entries
      WHERE type='payment' AND created_at>=? AND created_at<?
    ''', [start, end]);
    return (rows.first['total'] as num).toDouble();
  }


  Future<Map<String, Object?>> getMonthlyTotals(DateTime month) async {
    final db = await database;
    final start = DateTime(month.year, month.month, 1).toIso8601String();
    final end = DateTime(month.year, month.month + 1, 1).toIso8601String();
    final rows = await db.rawQuery('''
      SELECT
        COALESCE(SUM(CASE WHEN type='debt' THEN amount ELSE 0 END), 0) AS debts,
        COALESCE(SUM(CASE WHEN type='payment' THEN amount ELSE 0 END), 0) AS payments,
        COUNT(*) AS operations
      FROM entries
      WHERE created_at >= ? AND created_at < ?
    ''', [start, end]);
    return rows.first;
  }

  Future<List<Map<String, Object?>>> getMonthlyEntries(DateTime month) async {
    final db = await database;
    final start = DateTime(month.year, month.month, 1).toIso8601String();
    final end = DateTime(month.year, month.month + 1, 1).toIso8601String();
    return db.rawQuery('''
      SELECT e.*, c.name AS customer_name
      FROM entries e
      INNER JOIN customers c ON c.id = e.customer_id
      WHERE e.created_at >= ? AND e.created_at < ?
      ORDER BY e.created_at DESC, e.id DESC
    ''', [start, end]);
  }

  Future<Map<String, dynamic>> exportData() async {
    final db = await database;
    final customers = await db.query('customers', orderBy: 'id');
    final entries = await db.query('entries', orderBy: 'id');
    return {
      'format': 'daftar-almahal-backup',
      'version': 2,
      'created_at': DateTime.now().toIso8601String(),
      'customers': customers,
      'entries': entries,
      'products': await db.query('products', orderBy: 'id'),
      'stock_movements': await db.query('stock_movements', orderBy: 'id'),
      'expenses': await db.query('expenses', orderBy: 'id'),
    };
  }

  Future<void> importData(String jsonText) async {
    final decoded = jsonDecode(jsonText);
    if (decoded is! Map || decoded['format'] != 'daftar-almahal-backup' ||
        (decoded['version'] != 1 && decoded['version'] != 2) || decoded['customers'] is! List ||
        decoded['entries'] is! List) {
      throw const FormatException('ملف النسخة الاحتياطية غير صالح.');
    }
    final db = await database;
    await db.transaction((txn) async {
      await txn.delete('entries');
      await txn.delete('customers');
      for (final item in decoded['customers'] as List) {
        await txn.insert('customers', Map<String, Object?>.from(item as Map));
      }
      for (final item in decoded['entries'] as List) {
        await txn.insert('entries', Map<String, Object?>.from(item as Map));
      }
      await txn.delete('stock_movements');
      await txn.delete('products');
      await txn.delete('expenses');
      if (decoded['version'] == 2) {
        for (final item in (decoded['products'] as List? ?? [])) { await txn.insert('products', Map<String, Object?>.from(item as Map)); }
        for (final item in (decoded['stock_movements'] as List? ?? [])) { await txn.insert('stock_movements', Map<String, Object?>.from(item as Map)); }
        for (final item in (decoded['expenses'] as List? ?? [])) { await txn.insert('expenses', Map<String, Object?>.from(item as Map)); }
      }
    });
  }
}
