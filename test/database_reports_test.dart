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
    await raw.delete('entries');
    await raw.delete('customers');
    await db.importData(jsonEncode(backup));

    final customers = await db.getCustomers();
    expect(customers, hasLength(1));
    expect(customers.single.name, 'عميل النسخة');
    expect(customers.single.balance, 450);
    expect(await db.getEntries(customerId), hasLength(1));

    expect(() => db.importData('{"format":"wrong"}'), throwsFormatException);
  });
}
