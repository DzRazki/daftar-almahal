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
      version: 1,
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
      },
      onConfigure: (db) async => db.execute('PRAGMA foreign_keys = ON'),
    );
    return _db!;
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
      'version': 1,
      'created_at': DateTime.now().toIso8601String(),
      'customers': customers,
      'entries': entries,
    };
  }

  Future<void> importData(String jsonText) async {
    final decoded = jsonDecode(jsonText);
    if (decoded is! Map || decoded['format'] != 'daftar-almahal-backup' ||
        decoded['version'] != 1 || decoded['customers'] is! List ||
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
    });
  }
}
