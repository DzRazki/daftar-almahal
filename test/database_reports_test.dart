import 'dart:io';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:daftar_almahal/db/app_database.dart';
import 'package:daftar_almahal/models/customer.dart';
import 'package:daftar_almahal/models/ledger_entry.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  test('store profile is backed up and restored without changing invoice snapshots', () async {
    final db = AppDatabase.instance;
    final raw = await db.database;
    await raw.delete('store_profile');
    await raw.delete('sales');
    final legacySaleId = await raw.insert('sales', {
      'customer_id': null, 'total': 100.0, 'paid': 100.0,
      'created_at': DateTime(2026, 12, 12).toIso8601String(),
    });
    await db.saveStoreProfile({'name': 'متجر النسخة', 'phone': '0550000000'});
    var legacySale = (await raw.query('sales', where: 'id=?', whereArgs: [legacySaleId])).single;
    expect(jsonDecode(legacySale['store_profile_json'] as String)['name'], 'متجر النسخة');
    await db.saveStoreProfile({'name': 'متجر جديد'});
    legacySale = (await raw.query('sales', where: 'id=?', whereArgs: [legacySaleId])).single;
    expect(jsonDecode(legacySale['store_profile_json'] as String)['name'], 'متجر النسخة');
    await db.saveStoreProfile({'name': 'متجر النسخة', 'phone': '0550000000'});
    final backup = await db.exportData();
    expect(backup['version'], 13);
    expect(await db.getStoreProfile(), containsPair('name', 'متجر النسخة'));
    await db.saveStoreProfile({'name': 'اسم جديد'});
    await db.importData(jsonEncode(backup));
    expect(await db.getStoreProfile(), containsPair('name', 'متجر النسخة'));
  });

  test('incomplete backup is rejected without replacing current data', () async {
    final db = AppDatabase.instance;
    final raw = await db.database;
    await raw.delete('entries');
    await raw.delete('customers');
    final customerId = await db.addCustomer(Customer(
      id: null,
      name: 'زبون يجب أن يبقى',
      createdAt: DateTime(2026, 12, 16),
    ));

    final backup = await db.exportData();
    backup.remove('sales');
    await expectLater(
      db.importData(jsonEncode(backup)),
      throwsA(isA<FormatException>()),
    );

    final customers = await db.getCustomers();
    expect(customers, hasLength(1));
    expect(customers.single.id, customerId);
    expect(customers.single.name, 'زبون يجب أن يبقى');
  });

  test('restore failure rolls back and preserves the current database', () async {
    final db = AppDatabase.instance;
    final raw = await db.database;
    await raw.delete('entries');
    await raw.delete('customers');

    final customerId = await db.addCustomer(Customer(
      id: null,
      name: 'بيانات أصلية يجب ألا تضيع',
      createdAt: DateTime(2026, 12, 16),
    ));

    final invalidBackup = await db.exportData();
    // The structure is valid, but this row violates the customers NOT NULL schema.
    invalidBackup['customers'] = [
      {'id': 999, 'phone': '', 'note': '', 'created_at': '2026-12-16T00:00:00.000'}
    ];

    await expectLater(
      db.importData(jsonEncode(invalidBackup)),
      throwsA(anything),
    );

    final customers = await db.getCustomers();
    expect(customers, hasLength(1));
    expect(customers.single.id, customerId);
    expect(customers.single.name, 'بيانات أصلية يجب ألا تضيع');
  });

  test('monthly totals include only entries inside the selected month', () async {
    final db = AppDatabase.instance;
    final raw = await db.database;
    await raw.delete('entries');
    await raw.delete('customers');

    final customerId = await db.addCustomer(Customer(
      id: null,
      name: 'زبون الاختبار',
      createdAt: DateTime(2026, 1, 1),
    ));

    await db.addEntry(LedgerEntry(
      id: null,
      customerId: customerId,
      type: EntryType.debt,
      amount: 1200,
      createdAt: DateTime(2026, 5, 10, 10),
    ));
    await db.addEntry(LedgerEntry(
      id: null,
      customerId: customerId,
      type: EntryType.payment,
      amount: 300,
      createdAt: DateTime(2026, 5, 20, 12),
    ));
    await db.addEntry(LedgerEntry(
      id: null,
      customerId: customerId,
      type: EntryType.debt,
      amount: 900,
      createdAt: DateTime(2026, 6, 1),
    ));

    final totals = await db.getMonthlyTotals(DateTime(2026, 5));
    expect((totals['debts'] as num).toDouble(), 1200);
    expect((totals['payments'] as num).toDouble(), 300);
    expect((totals['operations'] as num).toInt(), 2);

    final entries = await db.getMonthlyEntries(DateTime(2026, 5));
    expect(entries, hasLength(2));
    expect(entries.every((row) => row['customer_name'] == 'زبون الاختبار'), isTrue);
  });

  test('inventory stock changes and expenses are stored correctly', () async {
    final db = AppDatabase.instance;
    final raw = await db.database;
    // نظّف الجداول التابعة أولاً حتى تبقى قيود المفاتيح الأجنبية مفعّلة.
    await raw.delete('sale_item_batch_allocations');
    await raw.delete('supplier_return_cash_refunds');
    await raw.delete('supplier_return_settlements');
    await raw.delete('supplier_return_items');
    await raw.delete('supplier_returns');
    await raw.delete('inventory_adjustments');
    await raw.delete('purchase_payments');
    await raw.delete('stock_batches');
    await raw.delete('purchase_items');
    await raw.delete('purchase_invoices');
    await raw.delete('stock_movements');
    await raw.delete('products');
    await raw.delete('expenses');

    final id = await db.saveProduct({
      'name': 'منتج اختبار',
      'category': 'عام',
      'barcode': '',
      'buy_price': 20.0,
      'sell_price': 30.0,
      'quantity': 4.0,
      'min_quantity': 1.0,
    });
    await db.adjustStock(id, 'in', 3, 'توريد');
    await db.adjustStock(id, 'out', 2, 'خروج');
    final products = await db.getProducts(query: 'اختبار');
    expect((products.single['quantity'] as num).toDouble(), 5);
    await db.saveProduct({
      'id': id, 'name': 'منتج اختبار', 'category': 'عام', 'barcode': '',
      'buy_price': 20.0, 'sell_price': 30.0, 'quantity': 5.0, 'min_quantity': 5.0,
    });
    expect(await db.getLowStockProducts(), hasLength(1));
    await expectLater(db.adjustStock(id, 'out', 6, ''), throwsStateError);

    await db.addExpense(title: 'كهرباء', category: 'فواتير', amount: 1200, note: '');
    expect(await db.getExpensesTotal(), 1200);
    expect((await db.getExpenses()).single['title'], 'كهرباء');

    final backup = await db.exportData();
    expect(backup['version'], 13);
    await raw.delete('expenses');
    await raw.delete('stock_movements');
    await raw.delete('products');
    await db.importData(jsonEncode(backup));
    expect(await raw.query('supplier_return_settlements'), isEmpty);
    expect((await db.getProducts()).single['name'], 'منتج اختبار');
    expect(await db.getExpensesTotal(), 1200);
  });

  test('supplier accounts track purchases, payments and backup restore', () async {
    final db = AppDatabase.instance;
    final id = await db.saveSupplier(
      name: 'مورد الاختبار المختلط', phone: '0550000000', note: '',
      address: 'شارع أول نوفمبر، الجزائر', email: 'supplier@example.com',
      nif: '123456789012345', rc: '16/00-1234567B20', nis: '1600123456789',
    );
    await db.addSupplierEntry(supplierId: id, type: 'purchase', amount: 2500, note: 'فاتورة توريد');
    await db.addSupplierEntry(supplierId: id, type: 'payment', amount: 1000, note: 'دفعة نقدية');
    await db.createPurchaseInvoice(
      supplierId: id,
      invoiceNumber: 'INV-LEGACY-MIX',
      receivedAt: DateTime(2026, 12, 10),
      items: [
        {'product_name': 'منتج رصيد المورد', 'category': 'اختبار',
         'quantity': 1.0, 'unit_cost': 2000.0, 'sell_price': 2500.0},
      ],
    );
    final suppliers = await db.getSuppliers(query: 'مورد الاختبار المختلط');
    expect(suppliers, hasLength(1));
    // Legacy ledger balance (2500 - 1000) plus the unpaid purchase invoice.
    expect((suppliers.single['balance'] as num).toDouble(), 3500);
    expect(suppliers.single['address'], 'شارع أول نوفمبر، الجزائر');
    expect(suppliers.single['nif'], '123456789012345');
    expect(await db.getSupplierEntries(id), hasLength(3));

    final backup = await db.exportData();
    expect(backup['version'], 13);
    // importData must replace related supplier invoices and ledger rows safely.
    await db.importData(jsonEncode(backup));
    final restored = await db.getSuppliers(query: 'مورد الاختبار المختلط');
    expect(restored, hasLength(1));
    expect((restored.single['balance'] as num).toDouble(), 3500);
  });

  test('purchase invoice is unpaid and creates supplier-linked stock batches atomically', () async {
    final db = AppDatabase.instance;
    final raw = await db.database;
    await raw.delete('supplier_return_cash_refunds');
    await raw.delete('supplier_return_settlements');
    await raw.delete('supplier_return_items');
    await raw.delete('supplier_returns');
    await raw.delete('purchase_payments');
    await raw.delete('inventory_adjustments');
    await raw.delete('stock_batches');
    await raw.delete('purchase_items');
    await raw.delete('purchase_invoices');
    await raw.delete('stock_movements');
    await raw.delete('expenses');
    await raw.delete('products');
    await raw.delete('supplier_entries');
    await raw.delete('suppliers');

    final supplierId = await db.saveSupplier(
      name: 'مورد الفاتورة', phone: '0551112233', note: '',
      address: 'حي النصر، وهران', email: 'invoice-supplier@example.com',
      nif: '111222333444555', rc: '31/00-9876543B20', nis: '3100987654321',
    );
    final productId = await db.saveProduct({
      'name': 'سلعة مشتراة', 'category': 'مواد', 'barcode': '',
      'buy_price': 10.0, 'sell_price': 20.0, 'quantity': 2.0, 'min_quantity': 0.0,
    });

    final invoiceId = await db.createPurchaseInvoice(
      supplierId: supplierId,
      invoiceNumber: 'P-100',
      receivedAt: DateTime(2026, 12, 1),
      items: [
        {'product_id': productId, 'quantity': 5.0, 'unit_cost': 30.0, 'expiry_date': '2027-12-01'},
        {'product_name': 'صنف جديد', 'category': 'مواد', 'quantity': 2.0, 'unit_cost': 15.0, 'barcode': '123456', 'sell_price': 20.0},
      ],
    );

    final invoices = await db.getPurchaseInvoices(supplierId: supplierId);
    expect(invoices, hasLength(1));
    expect(invoices.single['id'], invoiceId);
    expect((invoices.single['total'] as num).toDouble(), 180);
    expect((invoices.single['paid'] as num).toDouble(), 0);
    expect(invoices.single['status'], 'unpaid');
    expect(await raw.query('purchase_payments'), isEmpty);
    expect(await db.getPurchaseInvoiceItems(invoiceId), hasLength(2));
    final invoiceDetails = await db.getPurchaseInvoiceDetails(invoiceId);
    expect(invoiceDetails?['supplier_name'], 'مورد الفاتورة');
    expect(invoiceDetails?['supplier_address'], 'حي النصر، وهران');
    expect(invoiceDetails?['supplier_nif'], '111222333444555');
    expect(invoiceDetails?['supplier_rc'], '31/00-9876543B20');
    expect(invoiceDetails?['items'], hasLength(2));
    expect(invoiceDetails?['remaining'], 180);


    final batches = await raw.query('stock_batches', where: 'supplier_id=?', whereArgs: [supplierId]);
    expect(batches, hasLength(2));
    expect(batches.every((b) => (b['remaining_quantity'] as num) > 0), isTrue);
    final updated = (await db.getProducts()).firstWhere((p) => p['id'] == productId);
    expect((updated['quantity'] as num).toDouble(), 7);
    expect((updated['buy_price'] as num).toDouble(), closeTo((2 * 10 + 5 * 30) / 7, 0.0001));
    expect(await raw.query('stock_movements', where: "note LIKE 'فاتورة شراء رقم %'"), hasLength(2));

    await db.payPurchaseInvoice(invoiceId: invoiceId, amount: 50, note: 'دفعة أولى');
    var paidInvoice = (await db.getPurchaseInvoices(supplierId: supplierId)).single;
    expect((paidInvoice['paid'] as num).toDouble(), 50);
    expect(paidInvoice['status'], 'partial');
    await db.payPurchaseInvoice(invoiceId: invoiceId, amount: 130, note: 'تسديد الباقي');
    paidInvoice = (await db.getPurchaseInvoices(supplierId: supplierId)).single;
    expect((paidInvoice['paid'] as num).toDouble(), 180);
    expect(paidInvoice['status'], 'paid');
    expect(await raw.query('purchase_payments'), hasLength(2));
    expect(await db.getExpenses(), hasLength(2));
    expect(await db.getSupplierPaymentsTotal(), 180);
    await db.addExpense(title: 'كراء المحل', category: 'operating', amount: 25, note: '');
    expect(await db.getExpensesTotal(), 25);
    expect((await db.getSalesTotals(DateTime(2026, 12)))['expenses'], 25);
    final supplierAfterPayment = (await db.getSuppliers(query: 'مورد الفاتورة')).single;
    expect((supplierAfterPayment['balance'] as num).toDouble(), 0);
    await expectLater(db.payPurchaseInvoice(invoiceId: invoiceId, amount: 1), throwsStateError);

    final invoiceCount = (await raw.query('purchase_invoices')).length;
    await expectLater(
      db.createPurchaseInvoice(
        supplierId: supplierId,
        items: [{'product_id': 999999, 'quantity': 1.0, 'unit_cost': 5.0}],
      ),
      throwsStateError,
    );
    expect((await raw.query('purchase_invoices')).length, invoiceCount);
    expect((await raw.query('stock_batches')).length, 2);

    // The same catalogue item entered as new on a second invoice must
    // increase the shared product total while retaining one batch per invoice.
    await db.createPurchaseInvoice(
      supplierId: supplierId,
      invoiceNumber: 'P-101',
      receivedAt: DateTime(2026, 12, 2),
      items: [
        {
          'product_name': 'صنف جديد',
          'category': 'مواد',
          'barcode': '123456',
          'quantity': 4.0,
          'unit_cost': 18.0,
          'sell_price': 20.0,
          'expiry_date': '2028-01-01',
        },
      ],
    );
    final repeatedProducts = await db.getProducts(query: 'صنف جديد');
    expect(repeatedProducts, hasLength(1));
    final repeatedProductId = repeatedProducts.single['id'];
    expect((repeatedProducts.single['quantity'] as num).toDouble(), 6.0);
    final repeatedBatches = await raw.query(
      'stock_batches',
      where: 'product_id=?',
      whereArgs: [repeatedProductId],
      orderBy: 'id',
    );
    expect(repeatedBatches, hasLength(2));
    expect(
      repeatedBatches.map((b) => (b['original_quantity'] as num).toDouble()).toList(),
      [2.0, 4.0],
    );

    // Same barcode and name but a different selling price is a distinct stock item.
    await db.createPurchaseInvoice(
      supplierId: supplierId,
      invoiceNumber: 'P-102',
      receivedAt: DateTime(2026, 12, 3),
      items: [
        {
          'product_name': 'صنف جديد',
          'category': 'مواد',
          'barcode': '123456',
          'quantity': 3.0,
          'unit_cost': 19.0,
          'sell_price': 25.0,
          'expiry_date': '2028-02-01',
        },
      ],
    );
    final productsWithDifferentSellPrice = await db.getProducts(query: 'صنف جديد');
    expect(productsWithDifferentSellPrice, hasLength(2));
    final quantitiesBySellPrice = {
      for (final p in productsWithDifferentSellPrice)
        (p['sell_price'] as num).toDouble(): (p['quantity'] as num).toDouble(),
    };
    expect(quantitiesBySellPrice[20.0], 6.0);
    expect(quantitiesBySellPrice[25.0], 3.0);
  });

  test('sales atomically reduce stock, create customer debt and export invoices', () async {
    final db = AppDatabase.instance;
    final raw = await db.database;
    await raw.delete('sale_item_batch_allocations');
    await raw.delete('sale_items');
    await raw.delete('sales');
    await raw.delete('supplier_return_cash_refunds');
    await raw.delete('supplier_return_settlements');
    await raw.delete('supplier_return_items');
    await raw.delete('supplier_returns');
    await raw.delete('purchase_payments');
    await raw.delete('inventory_adjustments');
    await raw.delete('stock_batches');
    await raw.delete('purchase_items');
    await raw.delete('purchase_invoices');
    await raw.delete('stock_movements');
    await raw.delete('supplier_entries');
    await raw.delete('suppliers');
    await raw.delete('products');
    await raw.delete('entries');
    await raw.delete('customers');
    await raw.delete('expenses');

    final customerId = await db.addCustomer(Customer(
      id: null, name: 'زبون البيع', createdAt: DateTime.now(),
    ));
    final productId = await db.saveProduct({
      'name': 'سلعة للبيع', 'category': 'عام', 'barcode': '',
      'buy_price': 50.0, 'sell_price': 80.0,
      'quantity': 10.0, 'min_quantity': 2.0,
    });
    final secondProductId = await db.saveProduct({
      'name': 'منتج ثانٍ', 'category': 'عام', 'barcode': '',
      'buy_price': 10.0, 'sell_price': 20.0,
      'quantity': 5.0, 'min_quantity': 1.0,
    });
    final saleId = await db.createSaleCart(
      items: [
        {'product_id': productId, 'quantity': 3.0, 'unit_price': 80.0},
        {'product_id': secondProductId, 'quantity': 2.0, 'unit_price': 20.0},
      ],
      customerId: customerId, paid: 100,
    );
    final products = await db.getProducts();
    final firstProduct = products.firstWhere((p) => p['id'] == productId);
    final secondProduct = products.firstWhere((p) => p['id'] == secondProductId);
    expect((firstProduct['quantity'] as num).toDouble(), 7);
    expect((secondProduct['quantity'] as num).toDouble(), 3);
    final customer = await db.getCustomer(customerId);
    expect(customer!.balance, 180);
    final sales = await db.getSales();
    expect(sales.single['id'], saleId);
    expect((await db.getSaleItems(saleId)), hasLength(2));
    final totals = await db.getSalesTotals(DateTime.now());
    expect((totals['sales'] as num).toDouble(), 280);
    expect((totals['cost'] as num).toDouble(), 170);

    await expectLater(
      db.createSale(productId: productId, quantity: 99, unitPrice: 80, paid: 0),
      throwsStateError,
    );
    await expectLater(
      db.createSale(productId: productId, quantity: 1, unitPrice: 80, paid: 0),
      throwsStateError,
    );
    final afterRejectedSale = await db.getProducts();
    expect((afterRejectedSale.firstWhere((p) => p['id'] == productId)['quantity'] as num).toDouble(), 7);
    final backup = await db.exportData();
    expect(backup['version'], 13);
    await raw.delete('sale_item_batch_allocations');
    await raw.delete('sale_items');
    await raw.delete('sales');
    await db.importData(jsonEncode(backup));
    expect(await db.getSales(), hasLength(1));
    expect(await db.getSaleItems(saleId), hasLength(2));
  });

  test('customer sales never add configured supplier VAT to total or debt', () async {
    final db = AppDatabase.instance;
    final raw = await db.database;
    await raw.delete('sale_item_batch_allocations');
    await raw.delete('sale_items');
    await raw.delete('sales');
    await raw.delete('entries');
    await raw.delete('customers');
    await raw.delete('stock_movements');
    await raw.delete('products');
    await db.saveStoreProfile({'name': 'متجر اختبار الضريبة', 'tvaRate': '19'});

    final customerId = await db.addCustomer(Customer(
      id: null, name: 'زبون الضريبة', createdAt: DateTime.now(),
    ));
    final productId = await db.saveProduct({
      'name': 'منتج ضريبي', 'category': 'عام', 'barcode': '',
      'buy_price': 40.0, 'sell_price': 100.0,
      'quantity': 5.0, 'min_quantity': 0.0,
    });
    final saleId = await db.createSale(
      productId: productId, quantity: 2, unitPrice: 100, customerId: customerId, paid: 50,
    );
    final sale = (await db.getSales()).single;
    expect(sale['id'], saleId);
    expect((sale['subtotal'] as num).toDouble(), 200);
    expect((sale['tva_rate'] as num).toDouble(), 0);
    expect((sale['tva_amount'] as num).toDouble(), 0);
    expect((sale['total'] as num).toDouble(), 200);
    expect((sale['paid'] as num).toDouble(), 50);
    expect((await db.getCustomer(customerId))!.balance, 150);
    final totals = await db.getSalesTotals(DateTime.now());
    expect((totals['sales'] as num).toDouble(), 200);
    await db.saveStoreProfile({'name': 'متجر اختبار الضريبة', 'tvaRate': '0'});
  });

  test('configured VAT is added only to supplier purchase invoice total', () async {
    final db = AppDatabase.instance;
    final raw = await db.database;
    await raw.delete('supplier_return_cash_refunds');
    await raw.delete('supplier_return_settlements');
    await raw.delete('supplier_return_items');
    await raw.delete('supplier_returns');
    await raw.delete('purchase_payments');
    await raw.delete('inventory_adjustments');
    await raw.delete('stock_batches');
    await raw.delete('purchase_items');
    await raw.delete('purchase_invoices');
    await raw.delete('stock_movements');
    await raw.delete('products');
    await raw.delete('suppliers');
    await db.saveStoreProfile({'name': 'متجر اختبار TVA', 'tvaRate': '19'});
    final supplierId = await db.saveSupplier(name: 'مورد TVA', phone: '', note: '');
    final productId = await db.saveProduct({
      'name': 'منتج شراء TVA', 'category': 'عام', 'barcode': '',
      'buy_price': 50.0, 'sell_price': 80.0, 'quantity': 0.0, 'min_quantity': 0.0,
    });
    final invoiceId = await db.createPurchaseInvoice(
      supplierId: supplierId,
      items: [{'product_id': productId, 'quantity': 2.0, 'unit_cost': 100.0}],
    );
    final invoice = (await db.getPurchaseInvoices(supplierId: supplierId)).single;
    expect(invoice['id'], invoiceId);
    expect((invoice['subtotal'] as num).toDouble(), 200);
    expect((invoice['tva_rate'] as num).toDouble(), 19);
    expect((invoice['tva_amount'] as num).toDouble(), 38);
    expect((invoice['total'] as num).toDouble(), 238);
    expect((invoice['paid'] as num).toDouble(), 0);
    expect(invoice['status'], 'unpaid');
    await db.saveStoreProfile({'name': 'متجر اختبار TVA', 'tvaRate': '0'});
  });

  test('sales consume the earliest valid expiry batches and reject expired stock', () async {
    final db = AppDatabase.instance;
    final raw = await db.database;
    await raw.delete('sale_item_batch_allocations');
    await raw.delete('sale_items');
    await raw.delete('sales');
    await raw.delete('supplier_return_cash_refunds');
    await raw.delete('supplier_return_settlements');
    await raw.delete('supplier_return_items');
    await raw.delete('supplier_returns');
    await raw.delete('purchase_payments');
    await raw.delete('inventory_adjustments');
    await raw.delete('stock_batches');
    await raw.delete('purchase_items');
    await raw.delete('purchase_invoices');
    await raw.delete('stock_movements');
    await raw.delete('supplier_entries');
    await raw.delete('suppliers');
    await raw.delete('products');
    await raw.delete('entries');
    await raw.delete('customers');
    await raw.delete('expenses');

    final supplierId = await db.saveSupplier(name: 'مورد الصلاحية', phone: '', note: '');
    final productId = await db.saveProduct({
      'name': 'منتج بصلاحية', 'category': 'غذائي', 'barcode': '',
      'buy_price': 0.0, 'sell_price': 50.0, 'quantity': 0.0, 'min_quantity': 0.0,
    });
    final today = DateTime.now();
    final firstExpiry = DateTime(today.year, today.month, today.day + 10);
    final secondExpiry = DateTime(today.year, today.month, today.day + 20);
    final invoiceId = await db.createPurchaseInvoice(
      supplierId: supplierId,
      items: [
        {'product_id': productId, 'quantity': 2.0, 'unit_cost': 10.0, 'expiry_date': firstExpiry.toIso8601String().substring(0, 10)},
        {'product_id': productId, 'quantity': 3.0, 'unit_cost': 20.0, 'expiry_date': secondExpiry.toIso8601String().substring(0, 10)},
      ],
    );
    final batches = await raw.query('stock_batches', where: 'supplier_id=?', whereArgs: [supplierId], orderBy: 'expiry_date');
    expect(batches, hasLength(2));
    final productAfterPurchase = (await db.getProducts()).firstWhere((p) => p['id'] == productId);
    expect((productAfterPurchase['quantity'] as num).toDouble(), 5);
    expect((productAfterPurchase['buy_price'] as num).toDouble(), 16);
    await expectLater(
      db.adjustStock(productId, 'out', 1, 'اختبار منع إخراج دفعات الشراء'),
      throwsStateError,
    );
    await expectLater(
      db.saveProduct({
        'id': productId,
        'name': 'منتج بصلاحية',
        'category': 'غذائي',
        'barcode': '',
        'buy_price': 16.0,
        'sell_price': 50.0,
        'quantity': 4.0,
        'min_quantity': 0.0,
      }),
      throwsStateError,
    );
    expect((await db.getProducts()).firstWhere((p) => p['id'] == productId)['quantity'], 5);
    final saleId = await db.createSale(productId: productId, quantity: 3, unitPrice: 50, paid: 150);
    final productAfterSale = (await db.getProducts()).firstWhere((p) => p['id'] == productId);
    expect((productAfterSale['quantity'] as num).toDouble(), 2);
    final after = await raw.query('stock_batches', where: 'supplier_id=?', whereArgs: [supplierId], orderBy: 'expiry_date');
    expect((after[0]['remaining_quantity'] as num).toDouble(), 0);
    expect((after[1]['remaining_quantity'] as num).toDouble(), 2);
    final saleItems = await db.getSaleItems(saleId);
    expect((saleItems.single['unit_cost'] as num).toDouble(), closeTo(40 / 3, 0.0001));
    final allocations = await raw.query('sale_item_batch_allocations', where: 'sale_item_id=?', whereArgs: [saleItems.single['id']]);
    expect(allocations, hasLength(2));
    expect(allocations.first['batch_id'], batches.first['id']);
    expect(allocations.last['batch_id'], batches.last['id']);

    final expiredProductId = await db.saveProduct({
      'name': 'منتج منتهي', 'category': 'غذائي', 'barcode': '',
      'buy_price': 12.0, 'sell_price': 30.0, 'quantity': 0.0, 'min_quantity': 0.0,
    });
    await db.createPurchaseInvoice(
      supplierId: supplierId,
      items: [{
        'product_id': expiredProductId,
        'quantity': 1.0,
        'unit_cost': 12.0,
        'expiry_date': DateTime(today.year, today.month, today.day - 2).toIso8601String().substring(0, 10),
      }],
    );
    await expectLater(
      db.createSale(productId: expiredProductId, quantity: 1, unitPrice: 30, paid: 30),
      throwsStateError,
    );
    final expiredStock = (await db.getProducts()).firstWhere((p) => p['id'] == expiredProductId);
    expect((expiredStock['quantity'] as num).toDouble(), 1);
    expect((await raw.query('purchase_invoices', where: 'id=?', whereArgs: [invoiceId])), hasLength(1));
  });

  test('expiry alerts, disposal losses and expired batch replacement are tracked', () async {
    final db = AppDatabase.instance;
    final raw = await db.database;
    await raw.delete('sale_item_batch_allocations');
    await raw.delete('sale_items');
    await raw.delete('sales');
    await raw.delete('supplier_return_cash_refunds');
    await raw.delete('supplier_return_settlements');
    await raw.delete('supplier_return_items');
    await raw.delete('supplier_returns');
    await raw.delete('purchase_payments');
    await raw.delete('inventory_adjustments');
    await raw.delete('stock_batches');
    await raw.delete('purchase_items');
    await raw.delete('purchase_invoices');
    await raw.delete('stock_movements');
    await raw.delete('supplier_entries');
    await raw.delete('suppliers');
    await raw.delete('products');
    await raw.delete('entries');
    await raw.delete('customers');
    await raw.delete('expenses');

    final supplierId = await db.saveSupplier(name: 'مورد المنتهي', phone: '', note: '');
    final productId = await db.saveProduct({
      'name': 'سلعة منتهية', 'category': 'غذائي', 'barcode': '',
      'buy_price': 0.0, 'sell_price': 40.0, 'quantity': 0.0, 'min_quantity': 0.0,
    });
    final today = DateTime.now();
    final expiredDate = DateTime(today.year, today.month, today.day - 5);
    await db.createPurchaseInvoice(
      supplierId: supplierId,
      items: [{
        'product_id': productId, 'quantity': 3.0, 'unit_cost': 12.0,
        'expiry_date': expiredDate.toIso8601String().substring(0, 10),
      }],
    );
    await db.saveExpirySettings(alertDays: 10, dailyNotification: false);
    final alerts = await db.getExpiryAlerts();
    expect(alerts, hasLength(1));
    expect((alerts.single['days_left'] as num).toInt(), lessThan(0));

    final batchId = alerts.single['id'] as int;
    await db.disposeStockBatch(batchId: batchId, quantity: 1, reason: 'expiry', note: 'إتلاف اختبار');
    final afterDisposal = (await db.getProducts()).single;
    expect((afterDisposal['quantity'] as num).toDouble(), 2);
    expect(await db.getExpensesTotal(), 12);
    expect((await db.getSalesTotals(DateTime.now()))['expenses'], 12);
    expect((await raw.query('inventory_adjustments', where: "type='expiry'")), hasLength(1));
    await expectLater(
      db.disposeStockBatch(batchId: batchId, quantity: 5, reason: 'expiry'),
      throwsStateError,
    );

    final replacementId = await db.replaceExpiredBatch(
      batchId: batchId,
      quantity: 1,
      newExpiryDate: DateTime.now().add(const Duration(days: 90)),
      note: 'استبدال اختبار',
    );
    final productAfterReplacement = (await db.getProducts()).single;
    expect((productAfterReplacement['quantity'] as num).toDouble(), 2);
    final oldBatch = (await raw.query('stock_batches', where: 'id=?', whereArgs: [batchId])).single;
    final newBatch = (await raw.query('stock_batches', where: 'id=?', whereArgs: [replacementId])).single;
    expect((oldBatch['remaining_quantity'] as num).toDouble(), 1);
    expect((newBatch['remaining_quantity'] as num).toDouble(), 1);
    expect(await raw.query('inventory_adjustments', where: "type IN ('replacement_out','replacement_in')"), hasLength(2));

    final futureExpiry = DateTime.now().add(const Duration(days: 20));
    await db.createPurchaseInvoice(
      supplierId: supplierId,
      items: [{
        'product_id': productId, 'quantity': 1.0, 'unit_cost': 12.0,
        'expiry_date': futureExpiry.toIso8601String().substring(0, 10),
      }],
    );
    final limitedAlerts = await db.getExpiryAlerts();
    expect(limitedAlerts.any((row) => (row['id'] as int) == replacementId), isFalse);
    expect((await db.getExpirySettings())['daily_notification'], 0);
  });

  test('supplier returns reduce invoice balances or settle by refund and next invoice', () async {
    final db = AppDatabase.instance;
    final raw = await db.database;
    await raw.delete('sale_item_batch_allocations');
    await raw.delete('sale_items');
    await raw.delete('sales');
    await raw.delete('supplier_return_cash_refunds');
    await raw.delete('supplier_return_settlements');
    await raw.delete('supplier_return_items');
    await raw.delete('supplier_returns');
    await raw.delete('purchase_payments');
    await raw.delete('inventory_adjustments');
    await raw.delete('stock_batches');
    await raw.delete('purchase_items');
    await raw.delete('purchase_invoices');
    await raw.delete('stock_movements');
    await raw.delete('supplier_entries');
    await raw.delete('suppliers');
    await raw.delete('products');
    await raw.delete('entries');
    await raw.delete('customers');
    await raw.delete('expenses');

    final supplierId = await db.saveSupplier(name: 'مورد المرتجعات', phone: '', note: '');
    final productId = await db.saveProduct({
      'name': 'صنف مرتجع', 'category': 'عام', 'barcode': '',
      'buy_price': 0.0, 'sell_price': 25.0, 'quantity': 0.0, 'min_quantity': 0.0,
    });
    final firstInvoice = await db.createPurchaseInvoice(
      supplierId: supplierId,
      invoiceNumber: 'R-1',
      items: [{'product_id': productId, 'quantity': 4.0, 'unit_cost': 10.0}],
    );
    final secondInvoice = await db.createPurchaseInvoice(
      supplierId: supplierId,
      invoiceNumber: 'R-2',
      items: [{'product_id': productId, 'quantity': 3.0, 'unit_cost': 20.0}],
    );
    final firstItem = (await db.getPurchaseInvoiceItems(firstInvoice)).single;
    final firstBatch = (await raw.query('stock_batches', where: 'purchase_item_id=?', whereArgs: [firstItem['id']])).single;
    final firstReturn = await db.createSupplierReturn(
      invoiceId: firstInvoice,
      items: [{'purchase_item_id': firstItem['id'], 'batch_id': firstBatch['id'], 'quantity': 2.0}],
      reason: 'damaged',
    );
    expect((await raw.query('supplier_returns', where: 'id=?', whereArgs: [firstReturn])).single['settled'], 1);
    final sourceBalance = (await db.getSupplierInvoiceBalance(supplierId)).firstWhere((row) => row['id'] == firstInvoice);
    expect((sourceBalance['remaining'] as num).toDouble(), 20);
    expect((await db.getSuppliers(query: 'مورد المرتجعات')).single['balance'], 80);

    await db.payPurchaseInvoice(invoiceId: firstInvoice, amount: 20, note: 'تسديد المتبقي');
    expect((await db.getPurchaseInvoices(supplierId: supplierId)).firstWhere((row) => row['id'] == firstInvoice)['status'], 'paid');

    final cashRefund = await db.createSupplierReturn(
      invoiceId: firstInvoice,
      items: [{'purchase_item_id': firstItem['id'], 'batch_id': firstBatch['id'], 'quantity': 1.0}],
      reason: 'order_error',
      settlementMethod: 'cash_refund',
    );
    expect((await raw.query('supplier_returns', where: 'id=?', whereArgs: [cashRefund])).single['settlement_method'], 'cash_refund');
    final returnDetails = await db.getSupplierReturnDetails(cashRefund);
    expect(returnDetails?['supplier_name'], 'مورد المرتجعات');
    expect(returnDetails?['reason'], 'order_error');
    expect(returnDetails?['items'], hasLength(1));
    expect(returnDetails?['cash_refund'], isNotNull);
    final refundRows = await raw.query('supplier_return_cash_refunds', where: 'return_id=?', whereArgs: [cashRefund]);
    expect(refundRows, hasLength(1));
    expect((refundRows.single['amount'] as num).toDouble(), 10);
    final supplierLedger = await db.getSupplierEntries(supplierId);
    expect(supplierLedger.any((row) => row['type'] == 'refund' && (row['amount'] as num).toDouble() == 10), isTrue);

    final futureCredit = await db.createSupplierReturn(
      invoiceId: firstInvoice,
      items: [{'purchase_item_id': firstItem['id'], 'batch_id': firstBatch['id'], 'quantity': 1.0}],
      reason: 'other',
      settlementMethod: 'next_invoice',
      settlementInvoiceId: secondInvoice,
    );
    final creditRows = await raw.query('supplier_return_settlements', where: 'return_id=?', whereArgs: [futureCredit]);
    expect(creditRows, hasLength(1));
    expect(creditRows.single['invoice_id'], secondInvoice);
    final target = (await db.getSupplierInvoiceBalance(supplierId)).single;
    expect(target['id'], secondInvoice);
    expect((target['remaining'] as num).toDouble(), 50);
    expect((await db.getSuppliers(query: 'مورد المرتجعات')).single['balance'], 50);
    expect((await raw.query('supplier_return_items')).length, 3);

    final oversizedSourceInvoice = await db.createPurchaseInvoice(
      supplierId: supplierId,
      items: [{'product_id': productId, 'quantity': 1.0, 'unit_cost': 100.0}],
    );
    final oversizedItem = (await db.getPurchaseInvoiceItems(oversizedSourceInvoice)).single;
    final oversizedBatch = (await raw.query('stock_batches',
      where: 'purchase_item_id=?', whereArgs: [oversizedItem['id']])).single;
    await db.payPurchaseInvoice(invoiceId: oversizedSourceInvoice, amount: 100);
    final limitedTargetInvoice = await db.createPurchaseInvoice(
      supplierId: supplierId,
      items: [{'product_id': productId, 'quantity': 1.0, 'unit_cost': 50.0}],
    );
    final returnCountBeforeReject = (await raw.query('supplier_returns')).length;
    await expectLater(
      db.createSupplierReturn(
        invoiceId: oversizedSourceInvoice,
        items: [{'purchase_item_id': oversizedItem['id'], 'batch_id': oversizedBatch['id'], 'quantity': 1.0}],
        reason: 'other',
        settlementMethod: 'next_invoice',
        settlementInvoiceId: limitedTargetInvoice,
      ),
      throwsStateError,
    );
    expect((await raw.query('supplier_returns')).length, returnCountBeforeReject);
    expect((await raw.query('stock_batches', where: 'id=?', whereArgs: [oversizedBatch['id']])).single['remaining_quantity'], 1);

    await expectLater(
      db.createSupplierReturn(
        invoiceId: firstInvoice,
        items: [{'purchase_item_id': firstItem['id'], 'batch_id': firstBatch['id'], 'quantity': 1.0}],
        reason: 'other',
      ),
      throwsStateError,
    );
  });



  test('backup export can be restored and invalid backup is rejected', () async {
    final db = AppDatabase.instance;
    final raw = await db.database;
    await raw.delete('entries');
    await raw.delete('customers');

    final customerId = await db.addCustomer(Customer(
      id: null,
      name: 'عميل النسخة',
      phone: '0550000000',
      createdAt: DateTime(2026, 7, 1),
    ));
    await db.addEntry(LedgerEntry(
      id: null,
      customerId: customerId,
      type: EntryType.debt,
      amount: 450,
      createdAt: DateTime(2026, 7, 2),
    ));

    final backup = await db.exportData();
    expect(backup['version'], 13);
    expect(backup.containsKey('supplier_return_cash_refunds'), isTrue);
    await raw.delete('entries');
    await raw.delete('customers');
    await db.importData(jsonEncode(backup));

    final databasePath = await getDatabasesPath();
    final safetyCopy = File('$databasePath/pre_restore_backup.json');
    expect(await safetyCopy.exists(), isTrue);
    final safetyData = jsonDecode(await safetyCopy.readAsString()) as Map;
    expect(safetyData['format'], 'daftar-almahal-backup');
    expect(safetyData['customers'], isEmpty);

    final customers = await db.getCustomers();
    expect(customers, hasLength(1));
    expect(customers.single.name, 'عميل النسخة');
    expect(customers.single.balance, 450);
    expect(await db.getEntries(customerId), hasLength(1));
    expect(await raw.query('supplier_return_cash_refunds'), hasLength(1));

    final incompleteBackup = Map<String, dynamic>.from(backup)
      ..remove('products');
    await expectLater(
      db.importData(jsonEncode(incompleteBackup)),
      throwsFormatException,
    );
    expect((await db.getCustomers()).single.name, 'عميل النسخة');
    expect(await db.getEntries(customerId), hasLength(1));

    final malformedRows = Map<String, dynamic>.from(backup)
      ..['customers'] = [{'id': 999999}];
    await expectLater(
      db.importData(jsonEncode(malformedRows)),
      throwsA(isA<Exception>()),
    );
    expect((await db.getCustomers()).single.name, 'عميل النسخة');
    expect(await db.getEntries(customerId), hasLength(1));

    // Reject structurally invalid rows before the live database is touched.
    final unknownColumnBackup = Map<String, dynamic>.from(backup)
      ..['customers'] = [
        Map<String, dynamic>.from((backup['customers'] as List).single)
          ..['unexpected_field'] = 'not-supported',
      ];
    await expectLater(
      db.importData(jsonEncode(unknownColumnBackup)),
      throwsFormatException,
    );

    // Unknown top-level fields must be rejected before restore starts.
    final unknownTopLevelBackup = Map<String, dynamic>.from(backup)
      ..['unexpected_payload'] = {'note': 'not-supported'};
    await expectLater(
      db.importData(jsonEncode(unknownTopLevelBackup)),
      throwsFormatException,
    );
    expect((await db.getCustomers()).single.name, 'عميل النسخة');
    expect((await db.getCustomers()).single.balance, 450);
    expect(await db.getEntries(customerId), hasLength(1));

    final missingRequiredColumnBackup = Map<String, dynamic>.from(backup)
      ..['customers'] = [
        Map<String, dynamic>.from((backup['customers'] as List).single)
          ..remove('name'),
      ];
    await expectLater(
      db.importData(jsonEncode(missingRequiredColumnBackup)),
      throwsFormatException,
    );

    final brokenRelationBackup = Map<String, dynamic>.from(backup)
      ..['entries'] = [
        Map<String, dynamic>.from((backup['entries'] as List).single)
          ..['customer_id'] = 999999,
      ];
    await expectLater(
      db.importData(jsonEncode(brokenRelationBackup)),
      throwsA(isA<Exception>()),
    );

    // Every rejected import must leave the current customer and ledger intact.
    expect((await db.getCustomers()).single.name, 'عميل النسخة');
    expect((await db.getCustomers()).single.balance, 450);
    expect(await db.getEntries(customerId), hasLength(1));

    final legacyBackup = Map<String, dynamic>.from(backup)
      ..['version'] = 7
      ..remove('supplier_return_cash_refunds');
    await db.importData(jsonEncode(legacyBackup));
    final migratedRefunds = await raw.query('supplier_return_cash_refunds');
    expect(migratedRefunds, hasLength(1));
    expect((migratedRefunds.single['amount'] as num).toDouble(), 10);

    await expectLater(
      db.importData('{"format":"wrong"}'),
      throwsFormatException,
    );
  });
  test('duplicate products are blocked, invoice number can be edited and zero stock can be archived', () async {
    final db = AppDatabase.instance;
    final raw = await db.database;
    await raw.delete('sale_item_batch_allocations');
    await raw.delete('sale_items');
    await raw.delete('sales');
    await raw.delete('supplier_return_cash_refunds');
    await raw.delete('supplier_return_settlements');
    await raw.delete('supplier_return_items');
    await raw.delete('supplier_returns');
    await raw.delete('purchase_payments');
    await raw.delete('inventory_adjustments');
    await raw.delete('stock_batches');
    await raw.delete('purchase_items');
    await raw.delete('purchase_invoices');
    await raw.delete('stock_movements');
    await raw.delete('supplier_entries');
    await raw.delete('suppliers');
    await raw.delete('products');
    await raw.delete('entries');
    await raw.delete('customers');
    await raw.delete('expenses');

    final productId = await db.saveProduct({
      'name': 'كوكاكولا 1ل', 'category': 'مشروبات', 'barcode': '',
      'buy_price': 100.0, 'sell_price': 140.0,
      'quantity': 0.0, 'min_quantity': 0.0,
    });
    await expectLater(
      db.saveProduct({
        'name': ' كوكاكولا 1ل ', 'category': 'تصنيف آخر', 'barcode': '',
        'buy_price': 100.0, 'sell_price': 140.0,
        'quantity': 0.0, 'min_quantity': 0.0,
      }),
      throwsStateError,
    );
    final otherVariantId = await db.saveProduct({
      'name': 'كوكاكولا 1ل', 'category': 'مشروبات', 'barcode': '',
      'buy_price': 100.0, 'sell_price': 130.0,
      'quantity': 0.0, 'min_quantity': 0.0,
    });

    final supplierId = await db.saveSupplier(name: 'مورد الاختبار', phone: '', note: '');
    final invoiceId = await db.createPurchaseInvoice(
      supplierId: supplierId,
      invoiceNumber: 'OLD-1',
      items: [{'product_id': productId, 'quantity': 1.0, 'unit_cost': 100.0}],
    );
    await db.updatePurchaseInvoiceNumber(invoiceId: invoiceId, invoiceNumber: 'NEW-1');
    expect((await db.getPurchaseInvoiceDetails(invoiceId))?['invoice_number'], 'NEW-1');

    await db.createPurchaseInvoice(
      supplierId: supplierId,
      items: [{
        'product_name': 'كوكاكولا 1ل',
        'category': 'تصنيف مختلف',
        'quantity': 1.0,
        'unit_cost': 100.0,
        'sell_price': 140.0,
      }],
    );
    final allProducts = await raw.query('products');
    expect(allProducts, hasLength(2));
    expect((allProducts.firstWhere((p) => p['id'] == productId)['quantity'] as num).toDouble(), 2);

    await db.archiveProduct(otherVariantId);
    expect((await db.getProducts()).any((p) => p['id'] == otherVariantId), isFalse);
    expect((await raw.query('products', where: 'id=?', whereArgs: [otherVariantId])).single['is_archived'], 1);
  });

  test('sale amount uses two-decimal rounding consistently', () async {
    final db = AppDatabase.instance;
    final raw = await db.database;
    final productId = await db.saveProduct({
      'name': 'اختبار التقريب ${DateTime.now().microsecondsSinceEpoch}',
      'category': 'اختبار',
      'barcode': '',
      'buy_price': 0.1,
      'sell_price': 0.3,
      'quantity': 1.0,
      'min_quantity': 0.0,
    });

    final saleId = await db.createSaleCart(
      items: [{
        'product_id': productId,
        'quantity': 1.0,
        'unit_price': 0.3,
      }],
      paid: 0.1 + 0.2,
    );

    final sale = (await raw.query('sales', where: 'id=?', whereArgs: [saleId])).single;
    expect((sale['total'] as num).toDouble(), 0.3);
    expect((sale['paid'] as num).toDouble(), 0.3);
  });


  test('automatic backup is refreshed after successful customer and ledger writes', () async {
    final db = AppDatabase.instance;
    final backupDirectory = await getDatabasesPath();
    final backupFile = File('$backupDirectory/daftar-almahal-auto-backup.json');

    final customerId = await db.addCustomer(Customer(
      id: null,
      name: 'عميل النسخ التلقائي ${DateTime.now().microsecondsSinceEpoch}',
      phone: '0550000000',
      createdAt: DateTime.now(),
    ));

    expect(await backupFile.exists(), isTrue);
    var snapshot = jsonDecode(await backupFile.readAsString()) as Map<String, dynamic>;
    expect(
      (snapshot['customers'] as List).any((row) => row['id'] == customerId),
      isTrue,
    );

    await db.addEntry(LedgerEntry(
      id: null,
      customerId: customerId,
      type: EntryType.debt,
      amount: 725,
      createdAt: DateTime.now(),
    ));

    snapshot = jsonDecode(await backupFile.readAsString()) as Map<String, dynamic>;
    expect(
      (snapshot['entries'] as List).any(
        (row) => row['customer_id'] == customerId && (row['amount'] as num) == 725,
      ),
      isTrue,
    );

    final files = Directory(backupDirectory)
        .listSync()
        .whereType<File>()
        .where((file) => file.path.endsWith('daftar-almahal-auto-backup.json'))
        .toList();
    expect(files, hasLength(1));
  });


  test('local sync outbox records inserts and cascading deletes with stable UUIDs', () async {
    final db = AppDatabase.instance;
    final raw = await db.database;
    await raw.delete('sync_outbox');
    await raw.delete('entries');
    await raw.delete('customers');

    final customerId = await db.addCustomer(Customer(
      id: null,
      name: 'زبون اختبار المزامنة',
      createdAt: DateTime.now(),
    ));
    final customer = (await raw.query(
      'customers', where: 'id=?', whereArgs: [customerId],
    )).single;
    final customerUuid = customer['sync_uuid'] as String;
    expect(customerUuid, matches(RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$')));

    await db.addEntry(LedgerEntry(
      id: null,
      customerId: customerId,
      type: EntryType.debt,
      amount: 250,
      createdAt: DateTime.now(),
    ));

    var changes = await db.getPendingSyncChanges();
    expect(changes.any((row) =>
      row['entity'] == 'customers' &&
      row['record_uuid'] == customerUuid &&
      row['operation'] == 'upsert'), isTrue);
    expect(changes.any((row) =>
      row['entity'] == 'entries' &&
      row['operation'] == 'upsert'), isTrue);

    await raw.delete('customers', where: 'id=?', whereArgs: [customerId]);
    changes = await db.getPendingSyncChanges(limit: 1000);
    expect(changes.any((row) =>
      row['entity'] == 'customers' &&
      row['record_uuid'] == customerUuid &&
      row['operation'] == 'delete'), isTrue);
    expect(changes.any((row) =>
      row['entity'] == 'entries' &&
      row['operation'] == 'delete'), isTrue);
  });


}
