import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:daftar_almahal/db/app_database.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  test('same new product on separate purchase invoices aggregates stock but keeps batches', () async {
    final db = AppDatabase.instance;
    final supplierId = await db.saveSupplier(
      name: 'مورد اختبار تجميع المخزون',
      phone: '',
      note: '',
    );

    await db.createPurchaseInvoice(
      supplierId: supplierId,
      invoiceNumber: 'COCA-1',
      items: [
        {
          'product_name': 'كوكاكولا 1ل',
          'category': 'مشروبات',
          'barcode': 'COCA-1L-TEST',
          'quantity': 6.0,
          'unit_cost': 90.0,
        },
      ],
    );
    await db.createPurchaseInvoice(
      supplierId: supplierId,
      invoiceNumber: 'COCA-2',
      items: [
        {
          'product_name': 'كوكاكولا 1ل',
          'category': 'مشروبات',
          'barcode': 'COCA-1L-TEST',
          'quantity': 4.0,
          'unit_cost': 95.0,
        },
      ],
    );

    final products = await db.getProducts(query: 'كوكاكولا 1ل');
    expect(products, hasLength(1));
    expect((products.single['quantity'] as num).toDouble(), 10.0);

    final raw = await db.database;
    final batches = await raw.query(
      'stock_batches',
      where: 'product_id=?',
      whereArgs: [products.single['id']],
      orderBy: 'id',
    );
    expect(batches, hasLength(2));
    expect((batches[0]['original_quantity'] as num).toDouble(), 6.0);
    expect((batches[1]['original_quantity'] as num).toDouble(), 4.0);
    expect((batches[0]['remaining_quantity'] as num).toDouble(), 6.0);
    expect((batches[1]['remaining_quantity'] as num).toDouble(), 4.0);
  });
}
