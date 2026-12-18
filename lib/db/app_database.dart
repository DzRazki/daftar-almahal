import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import '../models/customer.dart';
import '../models/ledger_entry.dart';
import '../services/cloud_backup_service.dart';

class AppDatabase {
  AppDatabase._();
  static final AppDatabase instance = AppDatabase._();
  Database? _db;
  bool _autoBackupRunning = false;
  bool _autoBackupPending = false;
  bool _autoBackupInitialized = false;

  /// Refreshes one local backup using a validated temporary file and atomic rename.
  /// A failed refresh never deletes or overwrites the last known-good backup.
  Future<void> _refreshAutomaticBackup() async {
    if (_autoBackupRunning) {
      _autoBackupPending = true;
      return;
    }
    _autoBackupRunning = true;
    try {
      do {
        _autoBackupPending = false;
        await _writeAutomaticBackupSnapshot();
      } while (_autoBackupPending);
    } finally {
      _autoBackupRunning = false;
    }
  }

  Future<void> _writeAutomaticBackupSnapshot() async {
    File? temporary;
    try {
      final db = await database;
      final directory = await getDatabasesPath();
      final target = File(p.join(directory, 'daftar-almahal-auto-backup.json'));
      temporary = File(p.join(directory, 'daftar-almahal-auto-backup.tmp'));
      final snapshot = await exportData();
      final encoded = jsonEncode(snapshot);
      final decoded = jsonDecode(encoded);
      if (decoded is! Map) throw const FormatException('Invalid automatic backup snapshot');
      await _validateBackup(decoded, db);
      await temporary.writeAsString(encoded, flush: true);
      final check = jsonDecode(await temporary.readAsString());
      if (check is! Map || check['format'] != 'daftar-almahal-backup' ||
          check['version'] != 13) {
        throw const FormatException('Automatic backup verification failed');
      }
      await _validateBackup(check, db);
      // On Android, rename within the same directory atomically replaces the old file.
      await temporary.rename(target.path);
      // Keep the local backup authoritative; cloud upload is best-effort and
      // always targets the single account-owned automatic-backup.json object.
      unawaited(CloudBackupService.instance.uploadLatestAutomaticBackup().catchError((_) => false));
    } catch (error, stack) {
      stderr.writeln('Automatic backup refresh failed: $error\n$stack');
      if (temporary != null && await temporary.exists()) {
        try { await temporary.delete(); } catch (_) {}
      }
    }
  }

  Future<bool> hasAutomaticBackup() async {
    final directory = await getDatabasesPath();
    return File(p.join(directory, 'daftar-almahal-auto-backup.json')).exists();
  }

