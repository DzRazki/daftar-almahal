import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:daftar_almahal/db/app_database.dart';
import 'package:daftar_almahal/services/pos_snapshot.dart';
import 'package:daftar_almahal/services/pos_store.dart';
import 'package:daftar_almahal/services/pos_sync.dart';

class _Remote implements PosRemote {
  final List<MapEntry<String, Map<String, Object?>>> calls = [];
  final Set<String> seen = {};
  @override
  Future<dynamic> rpc(String fn, Map<String, Object?> params) async {
    calls.add(MapEntry(fn, params));
    final command = params['p_command'] as String?;
    final dup = command != null && !seen.add(command);
    if (fn == 'import_snapshot') {
      final payload = params['p_payload'] as Map;
      return {
        'products_new': (payload['products'] as List).length,
        'products_updated': 0,
        'customers_new': (payload['customers'] as List).length,
        'customers_updated': 0,
        'stock_added': 0,
        'balance_added': 0,
      };
    }
    if (fn == 'shop_totals') return {'products': 0};
    return {'duplicate': dup};
  }

  @override
  Future<void> insertCustomer(Map<String, Object?> row) async {}
  @override
  Future<List<Map<String, Object?>>> fetchProducts() async => [];
  @override
  Future<List<Map<String, Object?>>> fetchCustomers() async => [];
  @override
  Future<List<Map<String, Object?>>> fetchSales({int limit = 200}) async => [];
}

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  test('local snapshot carries sync ids, batches, legacy quantity and customer balances', () async {
    final db = AppDatabase.instance;
    final raw = await db.database;
    for (final t in [
      'sale_item_batch_allocations', 'sale_items', 'sales', 'stock_batches', 'purchase_items',
      'purchase_invoices', 'stock_movements', 'products', 'supplier_entries', 'suppliers',
      'entries', 'customers',
    ]) {
      await raw.delete(t);
    }
    final supplierId = await db.saveSupplier(
        name: 'مورد', phone: '', note: '', address: '', email: '', nif: '', rc: '', nis: '');
    final legacy = await db.saveProduct({
      'name': 'قديم', 'category': '', 'barcode': '',
      'buy_price': 10.0, 'sell_price': 15.0, 'quantity': 6.0, 'min_quantity': 0.0,
    });
    final invoiceId = await db.createPurchaseInvoice(
      supplierId: supplierId,
      items: [
        {'product_id': legacy, 'quantity': 4.0, 'unit_cost': 11.0, 'expiry_date': '2099-05-01T00:00:00.000'},
      ],
    );
    final customerId = await raw.insert('customers',
        {'name': 'زبون', 'phone': '0555', 'note': '', 'created_at': DateTime.now().toIso8601String()});
    await raw.insert('entries', {
      'customer_id': customerId, 'type': 'debt', 'amount': 80.0, 'note': '',
      'created_at': DateTime.now().toIso8601String(),
    });
    await raw.insert('entries', {
      'customer_id': customerId, 'type': 'payment', 'amount': 30.0, 'note': '',
      'created_at': DateTime.now().toIso8601String(),
    });

    // تحاكي سجلات قديمة لا تحمل UUID بعد ترقية قاعدة البيانات.
    await raw.delete('sync_outbox');
    await raw.update('products', {'sync_uuid': null}, where: 'id=?', whereArgs: [legacy]);
    await raw.update('customers', {'sync_uuid': null}, where: 'id=?', whereArgs: [customerId]);

    final snap = await buildLocalSnapshot(raw);
    expect(snap.products, hasLength(1));
    expect((await raw.query('products', where: 'id=?', whereArgs: [legacy])).single['sync_uuid'],
        matches(RegExp(r'^[0-9a-f-]{36}
    final p = snap.products.single;
    expect(p['id'], isA<String>());
    expect((p['id'] as String).length, 36);
    expect(p['sale_price'], 15.0);
    final batches = p['batches'] as List;
    expect(batches, hasLength(1));
    expect((batches.single as Map)['expiry_date'], '2099-05-01');
    expect((batches.single as Map)['qty'], 4.0);
    expect(snap.customers.single['balance'], 50.0);
    expect(snap.balances, 50.0);

    // نفس اللقطة تُرفع على دفعات، وكل دفعة بمعرّف أمر مختلف
    final remote = _Remote();
    final report = await uploadSnapshot(remote, 'shop-1', snap, chunkSize: 1);
    final imports = remote.calls.where((c) => c.key == 'import_snapshot').toList();
    expect(imports.length, 2); // صنف واحد + زبون واحد
    expect(report.productsNew, 1);
    expect(report.customersNew, 1);
    expect(remote.calls.last.key, 'shop_totals');

    // شراء جديد يُرسل كتعريف صنف + استلام بمعرّف = sync_uuid للدفعة
    final store = await PosStore.openAt(inMemoryDatabasePath);
    final sync = PosSync(store, remote);
    final before = remote.calls.length;
    await pushPurchaseToCenter(raw, sync, 'shop-1', invoiceId);
    final received = remote.calls.skip(before).where((c) => c.key == 'receive_stock').toList();
    expect(received, hasLength(1));
    final batchUuid = (await raw.query('stock_batches')).single['sync_uuid'];
    expect(received.single.value['p_command'], batchUuid);
    expect(received.single.value['p_qty'], 4.0);
    expect(received.single.value['p_expiry'], '2099-05-01');

    // إعادة إرسال الشراء نفسه لا تُنتج أمراً جديداً بمعرّف مختلف
    final again = remote.calls.length;
    await pushPurchaseToCenter(raw, sync, 'shop-1', invoiceId);
    final received2 = remote.calls.skip(again).where((c) => c.key == 'receive_stock').toList();
    expect(received2.single.value['p_command'], batchUuid);
    await store.close();
  });
}
)));
    expect((await raw.query('customers', where: 'id=?', whereArgs: [customerId])).single['sync_uuid'],
        matches(RegExp(r'^[0-9a-f-]{36}
    final p = snap.products.single;
    expect(p['id'], isA<String>());
    expect((p['id'] as String).length, 36);
    expect(p['sale_price'], 15.0);
    final batches = p['batches'] as List;
    expect(batches, hasLength(1));
    expect((batches.single as Map)['expiry_date'], '2099-05-01');
    expect((batches.single as Map)['qty'], 4.0);
    expect(snap.customers.single['balance'], 50.0);
    expect(snap.balances, 50.0);

    // نفس اللقطة تُرفع على دفعات، وكل دفعة بمعرّف أمر مختلف
    final remote = _Remote();
    final report = await uploadSnapshot(remote, 'shop-1', snap, chunkSize: 1);
    final imports = remote.calls.where((c) => c.key == 'import_snapshot').toList();
    expect(imports.length, 2); // صنف واحد + زبون واحد
    expect(report.productsNew, 1);
    expect(report.customersNew, 1);
    expect(remote.calls.last.key, 'shop_totals');

    // شراء جديد يُرسل كتعريف صنف + استلام بمعرّف = sync_uuid للدفعة
    final store = await PosStore.openAt(inMemoryDatabasePath);
    final sync = PosSync(store, remote);
    final before = remote.calls.length;
    await pushPurchaseToCenter(raw, sync, 'shop-1', invoiceId);
    final received = remote.calls.skip(before).where((c) => c.key == 'receive_stock').toList();
    expect(received, hasLength(1));
    final batchUuid = (await raw.query('stock_batches')).single['sync_uuid'];
    expect(received.single.value['p_command'], batchUuid);
    expect(received.single.value['p_qty'], 4.0);
    expect(received.single.value['p_expiry'], '2099-05-01');

    // إعادة إرسال الشراء نفسه لا تُنتج أمراً جديداً بمعرّف مختلف
    final again = remote.calls.length;
    await pushPurchaseToCenter(raw, sync, 'shop-1', invoiceId);
    final received2 = remote.calls.skip(again).where((c) => c.key == 'receive_stock').toList();
    expect(received2.single.value['p_command'], batchUuid);
    await store.close();
  });
}
)));
    final p = snap.products.single;
    expect(p['id'], isA<String>());
    expect((p['id'] as String).length, 36);
    expect(p['sale_price'], 15.0);
    final batches = p['batches'] as List;
    expect(batches, hasLength(1));
    expect((batches.single as Map)['expiry_date'], '2099-05-01');
    expect((batches.single as Map)['qty'], 4.0);
    expect(snap.customers.single['balance'], 50.0);
    expect(snap.balances, 50.0);

    // نفس اللقطة تُرفع على دفعات، وكل دفعة بمعرّف أمر مختلف
    final remote = _Remote();
    final report = await uploadSnapshot(remote, 'shop-1', snap, chunkSize: 1);
    final imports = remote.calls.where((c) => c.key == 'import_snapshot').toList();
    expect(imports.length, 2); // صنف واحد + زبون واحد
    expect(report.productsNew, 1);
    expect(report.customersNew, 1);
    expect(remote.calls.last.key, 'shop_totals');

    // شراء جديد يُرسل كتعريف صنف + استلام بمعرّف = sync_uuid للدفعة
    final store = await PosStore.openAt(inMemoryDatabasePath);
    final sync = PosSync(store, remote);
    final before = remote.calls.length;
    await pushPurchaseToCenter(raw, sync, 'shop-1', invoiceId);
    final received = remote.calls.skip(before).where((c) => c.key == 'receive_stock').toList();
    expect(received, hasLength(1));
    final batchUuid = (await raw.query('stock_batches')).single['sync_uuid'];
    expect(received.single.value['p_command'], batchUuid);
    expect(received.single.value['p_qty'], 4.0);
    expect(received.single.value['p_expiry'], '2099-05-01');

    // إعادة إرسال الشراء نفسه لا تُنتج أمراً جديداً بمعرّف مختلف
    final again = remote.calls.length;
    await pushPurchaseToCenter(raw, sync, 'shop-1', invoiceId);
    final received2 = remote.calls.skip(again).where((c) => c.key == 'receive_stock').toList();
    expect(received2.single.value['p_command'], batchUuid);
    await store.close();
  });
}