  /// Returns metadata for the private automatic backup without exposing its contents.
  Future<Map<String, Object?>> getAutomaticBackupInfo() async {
    final directory = await getDatabasesPath();
    final file = File(p.join(directory, 'daftar-almahal-auto-backup.json'));
    if (!await file.exists()) {
      return <String, Object?>{'exists': false, 'path': file.path};
    }
    final stat = await file.stat();
    DateTime? createdAt;
    try {
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is Map && decoded['created_at'] is String) {
        createdAt = DateTime.tryParse(decoded['created_at'] as String);
      }
    } catch (_) {
      // Metadata remains available even if the backup needs recovery.
    }
    return <String, Object?>{
      'exists': true,
      'path': file.path,
      'size': stat.size,
      'modified': stat.modified,
      'created_at': createdAt,
    };
  }

  /// Copies the automatic backup to a temporary shareable file; the private
  /// automatic backup remains untouched.
  Future<File> createAutomaticBackupShareCopy() async {
    final directory = await getDatabasesPath();
    final source = File(p.join(directory, 'daftar-almahal-auto-backup.json'));
    if (!await source.exists()) {
      throw StateError('لا توجد نسخة احتياطية تلقائية حالياً');
    }
    final tempDirectory = await Directory.systemTemp.createTemp('metjari_backup_');
    final copy = File(p.join(tempDirectory.path, 'metjari-automatic-backup.json'));
    await source.copy(copy.path);
    return copy;
  }

  Future<Database> get database async {
    if (_db != null) return _db!;
    final root = await getDatabasesPath();
    _db = await openDatabase(
      p.join(root, 'daftar_almahal.db'),
      version: 14,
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
        await _createProductArchive(db);
        await _createSalesTables(db);
        await _createSupplierTables(db);
        await _createPurchasingTables(db);
        await _createSupplierReturnSettlements(db);
        await _createSupplierReturnCashRefunds(db);
        await _createSaleBatchAllocations(db);
        await _createStoreProfile(db);
        await _createInvoiceStoreSnapshots(db);
        await _createSalesTaxFields(db);
        await _createSupplierProfileFields(db);
        await _createPurchaseTaxFields(db);
        await _createSyncInfrastructure(db);
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) await _createBusinessTables(db);
        if (oldVersion < 3) await _createSalesTables(db);
        if (oldVersion < 4) await _createSupplierTables(db);
        if (oldVersion < 5) await _createPurchasingTables(db);
        if (oldVersion < 6) await _createSupplierReturnSettlements(db);
        if (oldVersion < 7) await _createSaleBatchAllocations(db);
        if (oldVersion < 8) await _createSupplierReturnCashRefunds(db);
        if (oldVersion < 9) await _createProductArchive(db);
        if (oldVersion < 10) await _createStoreProfile(db);
        if (oldVersion < 11) await _createInvoiceStoreSnapshots(db);
        if (oldVersion < 12) {
          await _createSalesTaxFields(db);
          await _createSupplierProfileFields(db);
        }
        if (oldVersion < 13) await _createPurchaseTaxFields(db);
        if (oldVersion < 14) await _createSyncInfrastructure(db);
      },
      onConfigure: (db) async => db.execute('PRAGMA foreign_keys = ON'),
    );
    if (!_autoBackupInitialized) {
      _autoBackupInitialized = true;
      await _refreshAutomaticBackup();
    }
    return _db!;
  }

  static const List<String> _syncEntityTables = <String>[
    'customers', 'entries', 'products', 'stock_movements', 'expenses',
    'sales', 'sale_items', 'suppliers', 'supplier_entries',
    'purchase_invoices', 'purchase_items', 'stock_batches',
    'purchase_payments', 'supplier_returns', 'supplier_return_items',
    'inventory_adjustments', 'expiry_settings',
    'supplier_return_settlements', 'supplier_return_cash_refunds',
    'sale_item_batch_allocations', 'store_profile',
  ];

  /// Adds stable row identities and a transactional local outbox.
  /// No network requests are made here; all writes remain local-first.
  Future<void> _createSyncInfrastructure(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS sync_outbox(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        entity TEXT NOT NULL,
        record_uuid TEXT NOT NULL,
        operation TEXT NOT NULL CHECK(operation IN ('upsert','delete')),
        payload TEXT NOT NULL,
        created_at TEXT NOT NULL,
        attempts INTEGER NOT NULL DEFAULT 0,
        last_error TEXT NOT NULL DEFAULT ''
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS sync_config(
        key TEXT PRIMARY KEY,
        value TEXT NOT NULL
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_sync_outbox_created ON sync_outbox(created_at, id)',
    );

    const uuidSql = "lower(hex(randomblob(4))) || '-' || "
        "lower(hex(randomblob(2))) || '-4' || "
        "substr(lower(hex(randomblob(2))), 2) || '-' || "
        "substr('89ab', abs(random()) % 4 + 1, 1) || "
        "substr(lower(hex(randomblob(2))), 2) || '-' || "
        "lower(hex(randomblob(6)))";

    for (final table in _syncEntityTables) {
      final schema = await db.rawQuery('PRAGMA table_info("$table")');
      if (schema.isEmpty) {
        throw StateError('Sync entity table is missing: $table');
      }
      final names = schema.map((column) => column['name'] as String).toSet();
      if (!names.contains('id')) {
        throw StateError('Sync entity table has no id column: $table');
      }
      if (!names.contains('sync_uuid')) {
        await db.execute('ALTER TABLE "$table" ADD COLUMN sync_uuid TEXT');
      }
      await db.execute(
        'UPDATE "$table" SET sync_uuid = $uuidSql WHERE sync_uuid IS NULL OR sync_uuid = ?', [''],
      );
      await db.execute(
        'CREATE UNIQUE INDEX IF NOT EXISTS "idx_${table}_sync_uuid" ON "$table"(sync_uuid)',
      );

      final currentPairs = <String>[];
      final newPairs = <String>[];
      final oldPairs = <String>[];
      final updateColumns = <String>[];
      for (final column in schema) {
        final name = column['name'] as String;
        if (name == 'sync_uuid') continue;
        currentPairs.add("'$name'");
        currentPairs.add('"$name"');
        newPairs.add("'$name'");
        newPairs.add('NEW."$name"');
        oldPairs.add("'$name'");
        oldPairs.add('OLD."$name"');
        if (name != 'id') updateColumns.add('"$name"');
      }
      final currentJson = 'json_object(${currentPairs.join(', ')})';
      final newJson = 'json_object(${newPairs.join(', ')})';
      final oldJson = 'json_object(${oldPairs.join(', ')})';
      const enabled = "(SELECT value FROM sync_config WHERE key='suppress_outbox') IS NOT '1'";

      await db.execute('''
        CREATE TRIGGER IF NOT EXISTS "sync_${table}_insert"
        AFTER INSERT ON "$table"
        WHEN $enabled
        BEGIN
          UPDATE "$table" SET sync_uuid = COALESCE(NEW.sync_uuid, $uuidSql)
          WHERE id = NEW.id;
          INSERT INTO sync_outbox(entity, record_uuid, operation, payload, created_at)
          SELECT '$table', sync_uuid, 'upsert', $currentJson,
            strftime('%Y-%m-%dT%H:%M:%fZ','now')
          FROM "$table" WHERE id = NEW.id;
        END
      ''');

      if (updateColumns.isNotEmpty) {
        await db.execute('''
          CREATE TRIGGER IF NOT EXISTS "sync_${table}_update"
          AFTER UPDATE OF ${updateColumns.join(', ')} ON "$table"
          WHEN $enabled AND NEW.sync_uuid IS NOT NULL
          BEGIN
            INSERT INTO sync_outbox(entity, record_uuid, operation, payload, created_at)
            VALUES ('$table', NEW.sync_uuid, 'upsert', $newJson,
              strftime('%Y-%m-%dT%H:%M:%fZ','now'));
          END
        ''');
      }

      await db.execute('''
        CREATE TRIGGER IF NOT EXISTS "sync_${table}_delete"
        AFTER DELETE ON "$table"
        WHEN $enabled AND OLD.sync_uuid IS NOT NULL
        BEGIN
          INSERT INTO sync_outbox(entity, record_uuid, operation, payload, created_at)
          VALUES ('$table', OLD.sync_uuid, 'delete', $oldJson,
            strftime('%Y-%m-%dT%H:%M:%fZ','now'));
        END
      ''');
    }
  }

  Future<List<Map<String, Object?>>> getPendingSyncChanges({int limit = 200}) async {
    final db = await database;
    return db.query(
      'sync_outbox',
      orderBy: 'id ASC',
      limit: limit.clamp(1, 1000).toInt(),
    );
  }

  Future<void> acknowledgeSyncChanges(List<int> ids) async {
    if (ids.isEmpty) return;
    final db = await database;
    final placeholders = List.filled(ids.length, '?').join(',');
    await db.delete('sync_outbox', where: 'id IN ($placeholders)', whereArgs: ids);
  }

  Future<void> recordSyncFailure(int id, String message) async {
    final db = await database;
    await db.rawUpdate(
      'UPDATE sync_outbox SET attempts = attempts + 1, last_error = ? WHERE id = ?',
      [message, id],
    );
  }

  Future<String> getOrCreateSyncDeviceUuid() async {
    final db = await database;
    final rows = await db.query(
      'sync_config',
      columns: ['value'],
      where: 'key = ?',
      whereArgs: ['device_uuid'],
      limit: 1,
    );
    if (rows.isNotEmpty) return rows.first['value'] as String;
    const uuidSql = "lower(hex(randomblob(4))) || '-' || "
        "lower(hex(randomblob(2))) || '-4' || "
        "substr(lower(hex(randomblob(2))), 2) || '-' || "
        "substr('89ab', abs(random()) % 4 + 1, 1) || "
        "substr(lower(hex(randomblob(2))), 2) || '-' || "
        "lower(hex(randomblob(6)))";
    final generated = await db.rawQuery('SELECT $uuidSql AS value');
    final value = generated.first['value'] as String;
    await db.insert('sync_config', {'key': 'device_uuid', 'value': value});
    return value;
  }

  /// Runs a local merge without generating new outbox events.
  Future<T> runWithoutSyncOutbox<T>(
    Future<T> Function(Transaction transaction) action,
  ) async {
    final db = await database;
    return db.transaction((txn) async {
      await txn.insert(
        'sync_config',
        {'key': 'suppress_outbox', 'value': '1'},
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
      try {
        return await action(txn);
      } finally {
        await txn.delete(
          'sync_config',
          where: 'key = ?',
          whereArgs: ['suppress_outbox'],
        );
      }
    });
  }

  Future<void> _createStoreProfile(DatabaseExecutor db) async {
    await db.execute('''CREATE TABLE IF NOT EXISTS store_profile(
      id INTEGER PRIMARY KEY CHECK(id = 1),
      profile_json TEXT NOT NULL,
      updated_at TEXT NOT NULL
    )''');
  }

  Future<Map<String, Object?>> getStoreProfile() async {
    final db = await database;
    final rows = await db.query('store_profile', where: 'id=1', limit: 1);
    if (rows.isEmpty) return <String, Object?>{'name': 'متجري'};
    final decoded = jsonDecode(rows.first['profile_json'] as String);
    return Map<String, Object?>.from(decoded as Map);
  }

  Future<void> saveStoreProfile(Map<String, Object?> profile) async {
    final name = (profile['name'] ?? '').toString().trim();
    if (name.isEmpty) throw ArgumentError('اسم المتجر مطلوب');
    final db = await database;
    final snapshot = jsonEncode(profile);
    await db.transaction((txn) async {
      await txn.insert('store_profile', {
        'id': 1,
        'profile_json': snapshot,
        'updated_at': DateTime.now().toIso8601String(),
      }, conflictAlgorithm: ConflictAlgorithm.replace);
      // Freeze legacy invoices the first time store details are configured.
      await txn.update('sales', {'store_profile_json': snapshot}, where: "store_profile_json='{}'");
      await txn.update('purchase_invoices', {'store_profile_json': snapshot}, where: "store_profile_json='{}'");
    });
    await _refreshAutomaticBackup();
  }

  Future<void> _createInvoiceStoreSnapshots(DatabaseExecutor db) async {
    for (final table in ['sales', 'purchase_invoices']) {
      final columns = await db.rawQuery('PRAGMA table_info($table)');
      if (!columns.any((column) => column['name'] == 'store_profile_json')) {
        await db.execute("ALTER TABLE $table ADD COLUMN store_profile_json TEXT NOT NULL DEFAULT '{}'");
      }
    }
  }

  Future<void> _createSalesTaxFields(DatabaseExecutor db) async {
    final columns = await db.rawQuery('PRAGMA table_info(sales)');
    final names = columns.map((column) => column['name']).toSet();
    if (!names.contains('subtotal')) await db.execute('ALTER TABLE sales ADD COLUMN subtotal REAL NOT NULL DEFAULT 0');
    if (!names.contains('tva_rate')) await db.execute('ALTER TABLE sales ADD COLUMN tva_rate REAL NOT NULL DEFAULT 0');
    if (!names.contains('tva_amount')) await db.execute('ALTER TABLE sales ADD COLUMN tva_amount REAL NOT NULL DEFAULT 0');
    await db.execute('UPDATE sales SET subtotal=total WHERE subtotal=0 AND total>0');
  }

  Future<void> _createPurchaseTaxFields(DatabaseExecutor db) async {
    final columns = await db.rawQuery('PRAGMA table_info(purchase_invoices)');
    final names = columns.map((column) => column['name']).toSet();
    if (!names.contains('subtotal')) await db.execute('ALTER TABLE purchase_invoices ADD COLUMN subtotal REAL NOT NULL DEFAULT 0');
    if (!names.contains('tva_rate')) await db.execute('ALTER TABLE purchase_invoices ADD COLUMN tva_rate REAL NOT NULL DEFAULT 0');
    if (!names.contains('tva_amount')) await db.execute('ALTER TABLE purchase_invoices ADD COLUMN tva_amount REAL NOT NULL DEFAULT 0');
    await db.execute('UPDATE purchase_invoices SET subtotal=total WHERE subtotal=0 AND total>0');
  }

  Future<void> _createSupplierProfileFields(DatabaseExecutor db) async {
    final columns = await db.rawQuery('PRAGMA table_info(suppliers)');
    final names = columns.map((column) => column['name']).toSet();
    for (final field in ['address', 'email', 'nif', 'rc', 'nis']) {
      if (!names.contains(field)) {
        await db.execute('ALTER TABLE suppliers ADD COLUMN $field TEXT NOT NULL DEFAULT \'\'');
      }
    }
  }

  Future<void> _createProductArchive(DatabaseExecutor db) async {
    final columns = await db.rawQuery('PRAGMA table_info(products)');
    if (!columns.any((column) => column['name'] == 'is_archived')) {
      await db.execute('ALTER TABLE products ADD COLUMN is_archived INTEGER NOT NULL DEFAULT 0');
    }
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

  Future<void> _createSalesTables(DatabaseExecutor db) async {
    await db.execute("""CREATE TABLE IF NOT EXISTS sales(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      customer_id INTEGER,
      total REAL NOT NULL CHECK(total > 0),
      subtotal REAL NOT NULL DEFAULT 0,
      tva_rate REAL NOT NULL DEFAULT 0,
      tva_amount REAL NOT NULL DEFAULT 0,
      paid REAL NOT NULL DEFAULT 0 CHECK(paid >= 0),
      created_at TEXT NOT NULL,
      FOREIGN KEY(customer_id) REFERENCES customers(id) ON DELETE SET NULL
    )""");
    await db.execute("""CREATE TABLE IF NOT EXISTS sale_items(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      sale_id INTEGER NOT NULL,
      product_id INTEGER,
      product_name TEXT NOT NULL,
      quantity REAL NOT NULL CHECK(quantity > 0),
      unit_price REAL NOT NULL CHECK(unit_price >= 0),
      unit_cost REAL NOT NULL DEFAULT 0 CHECK(unit_cost >= 0),
      line_total REAL NOT NULL CHECK(line_total >= 0),
      FOREIGN KEY(sale_id) REFERENCES sales(id) ON DELETE CASCADE,
      FOREIGN KEY(product_id) REFERENCES products(id) ON DELETE SET NULL
    )""");
    await db.execute('CREATE INDEX IF NOT EXISTS idx_sales_date ON sales(created_at)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_sale_items_sale ON sale_items(sale_id)');
  }

  Future<void> _createSupplierTables(DatabaseExecutor db) async {
    await db.execute('''CREATE TABLE IF NOT EXISTS suppliers(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      name TEXT NOT NULL,
      phone TEXT NOT NULL DEFAULT '',
      address TEXT NOT NULL DEFAULT '',
      email TEXT NOT NULL DEFAULT '',
      nif TEXT NOT NULL DEFAULT '',
      rc TEXT NOT NULL DEFAULT '',
      nis TEXT NOT NULL DEFAULT '',
      note TEXT NOT NULL DEFAULT '',
      created_at TEXT NOT NULL
    )''');
    await db.execute('''CREATE TABLE IF NOT EXISTS supplier_entries(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      supplier_id INTEGER NOT NULL,
      type TEXT NOT NULL CHECK(type IN ('purchase','payment')),
      amount REAL NOT NULL CHECK(amount > 0),
      note TEXT NOT NULL DEFAULT '',
      created_at TEXT NOT NULL,
      FOREIGN KEY(supplier_id) REFERENCES suppliers(id) ON DELETE CASCADE
    )''');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_supplier_entries_supplier ON supplier_entries(supplier_id)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_supplier_entries_date ON supplier_entries(created_at)');
  }

  Future<void> _createPurchasingTables(DatabaseExecutor db) async {
    await db.execute('''CREATE TABLE IF NOT EXISTS purchase_invoices(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      supplier_id INTEGER NOT NULL,
      invoice_number TEXT NOT NULL DEFAULT '',
      total REAL NOT NULL CHECK(total > 0),
      paid REAL NOT NULL DEFAULT 0 CHECK(paid >= 0 AND paid <= total),
      status TEXT NOT NULL DEFAULT 'unpaid' CHECK(status IN ('unpaid','partial','paid')),
      subtotal REAL NOT NULL DEFAULT 0,
      tva_rate REAL NOT NULL DEFAULT 0,
      tva_amount REAL NOT NULL DEFAULT 0,
      created_at TEXT NOT NULL,
      FOREIGN KEY(supplier_id) REFERENCES suppliers(id) ON DELETE RESTRICT
    )''');
    await db.execute('''CREATE TABLE IF NOT EXISTS purchase_items(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      invoice_id INTEGER NOT NULL,
      product_id INTEGER NOT NULL,
      product_name TEXT NOT NULL,
      quantity REAL NOT NULL CHECK(quantity > 0),
      unit_cost REAL NOT NULL CHECK(unit_cost >= 0),
      expiry_date TEXT,
      barcode TEXT NOT NULL DEFAULT '',
      FOREIGN KEY(invoice_id) REFERENCES purchase_invoices(id) ON DELETE CASCADE,
      FOREIGN KEY(product_id) REFERENCES products(id) ON DELETE RESTRICT
    )''');
    await db.execute('''CREATE TABLE IF NOT EXISTS stock_batches(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      purchase_item_id INTEGER NOT NULL,
      supplier_id INTEGER NOT NULL,
      product_id INTEGER NOT NULL,
      received_at TEXT NOT NULL,
      expiry_date TEXT,
      original_quantity REAL NOT NULL CHECK(original_quantity > 0),
      remaining_quantity REAL NOT NULL CHECK(remaining_quantity >= 0 AND remaining_quantity <= original_quantity),
      unit_cost REAL NOT NULL CHECK(unit_cost >= 0),
      FOREIGN KEY(purchase_item_id) REFERENCES purchase_items(id) ON DELETE RESTRICT,
      FOREIGN KEY(supplier_id) REFERENCES suppliers(id) ON DELETE RESTRICT,
      FOREIGN KEY(product_id) REFERENCES products(id) ON DELETE RESTRICT
    )''');
    await db.execute('''CREATE TABLE IF NOT EXISTS purchase_payments(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      invoice_id INTEGER NOT NULL,
      supplier_id INTEGER NOT NULL,
      amount REAL NOT NULL CHECK(amount > 0),
      expense_id INTEGER,
      paid_at TEXT NOT NULL,
      note TEXT NOT NULL DEFAULT '',
      FOREIGN KEY(invoice_id) REFERENCES purchase_invoices(id) ON DELETE RESTRICT,
      FOREIGN KEY(supplier_id) REFERENCES suppliers(id) ON DELETE RESTRICT,
      FOREIGN KEY(expense_id) REFERENCES expenses(id) ON DELETE SET NULL
    )''');
    await db.execute('''CREATE TABLE IF NOT EXISTS supplier_returns(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      invoice_id INTEGER NOT NULL,
      supplier_id INTEGER NOT NULL,
      amount REAL NOT NULL CHECK(amount > 0),
      reason TEXT NOT NULL CHECK(reason IN ('damaged','expired','order_error','other')),
      settlement_method TEXT NOT NULL CHECK(settlement_method IN ('cash_refund','next_invoice')),
      settled INTEGER NOT NULL DEFAULT 0 CHECK(settled IN (0,1)),
      created_at TEXT NOT NULL,
      note TEXT NOT NULL DEFAULT '',
      FOREIGN KEY(invoice_id) REFERENCES purchase_invoices(id) ON DELETE RESTRICT,
      FOREIGN KEY(supplier_id) REFERENCES suppliers(id) ON DELETE RESTRICT
    )''');
    await db.execute('''CREATE TABLE IF NOT EXISTS supplier_return_items(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      return_id INTEGER NOT NULL,
      purchase_item_id INTEGER NOT NULL,
      batch_id INTEGER,
      quantity REAL NOT NULL CHECK(quantity > 0),
      unit_cost REAL NOT NULL CHECK(unit_cost >= 0),
      FOREIGN KEY(return_id) REFERENCES supplier_returns(id) ON DELETE CASCADE,
      FOREIGN KEY(purchase_item_id) REFERENCES purchase_items(id) ON DELETE RESTRICT,
      FOREIGN KEY(batch_id) REFERENCES stock_batches(id) ON DELETE RESTRICT
    )''');
    await db.execute('''CREATE TABLE IF NOT EXISTS inventory_adjustments(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      product_id INTEGER NOT NULL,
      batch_id INTEGER,
      type TEXT NOT NULL CHECK(type IN ('damage','expiry','replacement_out','replacement_in','supplier_return')),
      quantity REAL NOT NULL CHECK(quantity > 0),
      unit_cost REAL NOT NULL CHECK(unit_cost >= 0),
      reference_id INTEGER,
      note TEXT NOT NULL DEFAULT '',
      created_at TEXT NOT NULL,
      FOREIGN KEY(product_id) REFERENCES products(id) ON DELETE RESTRICT,
      FOREIGN KEY(batch_id) REFERENCES stock_batches(id) ON DELETE RESTRICT
    )''');
    await db.execute('''CREATE TABLE IF NOT EXISTS expiry_settings(
      id INTEGER PRIMARY KEY CHECK(id = 1),
      alert_days INTEGER NOT NULL DEFAULT 30 CHECK(alert_days >= 0),
      daily_notification INTEGER NOT NULL DEFAULT 1 CHECK(daily_notification IN (0,1))
    )''');
    await db.insert('expiry_settings', {'id': 1, 'alert_days': 30, 'daily_notification': 1},
      conflictAlgorithm: ConflictAlgorithm.ignore);
    await db.execute('CREATE INDEX IF NOT EXISTS idx_purchase_invoice_supplier ON purchase_invoices(supplier_id, created_at)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_purchase_items_invoice ON purchase_items(invoice_id)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_stock_batches_product_expiry ON stock_batches(product_id, expiry_date, received_at)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_purchase_payments_invoice ON purchase_payments(invoice_id)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_supplier_returns_invoice ON supplier_returns(invoice_id)');
  }

  Future<void> _createSupplierReturnSettlements(DatabaseExecutor db) async {
    await db.execute('''CREATE TABLE IF NOT EXISTS supplier_return_settlements(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      return_id INTEGER NOT NULL,
      invoice_id INTEGER NOT NULL,
      amount REAL NOT NULL CHECK(amount > 0),
      created_at TEXT NOT NULL,
      FOREIGN KEY(return_id) REFERENCES supplier_returns(id) ON DELETE RESTRICT,
      FOREIGN KEY(invoice_id) REFERENCES purchase_invoices(id) ON DELETE RESTRICT
    )''');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_return_settlements_return ON supplier_return_settlements(return_id)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_return_settlements_invoice ON supplier_return_settlements(invoice_id)');
  }

  Future<void> _createSupplierReturnCashRefunds(DatabaseExecutor db) async {
    await db.execute('''CREATE TABLE IF NOT EXISTS supplier_return_cash_refunds(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      return_id INTEGER NOT NULL UNIQUE,
      amount REAL NOT NULL CHECK(amount > 0),
      refunded_at TEXT NOT NULL,
      note TEXT NOT NULL DEFAULT '',
      FOREIGN KEY(return_id) REFERENCES supplier_returns(id) ON DELETE RESTRICT
    )''');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_return_cash_refunds_date ON supplier_return_cash_refunds(refunded_at)');
    await _backfillLegacySupplierCashRefunds(db);
  }

  Future<void> _backfillLegacySupplierCashRefunds(DatabaseExecutor db) async {
    await db.execute('''
      INSERT OR IGNORE INTO supplier_return_cash_refunds
        (return_id, amount, refunded_at, note)
      SELECT sr.id,
        sr.amount - COALESCE(SUM(rs.amount), 0),
        sr.created_at,
        sr.note
      FROM supplier_returns sr
      LEFT JOIN supplier_return_settlements rs ON rs.return_id=sr.id
      WHERE sr.settlement_method='cash_refund'
      GROUP BY sr.id
      HAVING sr.amount - COALESCE(SUM(rs.amount), 0) > 0.000001
    ''');
  }

  /// Creates an unpaid purchase invoice and one independent stock batch per line.
  /// Each invoice, item, batch and stock movement is committed atomically.
  Future<int> createPurchaseInvoice({
    required int supplierId,
    required List<Map<String, Object?>> items,
    String invoiceNumber = '',
    DateTime? receivedAt,
  }) async {
    if (items.isEmpty) throw ArgumentError('أضف صنفاً واحداً على الأقل');
    final db = await database;
    final result = await db.transaction((txn) async {
      final supplier = await txn.query('suppliers', columns: ['id'], where: 'id=?', whereArgs: [supplierId]);
      if (supplier.isEmpty) throw StateError('المورد غير موجود');
      final now = (receivedAt ?? DateTime.now()).toIso8601String();
      final prepared = <Map<String, Object?>>[];
      var total = 0.0;
      for (final line in items) {
        final quantity = (line['quantity'] as num?)?.toDouble() ?? 0;
        final unitCost = (line['unit_cost'] as num?)?.toDouble() ?? -1;
        if (quantity <= 0 || unitCost < 0) throw ArgumentError('كمية أو سعر شراء غير صالح');
        int productId;
        final requestedId = line['product_id'] as int?;
        if (requestedId != null) {
          final rows = await txn.query('products', where: 'id=?', whereArgs: [requestedId]);
          if (rows.isEmpty) throw StateError('الصنف المحدد غير موجود');
          productId = requestedId;
        } else {
          final name = (line['product_name'] ?? line['name'] ?? '').toString().trim();
          final category = (line['category'] ?? '').toString().trim();
          final barcode = (line['barcode'] ?? '').toString().trim();
          final sellPrice = (line['sell_price'] as num?)?.toDouble() ?? 0.0;
          if (name.isEmpty) throw ArgumentError('اسم الصنف الجديد مطلوب');

          // A product entered as "new" on a later invoice must reuse the
          // existing catalogue item when its barcode or exact name/category
          // matches. The invoice item and stock batch remain independent.
          List<Map<String, Object?>> matches = [];
          if (barcode.isNotEmpty) {
            matches = await txn.query(
              'products',
              columns: ['id'],
              where: 'barcode=? AND sell_price=?',
              whereArgs: [barcode, sellPrice],
              limit: 1,
            );
          }
          if (matches.isEmpty) {
            matches = await txn.rawQuery(
              '''SELECT id FROM products
                 WHERE lower(trim(name))=lower(trim(?))
                   AND lower(trim(category))=lower(trim(?))
                   AND sell_price=?
                 ORDER BY id LIMIT 1''',
              [name, category, sellPrice],
            );
          }
          if (matches.isEmpty) {
            matches = await txn.rawQuery(
              '''SELECT id FROM products
                 WHERE lower(trim(name))=lower(trim(?))
                   AND buy_price=? AND sell_price=?
                 ORDER BY id LIMIT 1''',
              [name, unitCost, sellPrice],
            );
          }
          if (matches.isEmpty) {
            matches = await txn.rawQuery(
              '''SELECT id FROM products
                 WHERE lower(trim(name))=lower(trim(?))
                   AND buy_price=? AND sell_price=?
                 ORDER BY id LIMIT 1''',
              [name, unitCost, sellPrice],
            );
          }
          if (matches.isNotEmpty) {
            productId = matches.first['id'] as int;
            await txn.update('products', {'is_archived': 0, 'updated_at': now}, where: 'id=?', whereArgs: [productId]);
            final existing = (await txn.query(
              'products',
              columns: ['barcode'],
              where: 'id=?',
              whereArgs: [productId],
            )).first;
            if ((existing['barcode'] ?? '').toString().trim().isEmpty && barcode.isNotEmpty) {
              await txn.update('products', {'barcode': barcode, 'updated_at': now},
                where: 'id=?', whereArgs: [productId]);
            }
          } else {
            productId = await txn.insert('products', {
              'name': name,
              'category': category,
              'barcode': barcode,
              'buy_price': unitCost,
              'sell_price': (line['sell_price'] as num?)?.toDouble() ?? 0,
              'quantity': 0.0,
              'min_quantity': 0.0,
              'created_at': now,
              'updated_at': now,
            });
          }
        }
        final product = (await txn.query('products', where: 'id=?', whereArgs: [productId])).first;
        final expiry = line['expiry_date']?.toString();
        if (expiry != null && expiry.isNotEmpty && DateTime.tryParse(expiry) == null) {
          throw ArgumentError('تاريخ الصلاحية غير صالح');
        }
        prepared.add({
          'product_id': productId,
          'product_name': product['name'],
          'quantity': quantity,
          'unit_cost': unitCost,
          'expiry_date': (expiry == null || expiry.isEmpty) ? null : expiry,
          'barcode': ((line['barcode'] ?? '').toString().isEmpty ? (product['barcode'] ?? '').toString() : line['barcode'].toString()),
        });
        total += quantity * unitCost;
      }
      if (total <= 0) throw ArgumentError('قيمة الفاتورة يجب أن تكون أكبر من صفر');
      final subtotal = total;
      final storeRows = await txn.query('store_profile', where: 'id=1', limit: 1);
      final storeSnapshot = storeRows.isEmpty ? '{}' : storeRows.first['profile_json'] as String;
      final storeProfile = storeRows.isEmpty ? <String, Object?>{} : Map<String, Object?>.from(jsonDecode(storeSnapshot) as Map);
      final tvaRate = (double.tryParse((storeProfile['tvaRate'] ?? '0').toString().replaceAll(',', '.')) ?? 0).clamp(0.0, 100.0).toDouble();
      final tvaAmount = ((subtotal * tvaRate / 100) * 100).roundToDouble() / 100;
      total = subtotal + tvaAmount;
      final invoiceId = await txn.insert('purchase_invoices', {
        'supplier_id': supplierId,
        'invoice_number': invoiceNumber.trim(),
        'total': total,
        'subtotal': subtotal,
        'tva_rate': tvaRate,
        'tva_amount': tvaAmount,
        'paid': 0.0,
        'status': 'unpaid',
        'store_profile_json': storeSnapshot,
        'created_at': now,
      });
      for (final line in prepared) {
        final itemId = await txn.insert('purchase_items', {
          'invoice_id': invoiceId,
          'product_id': line['product_id'],
          'product_name': line['product_name'],
          'quantity': line['quantity'],
          'unit_cost': line['unit_cost'],
          'expiry_date': line['expiry_date'],
          'barcode': line['barcode'],
        });
        final productId = line['product_id'] as int;
        final quantity = line['quantity'] as double;
        final cost = line['unit_cost'] as double;
        final currentRows = await txn.query(
          'products',
          columns: ['quantity', 'buy_price'],
          where: 'id=?',
          whereArgs: [productId],
        );
        if (currentRows.isEmpty) throw StateError('الصنف المرتبط بفاتورة الشراء غير موجود');
        final oldQuantity = (currentRows.first['quantity'] as num).toDouble();
        final oldCost = (currentRows.first['buy_price'] as num).toDouble();
        final nextQuantity = oldQuantity + quantity;
        final weightedCost = nextQuantity == 0 ? cost : ((oldQuantity * oldCost) + (quantity * cost)) / nextQuantity;
        await txn.update('products', {
          'quantity': nextQuantity,
          'buy_price': weightedCost,
          'barcode': line['barcode'],
          'updated_at': now,
        }, where: 'id=?', whereArgs: [productId]);
        final batchId = await txn.insert('stock_batches', {
          'purchase_item_id': itemId,
          'supplier_id': supplierId,
          'product_id': productId,
          'received_at': now,
          'expiry_date': line['expiry_date'],
          'original_quantity': quantity,
          'remaining_quantity': quantity,
          'unit_cost': cost,
        });
        await txn.insert('stock_movements', {
          'product_id': productId,
          'type': 'in',
          'quantity': quantity,
          'note': 'فاتورة شراء رقم $invoiceId - دفعة مخزون $batchId',
          'created_at': now,
        });
      }
      return invoiceId;
    });
    await _refreshAutomaticBackup();
    return result;
  }

  Future<List<Map<String, Object?>>> getPurchaseInvoices({int? supplierId}) async {
    final db = await database;
    return db.query('purchase_invoices',
      where: supplierId == null ? null : 'supplier_id=?',
      whereArgs: supplierId == null ? null : [supplierId],
      orderBy: 'created_at DESC, id DESC');
  }

  Future<void> _refreshPurchaseInvoiceStatus(DatabaseExecutor txn, int invoiceId) async {
    final rows = await txn.query('purchase_invoices', where: 'id=?', whereArgs: [invoiceId]);
    if (rows.isEmpty) throw StateError('فاتورة الشراء غير موجودة');
    final invoice = rows.first;
    final allocated = await txn.rawQuery(
      'SELECT COALESCE(SUM(amount),0) AS amount FROM supplier_return_settlements WHERE invoice_id=?',
      [invoiceId],
    );
    final total = (invoice['total'] as num).toDouble();
    final paid = (invoice['paid'] as num).toDouble();
    final settled = (allocated.first['amount'] as num).toDouble();
    final effective = paid + settled;
    final status = effective >= total - 0.000001
        ? 'paid'
        : effective > 0 ? 'partial' : 'unpaid';
    await txn.update('purchase_invoices', {'status': status}, where: 'id=?', whereArgs: [invoiceId]);
  }

  /// Pays an existing purchase invoice partially or in full.
  /// Supplier payments are visible in expenses but excluded from operating expenses.
  Future<int> payPurchaseInvoice({
    required int invoiceId,
    required double amount,
    String note = '',
    DateTime? paidAt,
  }) async {
    if (amount <= 0) throw ArgumentError('قيمة الدفعة يجب أن تكون أكبر من صفر');
    final db = await database;
    final result = await db.transaction((txn) async {
      final rows = await txn.query('purchase_invoices', where: 'id=?', whereArgs: [invoiceId]);
      if (rows.isEmpty) throw StateError('فاتورة الشراء غير موجودة');
      final invoice = rows.first;
      final total = (invoice['total'] as num).toDouble();
      final paid = (invoice['paid'] as num).toDouble();
      final allocated = await txn.rawQuery(
        'SELECT COALESCE(SUM(amount),0) AS amount FROM supplier_return_settlements WHERE invoice_id=?',
        [invoiceId],
      );
      final settled = (allocated.first['amount'] as num).toDouble();
      final remaining = total - paid - settled;
      if (amount > remaining + 0.000001) throw StateError('قيمة الدفعة أكبر من المبلغ المتبقي في الفاتورة');
      final now = (paidAt ?? DateTime.now()).toIso8601String();
      final supplierId = invoice['supplier_id'] as int;
      final supplierRows = await txn.query('suppliers', columns: ['name'], where: 'id=?', whereArgs: [supplierId]);
      final supplierName = supplierRows.isEmpty ? 'المورد' : supplierRows.first['name'].toString();
      final expenseId = await txn.insert('expenses', {
        'title': 'تخليص مورد - $supplierName',
        'category': 'supplier_payment',
        'amount': amount,
        'note': note,
        'created_at': now,
      });
      await txn.insert('purchase_payments', {
        'invoice_id': invoiceId,
        'supplier_id': supplierId,
        'amount': amount,
        'expense_id': expenseId,
        'paid_at': now,
        'note': note,
      });
      final nextPaid = paid + amount;
      await txn.update('purchase_invoices', {
        'paid': nextPaid,
        'status': nextPaid + settled >= total - 0.000001 ? 'paid' : 'partial',
      }, where: 'id=?', whereArgs: [invoiceId]);
      return expenseId;
    });
    await _refreshAutomaticBackup();
    return result;
  }

  Future<List<Map<String, Object?>>> getPurchaseInvoiceItems(int invoiceId) async {
    final db = await database;
    return db.query('purchase_items', where: 'invoice_id=?', whereArgs: [invoiceId], orderBy: 'id');
  }

  Future<void> updatePurchaseInvoiceNumber({required int invoiceId, required String invoiceNumber}) async {
    final db = await database;
    await db.transaction((txn) async {
      final rows = await txn.query('purchase_invoices', columns: ['id'], where: 'id=?', whereArgs: [invoiceId]);
      if (rows.isEmpty) throw StateError('فاتورة الشراء غير موجودة');
      await txn.update('purchase_invoices', {'invoice_number': invoiceNumber.trim()}, where: 'id=?', whereArgs: [invoiceId]);
    });
    await _refreshAutomaticBackup();
  }

  Future<Map<String, Object?>?> getPurchaseInvoiceDetails(int invoiceId) async {
    final db = await database;
    final invoices = await db.rawQuery('''
      SELECT i.*, s.name AS supplier_name, s.phone AS supplier_phone,
        s.address AS supplier_address, s.email AS supplier_email,
        s.nif AS supplier_nif, s.rc AS supplier_rc, s.nis AS supplier_nis
      FROM purchase_invoices i
      INNER JOIN suppliers s ON s.id=i.supplier_id
      WHERE i.id=?
    ''', [invoiceId]);
    if (invoices.isEmpty) return null;
    final items = await db.query('purchase_items',
      where: 'invoice_id=?', whereArgs: [invoiceId], orderBy: 'id');
    final payments = await db.query('purchase_payments',
      where: 'invoice_id=?', whereArgs: [invoiceId], orderBy: 'paid_at, id');
    final settlements = await db.rawQuery('''
      SELECT rs.*, i.invoice_number AS target_invoice_number
      FROM supplier_return_settlements rs
      INNER JOIN purchase_invoices i ON i.id=rs.invoice_id
      WHERE rs.invoice_id=?
      ORDER BY rs.created_at, rs.id
    ''', [invoiceId]);
    final invoice = invoices.first;
    final settled = settlements.fold<double>(0, (sum, row) =>
      sum + (row['amount'] as num).toDouble());
    final total = (invoice['total'] as num).toDouble();
    final paid = (invoice['paid'] as num).toDouble();
    return {
      ...invoice,
      'items': items,
      'payments': payments,
      'settlements': settlements,
      'settled_by_returns': settled,
      'remaining': (total - paid - settled).clamp(0.0, double.infinity),
    };
  }

  Future<Map<String, Object?>?> getSupplierReturnDetails(int returnId) async {
    final db = await database;
    final returns = await db.rawQuery('''
      SELECT r.*, s.name AS supplier_name, s.phone AS supplier_phone,
        i.invoice_number AS source_invoice_number
      FROM supplier_returns r
      INNER JOIN suppliers s ON s.id=r.supplier_id
      INNER JOIN purchase_invoices i ON i.id=r.invoice_id
      WHERE r.id=?
    ''', [returnId]);
    if (returns.isEmpty) return null;
    final items = await db.rawQuery('''
      SELECT ri.*, pi.product_name, pi.barcode, b.expiry_date
      FROM supplier_return_items ri
      INNER JOIN purchase_items pi ON pi.id=ri.purchase_item_id
      LEFT JOIN stock_batches b ON b.id=ri.batch_id
      WHERE ri.return_id=?
      ORDER BY ri.id
    ''', [returnId]);
    final settlements = await db.rawQuery('''
      SELECT rs.*, i.invoice_number AS target_invoice_number
      FROM supplier_return_settlements rs
      INNER JOIN purchase_invoices i ON i.id=rs.invoice_id
      WHERE rs.return_id=?
      ORDER BY rs.created_at, rs.id
    ''', [returnId]);
    final refunds = await db.query('supplier_return_cash_refunds',
      where: 'return_id=?', whereArgs: [returnId], limit: 1);
    return {
      ...returns.first,
      'items': items,
      'settlements': settlements,
      'cash_refund': refunds.isEmpty ? null : refunds.first,
    };
  }

  Future<List<Map<String, Object?>>> getSupplierInvoiceBalance(int supplierId) async {
    final db = await database;
    return db.rawQuery("""
      SELECT i.*,
        (i.total-i.paid-COALESCE((SELECT SUM(rs.amount) FROM supplier_return_settlements rs
          WHERE rs.invoice_id=i.id),0)) AS remaining
      FROM purchase_invoices i
      WHERE i.supplier_id=? AND i.status!='paid'
        AND (i.total-i.paid-COALESCE((SELECT SUM(rs.amount) FROM supplier_return_settlements rs
          WHERE rs.invoice_id=i.id),0))>0.000001
      ORDER BY i.created_at, i.id
    """, [supplierId]);
  }

  Future<void> _createSaleBatchAllocations(DatabaseExecutor db) async {
    await db.execute('''CREATE TABLE IF NOT EXISTS sale_item_batch_allocations(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      sale_item_id INTEGER NOT NULL,
      batch_id INTEGER,
      quantity REAL NOT NULL CHECK(quantity > 0),
      unit_cost REAL NOT NULL CHECK(unit_cost >= 0),
      FOREIGN KEY(sale_item_id) REFERENCES sale_items(id) ON DELETE CASCADE,
      FOREIGN KEY(batch_id) REFERENCES stock_batches(id) ON DELETE RESTRICT
    )''');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_sale_batch_allocations_sale_item ON sale_item_batch_allocations(sale_item_id)');
    await db.execute('CREATE INDEX IF NOT EXISTS idx_sale_batch_allocations_batch ON sale_item_batch_allocations(batch_id)');
  }

  Future<List<Map<String, Object?>>> getSuppliers({String query = ''}) async {
    final db = await database;
    return db.rawQuery('''
      SELECT s.*,
        COALESCE((SELECT SUM(CASE WHEN e.type='purchase' THEN e.amount ELSE -e.amount END)
          FROM supplier_entries e WHERE e.supplier_id=s.id),0)
        + COALESCE((SELECT SUM(i.total-i.paid-COALESCE((
            SELECT SUM(rs.amount) FROM supplier_return_settlements rs WHERE rs.invoice_id=i.id
          ),0)) FROM purchase_invoices i WHERE i.supplier_id=s.id),0) AS balance
      FROM suppliers s
      WHERE s.name LIKE ? OR s.phone LIKE ?
      ORDER BY s.name COLLATE NOCASE
    ''', ['%$query%', '%$query%']);
  }

  Future<int> saveSupplier({
    int? id, required String name, required String phone, required String note,
    String address = '', String email = '', String nif = '', String rc = '', String nis = '',
  }) async {
    final db = await database;
    final values = {
      'name': name.trim(), 'phone': phone.trim(), 'address': address.trim(),
      'email': email.trim(), 'nif': nif.trim(), 'rc': rc.trim(), 'nis': nis.trim(), 'note': note.trim(),
    };
    if (values['name']!.isEmpty) throw ArgumentError('اسم المورد مطلوب');
    final savedId = id ??
        await db.insert('suppliers', {...values, 'created_at': DateTime.now().toIso8601String()});
    if (id != null) await db.update('suppliers', values, where: 'id=?', whereArgs: [id]);
    await _refreshAutomaticBackup();
    return savedId;
  }

  Future<int> addSupplierEntry({required int supplierId, required String type, required double amount, String note = ''}) async {
    if ((type != 'purchase' && type != 'payment') || amount <= 0) {
      throw ArgumentError('بيانات حركة المورد غير صالحة');
    }
    final db = await database;
    final found = await db.query('suppliers', columns: ['id'], where: 'id=?', whereArgs: [supplierId]);
    if (found.isEmpty) throw StateError('المورد غير موجود');
    final id = await db.insert('supplier_entries', {
      'supplier_id': supplierId, 'type': type, 'amount': amount,
      'note': note, 'created_at': DateTime.now().toIso8601String(),
    });
    await _refreshAutomaticBackup();
    return id;
  }

  Future<List<Map<String, Object?>>> getSupplierEntries(int supplierId) async {
    final db = await database;
    return db.rawQuery("""
      SELECT * FROM (
        SELECT id, supplier_id, type, amount, note, created_at
        FROM supplier_entries WHERE supplier_id=?
        UNION ALL
        SELECT id, supplier_id, 'purchase' AS type, total AS amount,
          CASE WHEN invoice_number='' THEN 'فاتورة شراء رقم ' || id ELSE 'فاتورة شراء ' || invoice_number END AS note,
          created_at
        FROM purchase_invoices WHERE supplier_id=?
        UNION ALL
        SELECT id, supplier_id, 'payment' AS type, amount,
          'تسديد فاتورة شراء رقم ' || invoice_id || CASE WHEN note='' THEN '' ELSE ' - ' || note END AS note,
          paid_at AS created_at
        FROM purchase_payments WHERE supplier_id=?
        UNION ALL
        SELECT id, supplier_id, 'return' AS type, amount,
          'مرتجع فاتورة شراء رقم ' || invoice_id AS note, created_at
        FROM supplier_returns WHERE supplier_id=?
        UNION ALL
        SELECT cr.id, sr.supplier_id, 'refund' AS type, cr.amount,
          'استرداد نقدي من المورد عن مرتجع رقم ' || cr.return_id ||
            CASE WHEN cr.note='' THEN '' ELSE ' - ' || cr.note END AS note,
          cr.refunded_at AS created_at
        FROM supplier_return_cash_refunds cr
        INNER JOIN supplier_returns sr ON sr.id=cr.return_id
        WHERE sr.supplier_id=?
      ) ORDER BY created_at DESC, id DESC
    """, [supplierId, supplierId, supplierId, supplierId, supplierId]);
  }

  Future<int> createSale({
    required int productId,
    required double quantity,
    required double unitPrice,
    int? customerId,
    required double paid,
  }) => createSaleCart(
    items: [{'product_id': productId, 'quantity': quantity, 'unit_price': unitPrice}],
    customerId: customerId,
    paid: paid,
  );

  double _roundMoney(double value) => (value * 100).roundToDouble() / 100;

  Future<int> createSaleCart({
    required List<Map<String, Object?>> items,
    int? customerId,
    required double paid,
  }) async {
    if (items.isEmpty || !paid.isFinite || paid < 0) {
      throw ArgumentError('أضف منتجاً واحداً على الأقل وأدخل مبلغاً صالحاً');
    }
    final paidAmount = _roundMoney(paid);
    final db = await database;
    final result = await db.transaction((txn) async {
      final prepared = <Map<String, Object?>>[];
      final remaining = <int, double>{};
      final batchRemaining = <int, double>{};
      final legacyRemaining = <int, double>{};
      var total = 0.0;
      final today = DateTime.now();
      final todayDate = DateTime(today.year, today.month, today.day);

      for (final item in items) {
        final productId = item['product_id'] as int?;
        final quantity = (item['quantity'] as num?)?.toDouble() ?? 0;
        final rawUnitPrice = (item['unit_price'] as num?)?.toDouble() ?? -1;
        final unitPrice = _roundMoney(rawUnitPrice);
        if (productId == null || !quantity.isFinite || quantity <= 0 || !rawUnitPrice.isFinite || rawUnitPrice < 0) {
          throw ArgumentError('بيانات أحد المنتجات غير صالحة');
        }
        final products = await txn.query('products', where: 'id=?', whereArgs: [productId]);
        if (products.isEmpty) throw StateError('أحد المنتجات غير موجود');
        final product = products.first;
        final productAvailable = remaining[productId] ?? (product['quantity'] as num).toDouble();

        final batches = await txn.query(
          'stock_batches',
          where: 'product_id=? AND remaining_quantity>0',
          whereArgs: [productId],
        );
        var totalBatchStock = 0.0;
        for (final batch in batches) {
          final batchId = batch['id'] as int;
          final amount = batchRemaining[batchId] ?? (batch['remaining_quantity'] as num).toDouble();
          batchRemaining[batchId] = amount;
          totalBatchStock += amount;
        }
        legacyRemaining.putIfAbsent(
          productId,
          () => ((product['quantity'] as num).toDouble() - totalBatchStock).clamp(0.0, double.infinity).toDouble(),
        );
        final legacyAvailable = legacyRemaining[productId]!;
        final eligible = batches.where((batch) {
          final expiry = batch['expiry_date']?.toString();
          if (expiry == null || expiry.isEmpty) return true;
          final parsed = DateTime.tryParse(expiry);
          return parsed == null || !DateTime(parsed.year, parsed.month, parsed.day).isBefore(todayDate);
        }).toList();
        eligible.sort((left, right) {
          final l = left['expiry_date']?.toString();
          final r = right['expiry_date']?.toString();
          if (l == null || l.isEmpty) return (r == null || r.isEmpty) ? 0 : 1;
          if (r == null || r.isEmpty) return -1;
          final compareExpiry = l.compareTo(r);
          if (compareExpiry != 0) return compareExpiry;
          return (left['received_at'] as String).compareTo(right['received_at'] as String);
        });
        final eligibleQuantity = eligible.fold<double>(0, (sum, batch) {
          return sum + batchRemaining[batch['id'] as int]!;
        });
        final sellable = eligibleQuantity + legacyAvailable;
        if (quantity > productAvailable || quantity > sellable + 0.000001) {
          final hasExpired = batches.any((batch) {
            final expiry = batch['expiry_date']?.toString();
            if (expiry == null || expiry.isEmpty) return false;
            final parsed = DateTime.tryParse(expiry);
            return parsed != null && DateTime(parsed.year, parsed.month, parsed.day).isBefore(todayDate);
          });
          throw StateError(hasExpired
            ? 'لا يمكن بيع المنتج: الكمية المتوفرة منتهية الصلاحية أو غير كافية'
            : 'المخزون غير كافٍ للمنتج: ${product['name']}');
        }

        var left = quantity;
        var costTotal = 0.0;
        final allocations = <Map<String, Object?>>[];
        for (final batch in eligible) {
          if (left <= 0.000001) break;
          final batchId = batch['id'] as int;
          final available = batchRemaining[batchId]!;
          if (available <= 0) continue;
          final take = available < left ? available : left;
          final cost = (batch['unit_cost'] as num).toDouble();
          allocations.add({'batch_id': batchId, 'quantity': take, 'unit_cost': cost});
          batchRemaining[batchId] = available - take;
          costTotal += take * cost;
          left -= take;
        }
        if (left > 0.000001) {
          final take = legacyAvailable < left ? legacyAvailable : left;
          final cost = (product['buy_price'] as num).toDouble();
          allocations.add({'batch_id': null, 'quantity': take, 'unit_cost': cost});
          legacyRemaining[productId] = legacyAvailable - take;
          costTotal += take * cost;
          left -= take;
        }
        if (left > 0.000001) throw StateError('تعذر توزيع كمية البيع على دفعات المخزون');
        remaining[productId] = productAvailable - quantity;
        final lineTotal = _roundMoney(quantity * unitPrice);
        total = _roundMoney(total + lineTotal);
        prepared.add({
          'product_id': productId,
          'product_name': product['name'],
          'quantity': quantity,
          'unit_price': unitPrice,
          'unit_cost': costTotal / quantity,
          'line_total': lineTotal,
          'allocations': allocations,
        });
      }
      if (total <= 0) throw StateError('قيمة الفاتورة يجب أن تكون أكبر من صفر');
      final storeRows = await txn.query('store_profile', where: 'id=1', limit: 1);
      final storeSnapshot = storeRows.isEmpty ? '{}' : storeRows.first['profile_json'] as String;
      final subtotal = total;
      const tvaRate = 0.0;
      const tvaAmount = 0.0;
      if (paidAmount - total > 0.001) throw StateError('المبلغ المدفوع أكبر من قيمة الفاتورة');
      if (customerId == null && paid < total) {
        throw StateError('اختر زبوناً لتسجيل المبلغ المتبقي كدين، أو ادفع قيمة الفاتورة كاملة');
      }
      if (customerId != null) {
        final customers = await txn.query('customers', where: 'id=?', whereArgs: [customerId]);
        if (customers.isEmpty) throw StateError('الزبون غير موجود');
      }
      final now = DateTime.now().toIso8601String();
      final saleId = await txn.insert('sales', {
        'customer_id': customerId, 'total': total, 'subtotal': subtotal,
        'tva_rate': tvaRate, 'tva_amount': tvaAmount, 'paid': paidAmount,
        'store_profile_json': storeSnapshot, 'created_at': now,
      });
      for (final item in prepared) {
        final saleItemId = await txn.insert('sale_items', {
          'sale_id': saleId,
          'product_id': item['product_id'],
          'product_name': item['product_name'],
          'quantity': item['quantity'],
          'unit_price': item['unit_price'],
          'unit_cost': item['unit_cost'],
          'line_total': item['line_total'],
        });
        for (final allocation in item['allocations'] as List<Map<String, Object?>>) {
          await txn.insert('sale_item_batch_allocations', {
            'sale_item_id': saleItemId,
            'batch_id': allocation['batch_id'],
            'quantity': allocation['quantity'],
            'unit_cost': allocation['unit_cost'],
          });
        }
        final productId = item['product_id'] as int;
        await txn.update('products', {
          'quantity': remaining[productId]!, 'updated_at': now,
        }, where: 'id=?', whereArgs: [productId]);
        await txn.insert('stock_movements', {
          'product_id': productId, 'type': 'out', 'quantity': item['quantity'],
          'note': 'بيع رقم $saleId', 'created_at': now,
        });
      }
      for (final entry in batchRemaining.entries) {
        await txn.update('stock_batches', {'remaining_quantity': entry.value},
          where: 'id=?', whereArgs: [entry.key]);
      }
      final remainder = _roundMoney(total - paidAmount);
      if (customerId != null && remainder > 0.001) {
        await txn.insert('entries', {
          'customer_id': customerId, 'type': 'debt', 'amount': remainder,
          'note': 'باقي فاتورة البيع رقم $saleId', 'created_at': now,
        });
      }
      return saleId;
    });
    await _refreshAutomaticBackup();
    return result;
  }

  Future<List<Map<String, Object?>>> getSales({DateTime? from, DateTime? to}) async {
    final db = await database;
    final where = <String>[];
    final args = <Object?>[];
    if (from != null) { where.add('s.created_at >= ?'); args.add(from.toIso8601String()); }
    if (to != null) { where.add('s.created_at < ?'); args.add(to.toIso8601String()); }
    return db.rawQuery('''
      SELECT s.*, c.name AS customer_name,
        (SELECT COUNT(*) FROM sale_items si WHERE si.sale_id=s.id) AS item_count
      FROM sales s LEFT JOIN customers c ON c.id=s.customer_id
      ${where.isEmpty ? '' : 'WHERE ${where.join(' AND ')}'}
      ORDER BY s.created_at DESC, s.id DESC
    ''', args);
  }

  Future<List<Map<String, Object?>>> getRecentOperations({int limit = 4}) async {
    final db = await database;
    return db.rawQuery('''
      SELECT * FROM (
        SELECT 'sale' AS type, s.id AS id, s.total AS amount,
          s.created_at AS created_at, COALESCE(c.name, 'زبون نقدي') AS label
        FROM sales s LEFT JOIN customers c ON c.id=s.customer_id
        UNION ALL
        SELECT 'payment' AS type, e.id AS id, e.amount AS amount,
          e.created_at AS created_at, c.name AS label
        FROM entries e INNER JOIN customers c ON c.id=e.customer_id
        WHERE e.type='payment'
      )
      ORDER BY created_at DESC, id DESC
      LIMIT ?
    ''', [limit]);
  }

  Future<List<Map<String, Object?>>> getSaleItems(int saleId) async {
    final db = await database;
    return db.query('sale_items', where: 'sale_id=?', whereArgs: [saleId]);
  }

  Future<Map<String, Object?>> getSalesTotals(DateTime month) async {
    final db = await database;
    final start = DateTime(month.year, month.month, 1).toIso8601String();
    final end = DateTime(month.year, month.month + 1, 1).toIso8601String();
    final rows = await db.rawQuery('''
      SELECT COALESCE(SUM(CASE WHEN subtotal>0 THEN subtotal ELSE total END),0) AS sales,
        COALESCE(SUM(paid),0) AS collected, COUNT(*) AS count
      FROM sales WHERE created_at >= ? AND created_at < ?
    ''', [start, end]);
    final costRows = await db.rawQuery('''
      SELECT COALESCE(SUM(si.quantity * si.unit_cost),0) AS cost
      FROM sale_items si JOIN sales s ON s.id=si.sale_id
      WHERE s.created_at >= ? AND s.created_at < ?
    ''', [start, end]);
    final expenseRows = await db.rawQuery('''
      SELECT COALESCE(SUM(amount),0) AS expenses FROM expenses
      WHERE created_at >= ? AND created_at < ? AND category!='supplier_payment'
    ''', [start, end]);
    return {
      ...rows.first,
      'cost': costRows.first['cost'],
      'expenses': expenseRows.first['expenses'],
    };
  }

  Future<Map<String, Object?>> getExpirySettings() async {
    final db = await database;
    final rows = await db.query('expiry_settings', where: 'id=1', limit: 1);
    return rows.isEmpty ? {'id': 1, 'alert_days': 30, 'daily_notification': 1} : rows.first;
  }

  Future<void> saveExpirySettings({required int alertDays, required bool dailyNotification}) async {
    if (alertDays < 0 || alertDays > 3650) throw ArgumentError('مدة التنبيه غير صالحة');
    final db = await database;
    await db.insert('expiry_settings', {
      'id': 1,
      'alert_days': alertDays,
      'daily_notification': dailyNotification ? 1 : 0,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
    await _refreshAutomaticBackup();
  }

  Future<List<Map<String, Object?>>> getExpiryAlerts({int? alertDays}) async {
    final db = await database;
    final days = alertDays ?? ((await getExpirySettings())['alert_days'] as num).toInt();
    return db.rawQuery("""
      SELECT b.*, p.name AS product_name, s.name AS supplier_name,
        inv.invoice_number,
        CAST(julianday(date(b.expiry_date))-julianday(date('now','localtime')) AS INTEGER) AS days_left
      FROM stock_batches b
      INNER JOIN products p ON p.id=b.product_id
      INNER JOIN suppliers s ON s.id=b.supplier_id
      INNER JOIN purchase_items pi ON pi.id=b.purchase_item_id
      INNER JOIN purchase_invoices inv ON inv.id=pi.invoice_id
      WHERE b.remaining_quantity>0 AND b.expiry_date IS NOT NULL
        AND date(b.expiry_date)<=date('now','localtime','+' || ? || ' days')
      ORDER BY date(b.expiry_date), b.received_at
    """, [days]);
  }

  Future<List<Map<String, Object?>>> getStockBatches({int? productId}) async {
    final db = await database;
    return db.rawQuery("""
      SELECT b.*, p.name AS product_name, s.name AS supplier_name,
        inv.invoice_number, inv.id AS invoice_id
      FROM stock_batches b
      INNER JOIN products p ON p.id=b.product_id
      INNER JOIN suppliers s ON s.id=b.supplier_id
      INNER JOIN purchase_items pi ON pi.id=b.purchase_item_id
      INNER JOIN purchase_invoices inv ON inv.id=pi.invoice_id
      ${productId == null ? '' : 'WHERE b.product_id=?'}
      ORDER BY date(b.expiry_date) IS NULL, date(b.expiry_date), b.received_at
    """, productId == null ? [] : [productId]);
  }

  Future<int> createSupplierReturn({
    required int invoiceId,
    required List<Map<String, Object?>> items,
    required String reason,
    String settlementMethod = 'next_invoice',
    int? settlementInvoiceId,
    String note = '',
  }) async {
    const allowedReasons = {'damaged', 'expired', 'order_error', 'other'};
    if (items.isEmpty || !allowedReasons.contains(reason)) {
      throw ArgumentError('بيانات مرتجع المورد غير صالحة');
    }
    if (settlementMethod != 'cash_refund' && settlementMethod != 'next_invoice') {
      throw ArgumentError('طريقة تسوية المرتجع غير صالحة');
    }
    final db = await database;
    final result = await db.transaction((txn) async {
      final invoices = await txn.query('purchase_invoices', where: 'id=?', whereArgs: [invoiceId]);
      if (invoices.isEmpty) throw StateError('فاتورة الشراء غير موجودة');
      final invoice = invoices.first;
      final supplierId = invoice['supplier_id'] as int;
      final prepared = <Map<String, Object?>>[];
      final batchRemaining = <int, double>{};
      var total = 0.0;

      for (final line in items) {
        final purchaseItemId = line['purchase_item_id'] as int?;
        final batchId = line['batch_id'] as int?;
        final quantity = (line['quantity'] as num?)?.toDouble() ?? 0;
        if (purchaseItemId == null || batchId == null || quantity <= 0) {
          throw ArgumentError('حدد صنفاً ودفعة وكمية صحيحة للمرتجع');
        }
        final purchaseItems = await txn.query('purchase_items',
          where: 'id=? AND invoice_id=?', whereArgs: [purchaseItemId, invoiceId]);
        if (purchaseItems.isEmpty) throw StateError('الصنف لا يتبع فاتورة الشراء المحددة');
        final batches = await txn.query('stock_batches',
          where: 'id=? AND purchase_item_id=? AND supplier_id=?',
          whereArgs: [batchId, purchaseItemId, supplierId]);
        if (batches.isEmpty) throw StateError('دفعة المخزون لا تتبع المورد والفاتورة المحددين');
        final batch = batches.first;
        final remaining = batchRemaining[batchId] ?? (batch['remaining_quantity'] as num).toDouble();
        if (quantity > remaining) throw StateError('كمية المرتجع أكبر من المتبقي في الدفعة');
        batchRemaining[batchId] = remaining - quantity;
        final unitCost = (batch['unit_cost'] as num).toDouble();
        prepared.add({
          'purchase_item_id': purchaseItemId,
          'batch_id': batchId,
          'product_id': batch['product_id'],
          'quantity': quantity,
          'unit_cost': unitCost,
        });
        total += quantity * unitCost;
      }
      if (total <= 0) throw StateError('قيمة المرتجع يجب أن تكون أكبر من صفر');

      final alreadyAllocated = await txn.rawQuery(
        'SELECT COALESCE(SUM(amount),0) AS amount FROM supplier_return_settlements WHERE invoice_id=?',
        [invoiceId],
      );
      final sourceRemaining = ((invoice['total'] as num).toDouble() -
        (invoice['paid'] as num).toDouble() -
        ((alreadyAllocated.first['amount'] as num).toDouble())).clamp(0.0, double.infinity).toDouble();
      final sourceOffset = total < sourceRemaining ? total : sourceRemaining;
      final excess = total - sourceOffset;
      final cashRefundAmount = settlementMethod == 'cash_refund' ? excess : 0.0;
      int? targetInvoiceId;
      if (excess > 0.000001 && settlementMethod == 'next_invoice') {
        if (settlementInvoiceId == null || settlementInvoiceId <= invoiceId) {
          throw StateError('اختر فاتورة شراء لاحقة لتطبيق رصيد المرتجع عليها');
        }
        final targets = await txn.query('purchase_invoices',
          where: 'id=? AND supplier_id=?', whereArgs: [settlementInvoiceId, supplierId]);
        if (targets.isEmpty) throw StateError('الفاتورة المستهدفة لا تخص هذا المورد');
        final target = targets.first;
        final targetAllocated = await txn.rawQuery(
          'SELECT COALESCE(SUM(amount),0) AS amount FROM supplier_return_settlements WHERE invoice_id=?',
          [settlementInvoiceId],
        );
        final targetRemaining = (target['total'] as num).toDouble() -
          (target['paid'] as num).toDouble() -
          ((targetAllocated.first['amount'] as num).toDouble());
        if (excess > targetRemaining + 0.000001) {
          throw StateError('قيمة الخصم أكبر من المبلغ المتبقي في الفاتورة اللاحقة');
        }
        targetInvoiceId = settlementInvoiceId;
      }

      final now = DateTime.now().toIso8601String();
      final returnId = await txn.insert('supplier_returns', {
        'invoice_id': invoiceId,
        'supplier_id': supplierId,
        'amount': total,
        'reason': reason,
        'settlement_method': settlementMethod,
        'settled': (sourceOffset + cashRefundAmount + (targetInvoiceId != null ? excess : 0)) >= total - 0.000001 ? 1 : 0,
        'created_at': now,
        'note': note,
      });

      for (final line in prepared) {
        final productId = line['product_id'] as int;
        final quantity = line['quantity'] as double;
        final batchId = line['batch_id'] as int;
        final productRows = await txn.query('products', where: 'id=?', whereArgs: [productId]);
        if (productRows.isEmpty) throw StateError('الصنف المرتبط بالدفعة غير موجود');
        final productQuantity = (productRows.first['quantity'] as num).toDouble();
        if (quantity > productQuantity) throw StateError('كمية المخزون الإجمالية غير كافية للمرتجع');
        await txn.update('stock_batches', {'remaining_quantity': batchRemaining[batchId]},
          where: 'id=?', whereArgs: [batchId]);
        await txn.update('products', {
          'quantity': productQuantity - quantity,
          'updated_at': now,
        }, where: 'id=?', whereArgs: [productId]);
        await txn.insert('supplier_return_items', {
          'return_id': returnId,
          'purchase_item_id': line['purchase_item_id'],
          'batch_id': batchId,
          'quantity': quantity,
          'unit_cost': line['unit_cost'],
        });
        await txn.insert('inventory_adjustments', {
          'product_id': productId,
          'batch_id': batchId,
          'type': 'supplier_return',
          'quantity': quantity,
          'unit_cost': line['unit_cost'],
          'reference_id': returnId,
          'note': note,
          'created_at': now,
        });
        await txn.insert('stock_movements', {
          'product_id': productId,
          'type': 'out',
          'quantity': quantity,
          'note': 'مرتجع للمورد رقم $returnId',
          'created_at': now,
        });
      }
      if (sourceOffset > 0.000001) {
        await txn.insert('supplier_return_settlements', {
          'return_id': returnId,
          'invoice_id': invoiceId,
          'amount': sourceOffset,
          'created_at': now,
        });
      }
      if (targetInvoiceId != null && excess > 0.000001) {
        await txn.insert('supplier_return_settlements', {
          'return_id': returnId,
          'invoice_id': targetInvoiceId,
          'amount': excess,
          'created_at': now,
        });
      }
      if (cashRefundAmount > 0.000001) {
        await txn.insert('supplier_return_cash_refunds', {
          'return_id': returnId,
          'amount': cashRefundAmount,
          'refunded_at': now,
          'note': note,
        });
      }
      await _refreshPurchaseInvoiceStatus(txn, invoiceId);
      if (targetInvoiceId != null) await _refreshPurchaseInvoiceStatus(txn, targetInvoiceId);
      return returnId;
    });
    await _refreshAutomaticBackup();
    return result;
  }

  Future<int> disposeStockBatch({
    required int batchId,
    required double quantity,
    required String reason,
    String note = '',
  }) async {
    if (quantity <= 0 || (reason != 'damage' && reason != 'expiry')) {
      throw ArgumentError('بيانات تسوية المخزون غير صالحة');
    }
    final db = await database;
    final result = await db.transaction((txn) async {
      final rows = await txn.query('stock_batches', where: 'id=?', whereArgs: [batchId]);
      if (rows.isEmpty) throw StateError('دفعة المخزون غير موجودة');
      final batch = rows.first;
      final remaining = (batch['remaining_quantity'] as num).toDouble();
      if (quantity > remaining) throw StateError('الكمية المطلوبة أكبر من المتبقي في الدفعة');
      if (reason == 'expiry') {
        final expiry = DateTime.tryParse(batch['expiry_date']?.toString() ?? '');
        final now = DateTime.now();
        if (expiry == null || !DateTime(expiry.year, expiry.month, expiry.day).isBefore(DateTime(now.year, now.month, now.day))) {
          throw StateError('لا يمكن تسجيل إتلاف صلاحية قبل انتهاء المنتج');
        }
      }
      final productId = batch['product_id'] as int;
      final productRows = await txn.query('products', where: 'id=?', whereArgs: [productId]);
      if (productRows.isEmpty) throw StateError('الصنف المرتبط بالدفعة غير موجود');
      final product = productRows.first;
      final productQuantity = (product['quantity'] as num).toDouble();
      if (quantity > productQuantity) throw StateError('كمية المخزون الإجمالية غير كافية');
      final unitCost = (batch['unit_cost'] as num).toDouble();
      final now = DateTime.now().toIso8601String();
      await txn.update('stock_batches', {'remaining_quantity': remaining - quantity},
        where: 'id=?', whereArgs: [batchId]);
      await txn.update('products', {'quantity': productQuantity - quantity, 'updated_at': now},
        where: 'id=?', whereArgs: [productId]);
      await txn.insert('inventory_adjustments', {
        'product_id': productId, 'batch_id': batchId, 'type': reason,
        'quantity': quantity, 'unit_cost': unitCost, 'reference_id': batchId,
        'note': note, 'created_at': now,
      });
      await txn.insert('stock_movements', {
        'product_id': productId, 'type': 'out', 'quantity': quantity,
        'note': reason == 'expiry' ? 'إتلاف منتج منتهي الصلاحية - $note' : 'إتلاف تالف - $note',
        'created_at': now,
      });
      return txn.insert('expenses', {
        'title': reason == 'expiry' ? 'خسارة إتلاف منتج منتهي - ${product['name']}' : 'خسارة إتلاف منتج تالف - ${product['name']}',
        'category': 'inventory_loss',
        'amount': quantity * unitCost,
        'note': note,
        'created_at': now,
      });
    });
    await _refreshAutomaticBackup();
    return result;
  }

  Future<int> replaceExpiredBatch({
    required int batchId,
    required double quantity,
    required DateTime newExpiryDate,
    String note = '',
  }) async {
    if (quantity <= 0) throw ArgumentError('الكمية غير صالحة');
    final db = await database;
    final result = await db.transaction((txn) async {
      final rows = await txn.query('stock_batches', where: 'id=?', whereArgs: [batchId]);
      if (rows.isEmpty) throw StateError('دفعة المخزون غير موجودة');
      final old = rows.first;
      final oldExpiry = DateTime.tryParse(old['expiry_date']?.toString() ?? '');
      final today = DateTime.now();
      if (oldExpiry == null || !DateTime(oldExpiry.year, oldExpiry.month, oldExpiry.day).isBefore(DateTime(today.year, today.month, today.day))) {
        throw StateError('الاستبدال متاح للمنتجات المنتهية الصلاحية فقط');
      }
      final remaining = (old['remaining_quantity'] as num).toDouble();
      if (quantity > remaining) throw StateError('الكمية المطلوبة أكبر من المتبقي في الدفعة');
      if (!newExpiryDate.isAfter(DateTime(today.year, today.month, today.day))) {
        throw ArgumentError('تاريخ صلاحية البديل يجب أن يكون في المستقبل');
      }
      final productId = old['product_id'] as int;
      final supplierId = old['supplier_id'] as int;
      final unitCost = (old['unit_cost'] as num).toDouble();
      final now = DateTime.now().toIso8601String();
      final nextBatchId = await txn.insert('stock_batches', {
        'purchase_item_id': old['purchase_item_id'],
        'supplier_id': supplierId,
        'product_id': productId,
        'received_at': now,
        'expiry_date': newExpiryDate.toIso8601String().substring(0, 10),
        'original_quantity': quantity,
        'remaining_quantity': quantity,
        'unit_cost': unitCost,
      });
      await txn.update('stock_batches', {'remaining_quantity': remaining - quantity},
        where: 'id=?', whereArgs: [batchId]);
      for (final type in ['replacement_out', 'replacement_in']) {
        await txn.insert('inventory_adjustments', {
          'product_id': productId,
          'batch_id': type == 'replacement_out' ? batchId : nextBatchId,
          'type': type,
          'quantity': quantity,
          'unit_cost': unitCost,
          'reference_id': nextBatchId,
          'note': note,
          'created_at': now,
        });
      }
      await txn.insert('stock_movements', {
        'product_id': productId, 'type': 'out', 'quantity': quantity,
        'note': 'إخراج دفعة منتهية للاستبدال - $note', 'created_at': now,
      });
      await txn.insert('stock_movements', {
        'product_id': productId, 'type': 'in', 'quantity': quantity,
        'note': 'إدخال دفعة بديلة - $note', 'created_at': now,
      });
      return nextBatchId;
    });
    await _refreshAutomaticBackup();
    return result;
  }

  Future<List<Map<String, Object?>>> getProducts({String query = ''}) async {
    final db = await database;
    return db.rawQuery("""
      SELECT p.*,
        COALESCE((SELECT SUM(b.remaining_quantity) FROM stock_batches b
          WHERE b.product_id=p.id AND b.remaining_quantity>0
            AND b.expiry_date IS NOT NULL AND date(b.expiry_date)<date('now','localtime')),0) AS expired_quantity,
        (SELECT MIN(date(b.expiry_date)) FROM stock_batches b
          WHERE b.product_id=p.id AND b.remaining_quantity>0
            AND b.expiry_date IS NOT NULL AND date(b.expiry_date)>=date('now','localtime')) AS next_expiry,
        CASE
          WHEN EXISTS(SELECT 1 FROM stock_batches b WHERE b.product_id=p.id
            AND b.remaining_quantity>0 AND b.expiry_date IS NOT NULL
            AND date(b.expiry_date)<date('now','localtime')) THEN 'expired'
          WHEN EXISTS(SELECT 1 FROM stock_batches b WHERE b.product_id=p.id
            AND b.remaining_quantity>0 AND b.expiry_date IS NOT NULL
            AND date(b.expiry_date)<=date('now','localtime','+' ||
              COALESCE((SELECT alert_days FROM expiry_settings WHERE id=1),30) || ' days')) THEN 'soon'
          ELSE 'ok'
        END AS expiry_status
      FROM products p
      WHERE COALESCE(p.is_archived,0)=0
        AND (p.name LIKE ? OR p.category LIKE ? OR p.barcode LIKE ?)
      ORDER BY p.name COLLATE NOCASE
    """, ['%$query%', '%$query%', '%$query%']);
  }

  Future<List<Map<String, Object?>>> getLowStockProducts() async {
    final db = await database;
    return db.query('products',
      where: 'COALESCE(is_archived,0)=0 AND quantity <= min_quantity',
      orderBy: 'quantity ASC, name COLLATE NOCASE');
  }

  Future<int> saveProduct(Map<String, Object?> product) async {
    final db = await database;
    final now = DateTime.now().toIso8601String();
    final values = <String, Object?>{...product, 'updated_at': now};
    late final int savedId;
    if (values['id'] == null) {
      values['created_at'] = now;
      savedId = await db.transaction((txn) async {
        final duplicates = await txn.rawQuery('''
          SELECT id FROM products
          WHERE lower(trim(name))=lower(trim(?)) AND buy_price=? AND sell_price=?
          LIMIT 1
        ''', [values['name'], values['buy_price'], values['sell_price']]);
        if (duplicates.isNotEmpty) {
          throw StateError('هذا المنتج موجود بالفعل بنفس الاسم وسعر الشراء وسعر البيع');
        }
        return txn.insert('products', values..remove('id'));
      });
    } else {
      final id = values.remove('id') as int;
      savedId = await db.transaction((txn) async {
        final rows = await txn.query('products', where: 'id=?', whereArgs: [id]);
        if (rows.isEmpty) throw StateError('المنتج غير موجود');
        final duplicates = await txn.rawQuery('''
          SELECT id FROM products
          WHERE lower(trim(name))=lower(trim(?)) AND buy_price=? AND sell_price=? AND id!=?
          LIMIT 1
        ''', [values['name'], values['buy_price'], values['sell_price'], id]);
        if (duplicates.isNotEmpty) {
          throw StateError('يوجد منتج آخر بنفس الاسم وسعر الشراء وسعر البيع');
        }
        final current = (rows.first['quantity'] as num).toDouble();
        final next = (values['quantity'] as num?)?.toDouble() ?? current;
        final batchRows = await txn.rawQuery(
          'SELECT COALESCE(SUM(remaining_quantity),0) AS quantity FROM stock_batches WHERE product_id=?',
          [id],
        );
        final tracked = (batchRows.first['quantity'] as num).toDouble();
        if (next < tracked - 0.000001) {
          throw StateError('لا يمكن تخفيض الكمية إلى أقل من مجموع دفعات الشراء المتبقية. استخدم تسوية الدفعة من تفاصيل الصلاحية.');
        }
        await txn.update('products', values, where: 'id=?', whereArgs: [id]);
        final delta = next - current;
        if (delta.abs() > 0.000001) {
          await txn.insert('stock_movements', {
            'product_id': id,
            'type': delta > 0 ? 'in' : 'out',
            'quantity': delta.abs(),
            'note': 'تعديل كمية المنتج من بطاقة المنتج',
            'created_at': now,
          });
        }
        return id;
      });
    }
    await _refreshAutomaticBackup();
    return savedId;
  }

  Future<void> archiveProduct(int productId) async {
    final db = await database;
    await db.transaction((txn) async {
      final rows = await txn.query('products', where: 'id=?', whereArgs: [productId]);
      if (rows.isEmpty) throw StateError('المنتج غير موجود');
      final quantity = (rows.first['quantity'] as num).toDouble();
      final batches = await txn.rawQuery(
        'SELECT COALESCE(SUM(remaining_quantity),0) AS quantity FROM stock_batches WHERE product_id=?',
        [productId],
      );
      final batchQuantity = (batches.first['quantity'] as num).toDouble();
      if (quantity > 0.000001 || batchQuantity > 0.000001) {
        throw StateError('لا يمكن إخفاء المنتج قبل أن تصبح كميته ودفعاته المتبقية صفراً');
      }
      await txn.update('products', {'is_archived': 1, 'updated_at': DateTime.now().toIso8601String()},
        where: 'id=?', whereArgs: [productId]);
    });
    await _refreshAutomaticBackup();
  }

  Future<void> adjustStock(int productId, String type, double quantity, String note) async {
    if (quantity <= 0 || (type != 'in' && type != 'out')) throw ArgumentError('حركة مخزون غير صالحة');
    final db = await database;
    await db.transaction((txn) async {
      final rows = await txn.query('products', where: 'id=?', whereArgs: [productId]);
      if (rows.isEmpty) throw StateError('المنتج غير موجود');
      final current = (rows.first['quantity'] as num).toDouble();
      final batchRows = await txn.rawQuery(
        'SELECT COALESCE(SUM(remaining_quantity),0) AS quantity FROM stock_batches WHERE product_id=?',
        [productId],
      );
      final batchQuantity = (batchRows.first['quantity'] as num).toDouble();
      final legacyAvailable = (current - batchQuantity).clamp(0.0, double.infinity).toDouble();
      if (type == 'out' && quantity > legacyAvailable + 0.000001) {
        throw StateError('الكمية المطلوبة مرتبطة بدفعات شراء. استخدم تسوية الدفعة من تفاصيل الصلاحية.');
      }
      final next = type == 'in' ? current + quantity : current - quantity;
      await txn.update('products', {'quantity': next, 'updated_at': DateTime.now().toIso8601String()},
        where: 'id=?', whereArgs: [productId]);
      await txn.insert('stock_movements', {'product_id': productId, 'type': type,
        'quantity': quantity, 'note': note, 'created_at': DateTime.now().toIso8601String()});
    });
    await _refreshAutomaticBackup();
  }

  Future<double> getExpensesTotal() async {
    final db = await database;
    final rows = await db.rawQuery("SELECT COALESCE(SUM(amount),0) total FROM expenses WHERE category!='supplier_payment'");
    return (rows.first['total'] as num).toDouble();
  }

  Future<double> getSupplierPaymentsTotal() async {
    final db = await database;
    final rows = await db.rawQuery('SELECT COALESCE(SUM(amount),0) AS total FROM purchase_payments');
    return (rows.first['total'] as num).toDouble();
  }

  Future<List<Map<String, Object?>>> getExpenses() async {
    final db = await database;
    return db.query('expenses', orderBy: 'created_at DESC, id DESC');
  }

  Future<int> addExpense({required String title, required String category, required double amount, required String note}) async {
    final db = await database;
    final id = await db.insert('expenses', {'title': title, 'category': category, 'amount': amount,
      'note': note, 'created_at': DateTime.now().toIso8601String()});
    await _refreshAutomaticBackup();
    return id;
  }

  Future<void> deleteExpense(int id) async {
    final db = await database;
    final linked = await db.query('purchase_payments', columns: ['id'], where: 'expense_id=?', whereArgs: [id], limit: 1);
    if (linked.isNotEmpty) throw StateError('لا يمكن حذف دفعة مورد مرتبطة بفاتورة شراء');
    await db.delete('expenses', where: 'id=?', whereArgs: [id]);
    await _refreshAutomaticBackup();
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
    final id = await db.insert('customers', customer.toMap()..remove('id'));
    await _refreshAutomaticBackup();
    return id;
  }

  Future<void> updateCustomer(Customer customer) async {
    if (customer.id == null) return;
    final db = await database;
    await db.update('customers', customer.toMap()..remove('id'),
        where: 'id=?', whereArgs: [customer.id]);
    await _refreshAutomaticBackup();
  }

  Future<void> deleteCustomer(int id) async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.delete('entries', where: 'customer_id=?', whereArgs: [id]);
      await txn.delete('customers', where: 'id=?', whereArgs: [id]);
    });
    await _refreshAutomaticBackup();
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
    final id = await db.insert('entries', entry.toMap()..remove('id'));
    await _refreshAutomaticBackup();
    return id;
  }

  Future<void> updateEntry(LedgerEntry entry) async {
    if (entry.id == null) return;
    final db = await database;
    await db.update('entries', entry.toMap()..remove('id'),
        where: 'id=?', whereArgs: [entry.id]);
    await _refreshAutomaticBackup();
  }

  Future<void> deleteEntry(int id) async {
    final db = await database;
    await db.delete('entries', where: 'id=?', whereArgs: [id]);
    await _refreshAutomaticBackup();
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
      'version': 13,
      'created_at': DateTime.now().toIso8601String(),
      'customers': customers,
      'entries': entries,
      'products': await db.query('products', orderBy: 'id'),
      'stock_movements': await db.query('stock_movements', orderBy: 'id'),
      'expenses': await db.query('expenses', orderBy: 'id'),
      'sales': await db.query('sales', orderBy: 'id'),
      'sale_items': await db.query('sale_items', orderBy: 'id'),
      'suppliers': await db.query('suppliers', orderBy: 'id'),
      'supplier_entries': await db.query('supplier_entries', orderBy: 'id'),
      'purchase_invoices': await db.query('purchase_invoices', orderBy: 'id'),
      'purchase_items': await db.query('purchase_items', orderBy: 'id'),
      'stock_batches': await db.query('stock_batches', orderBy: 'id'),
      'purchase_payments': await db.query('purchase_payments', orderBy: 'id'),
      'supplier_returns': await db.query('supplier_returns', orderBy: 'id'),
      'supplier_return_settlements': await db.query('supplier_return_settlements', orderBy: 'id'),
      'supplier_return_cash_refunds': await db.query('supplier_return_cash_refunds', orderBy: 'id'),
      'supplier_return_items': await db.query('supplier_return_items', orderBy: 'id'),
      'inventory_adjustments': await db.query('inventory_adjustments', orderBy: 'id'),
      'expiry_settings': await db.query('expiry_settings', orderBy: 'id'),
      'store_profile': await db.query('store_profile', where: 'id=1'),
      'sale_item_batch_allocations': await db.query('sale_item_batch_allocations', orderBy: 'id'),
    };
  }

  Future<void> _validateBackup(Map decoded, DatabaseExecutor db) async {
    final version = decoded['version'];
    if (decoded['format'] != 'daftar-almahal-backup' ||
        version is! int || version < 1 || version > 13) {
      throw const FormatException('ملف النسخة الاحتياطية غير صالح أو إصدارها غير مدعوم.');
    }

    // Reject unknown top-level keys before writing the safety copy or touching SQLite.
    // Keep all known table names here so older backup versions remain compatible.
    const allowedTopLevelKeys = <String>{
      'format', 'version', 'created_at',
      'customers', 'entries', 'products', 'stock_movements', 'expenses',
      'sales', 'sale_items', 'suppliers', 'supplier_entries',
      'purchase_invoices', 'purchase_items', 'stock_batches', 'purchase_payments',
      'supplier_returns', 'supplier_return_items', 'inventory_adjustments',
      'expiry_settings', 'supplier_return_settlements',
      'sale_item_batch_allocations', 'supplier_return_cash_refunds', 'store_profile',
    };
    final unknownTopLevelKeys = decoded.keys
        .where((key) => key is! String || !allowedTopLevelKeys.contains(key))
        .toList();
    if (unknownTopLevelKeys.isNotEmpty) {
      throw FormatException(
        'النسخة الاحتياطية تحتوي على بيانات غير معروفة: ${unknownTopLevelKeys.join(', ')}',
      );
    }

    final requiredTables = <String>[
      'customers', 'entries',
      if (version >= 2) 'products',
      if (version >= 2) 'stock_movements',
      if (version >= 2) 'expenses',
      if (version >= 3) 'sales',
      if (version >= 3) 'sale_items',
      if (version >= 4) 'suppliers',
      if (version >= 4) 'supplier_entries',
      if (version >= 5) 'purchase_invoices',
      if (version >= 5) 'purchase_items',
      if (version >= 5) 'stock_batches',
      if (version >= 5) 'purchase_payments',
      if (version >= 5) 'supplier_returns',
      if (version >= 5) 'supplier_return_items',
      if (version >= 5) 'inventory_adjustments',
      if (version >= 5) 'expiry_settings',
      if (version >= 6) 'supplier_return_settlements',
      if (version >= 7) 'sale_item_batch_allocations',
      if (version >= 8) 'supplier_return_cash_refunds',
      if (version >= 10) 'store_profile',
    ];

    // Check the live table schema before making a safety copy. The restore
    // transaction still enforces SQLite CHECK and foreign-key constraints.
    for (final table in requiredTables) {
      final rows = decoded[table];
      if (rows is! List || rows.any((row) => row is! Map)) {
        throw FormatException('النسخة الاحتياطية ناقصة أو تالفة: $table');
      }
      final schema = await db.rawQuery('PRAGMA table_info("$table")');
      if (schema.isEmpty) {
        throw FormatException('جدول غير معروف في قاعدة البيانات: $table');
      }
      final knownColumns = schema.map((column) => column['name'] as String).toSet();
      final requiredColumns = schema.where((column) =>
          (column['notnull'] as int? ?? 0) == 1 &&
          column['dflt_value'] == null &&
          (column['pk'] as int? ?? 0) == 0)
          .map((column) => column['name'] as String).toList();
      final primaryKeyColumns = schema.where((column) =>
          (column['pk'] as int? ?? 0) > 0)
          .map((column) => column['name'] as String).toList();
      final seenPrimaryKeys = <String>{};
      for (var index = 0; index < rows.length; index++) {
        final row = Map<String, Object?>.from(rows[index] as Map);
        final unknownColumns = row.keys.where((key) => !knownColumns.contains(key)).toList();
        if (unknownColumns.isNotEmpty) {
          throw FormatException('حقل غير معروف في $table (السطر ${index + 1}): ${unknownColumns.join(', ')}');
        }
        for (final column in requiredColumns) {
          if (!row.containsKey(column) || row[column] == null) {
            throw FormatException('بيانات ناقصة في $table: الحقل $column في السطر ${index + 1}.');
          }
        }
        if (primaryKeyColumns.isNotEmpty &&
            primaryKeyColumns.every((column) => row[column] != null)) {
          final key = primaryKeyColumns.map((column) => row[column].toString()).join('|');
          if (!seenPrimaryKeys.add(key)) {
            throw FormatException('معرّف مكرر في جدول $table: $key');
          }
        }
      }
    }
  }

  /// True when this installation already contains any store records.
  /// Used only to decide whether a first-time account login should restore
  /// cloud data instead of overwriting it with a newly created empty database.
  Future<bool> hasBusinessData() async {
    final db = await database;
    const tables = <String>[
      'customers', 'entries', 'products', 'stock_movements', 'expenses',
      'sales', 'sale_items', 'suppliers', 'supplier_entries',
      'purchase_invoices', 'purchase_items', 'stock_batches',
      'purchase_payments', 'supplier_returns', 'supplier_return_items',
      'inventory_adjustments', 'expiry_settings',
      'supplier_return_settlements', 'supplier_return_cash_refunds',
      'sale_item_batch_allocations',
    ];
    // expiry_settings contains a seeded default row on every installation;
    // store_profile is optional configuration, not evidence of store records.
    for (final table in tables) {
      final rows = await db.rawQuery('SELECT EXISTS(SELECT 1 FROM "$table" LIMIT 1) AS has_data');
      if ((rows.first['has_data'] as int? ?? 0) == 1) return true;
    }
    return false;
  }

  Future<void> importData(String jsonText) async {
    final decoded = jsonDecode(jsonText);
    if (decoded is! Map) {
      throw const FormatException('ملف النسخة الاحتياطية غير صالح.');
    }
    final db = await database;
    await _validateBackup(decoded, db);

    // Keep a recoverable snapshot of the current database before replacement.
    // The SQLite transaction below remains atomic; this file is an additional
    // safety net if a later app-level recovery is needed.
    final currentSnapshot = jsonEncode(await exportData());
    final databaseDirectory = await getDatabasesPath();
    final safetyCopy = File(p.join(databaseDirectory, 'pre_restore_backup.json'));
    await safetyCopy.writeAsString(currentSnapshot, flush: true);

    await db.transaction((txn) async {
      await txn.delete('entries');
      await txn.delete('store_profile');
      await txn.delete('customers');
      for (final item in decoded['customers'] as List) {
        await txn.insert('customers', Map<String, Object?>.from(item as Map));
      }
      for (final item in decoded['entries'] as List) {
        await txn.insert('entries', Map<String, Object?>.from(item as Map));
      }
      await txn.delete('sale_item_batch_allocations');
      await txn.delete('expiry_settings');
      await txn.delete('supplier_return_cash_refunds');
      await txn.delete('supplier_return_settlements');
      await txn.delete('supplier_return_items');
      await txn.delete('supplier_returns');
      await txn.delete('purchase_payments');
      await txn.delete('inventory_adjustments');
      await txn.delete('stock_batches');
      await txn.delete('purchase_items');
      await txn.delete('purchase_invoices');
      await txn.delete('stock_movements');
      await txn.delete('products');
      await txn.delete('expenses');
      if ((decoded['version'] as int) >= 2) {
        for (final item in (decoded['products'] as List? ?? [])) { await txn.insert('products', Map<String, Object?>.from(item as Map)); }
        for (final item in (decoded['stock_movements'] as List? ?? [])) { await txn.insert('stock_movements', Map<String, Object?>.from(item as Map)); }
        for (final item in (decoded['expenses'] as List? ?? [])) { await txn.insert('expenses', Map<String, Object?>.from(item as Map)); }
      }
      await txn.delete('supplier_entries');
      await txn.delete('suppliers');
      if ((decoded['version'] as int) >= 4) {
        for (final item in (decoded['suppliers'] as List? ?? [])) { await txn.insert('suppliers', Map<String, Object?>.from(item as Map)); }
        for (final item in (decoded['supplier_entries'] as List? ?? [])) { await txn.insert('supplier_entries', Map<String, Object?>.from(item as Map)); }
      }
      if ((decoded['version'] as int) >= 5) {
        for (final item in (decoded['purchase_invoices'] as List? ?? [])) { await txn.insert('purchase_invoices', Map<String, Object?>.from(item as Map)); }
        for (final item in (decoded['purchase_items'] as List? ?? [])) { await txn.insert('purchase_items', Map<String, Object?>.from(item as Map)); }
        for (final item in (decoded['stock_batches'] as List? ?? [])) { await txn.insert('stock_batches', Map<String, Object?>.from(item as Map)); }
        for (final item in (decoded['purchase_payments'] as List? ?? [])) { await txn.insert('purchase_payments', Map<String, Object?>.from(item as Map)); }
        for (final item in (decoded['supplier_returns'] as List? ?? [])) { await txn.insert('supplier_returns', Map<String, Object?>.from(item as Map)); }
        if ((decoded['version'] as int) >= 8) {
          for (final item in (decoded['supplier_return_cash_refunds'] as List? ?? [])) { await txn.insert('supplier_return_cash_refunds', Map<String, Object?>.from(item as Map)); }
        }
        if ((decoded['version'] as int) >= 6) {
          for (final item in (decoded['supplier_return_settlements'] as List? ?? [])) { await txn.insert('supplier_return_settlements', Map<String, Object?>.from(item as Map)); }
        }
        for (final item in (decoded['supplier_return_items'] as List? ?? [])) { await txn.insert('supplier_return_items', Map<String, Object?>.from(item as Map)); }
        for (final item in (decoded['inventory_adjustments'] as List? ?? [])) { await txn.insert('inventory_adjustments', Map<String, Object?>.from(item as Map)); }
        for (final item in (decoded['expiry_settings'] as List? ?? [])) { await txn.insert('expiry_settings', Map<String, Object?>.from(item as Map)); }
        if ((decoded['version'] as int) < 8) {
          await _backfillLegacySupplierCashRefunds(txn);
        }
      }
      await txn.delete('sale_items');
      await txn.delete('sales');
      if ((decoded['version'] as int) >= 3) {
        for (final item in (decoded['sales'] as List? ?? [])) { await txn.insert('sales', Map<String, Object?>.from(item as Map)); }
        await txn.execute('UPDATE sales SET subtotal=total WHERE subtotal=0 AND total>0');
        for (final item in (decoded['sale_items'] as List? ?? [])) { await txn.insert('sale_items', Map<String, Object?>.from(item as Map)); }
        if ((decoded['version'] as int) >= 7) {
          for (final item in (decoded['sale_item_batch_allocations'] as List? ?? [])) { await txn.insert('sale_item_batch_allocations', Map<String, Object?>.from(item as Map)); }
        }
      }
      if ((decoded['version'] as int) >= 10) {
        for (final item in (decoded['store_profile'] as List? ?? [])) {
          await txn.insert('store_profile', Map<String, Object?>.from(item as Map));
        }
      }
    });
    await _refreshAutomaticBackup();
  }
}
