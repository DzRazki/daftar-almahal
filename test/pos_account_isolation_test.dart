import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:daftar_almahal/services/pos_backend.dart';
import 'package:daftar_almahal/services/pos_store.dart';

Future<void> _fill(PosStore s) async {
  await s.replaceCatalog([
    {'id': 'p1', 'name': 'سكر', 'barcode': '1', 'sale_price': 100.0, 'stock_qty': 5.0, 'min_offline_stock': 0.0, 'active': 1},
  ]);
  await s.replaceCustomers([
    {'id': 'c1', 'name': 'زبون', 'phone': '', 'balance': 0.0, 'pending': 0},
  ]);
}

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  test('clearAll removes the previous account data from the device', () async {
    final s = await PosStore.openAt(inMemoryDatabasePath);
    await _fill(s);
    await s.upsertSale({'id': 's1', 'total': 100.0, 'paid': 100.0, 'created_at': '2026-12-24T10:00:00Z', 'synced': 1, 'failed': 0});
    expect(await s.catalogCount(), 1);

    await s.clearAll();

    expect(await s.catalogCount(), 0);
    expect(await s.searchCustomers(''), isEmpty);
    expect(await s.listSales(), isEmpty);
    expect(await s.pendingCount(), 0);
  });

  test('unsent commands are saved to a recovery file before the wipe', () async {
    final dir = await Directory.systemTemp.createTemp('pos_iso_');
    final s = await PosStore.openAt('${dir.path}/pos_data.db');
    await _fill(s);
    await s.enqueue('cmd-1', 'create_sale', {'p_total': 100});

    await s.clearAll();

    expect(await s.pendingCount(), 0);
    final files = dir.listSync().whereType<File>().where((f) => f.path.contains('pos_unsent_before_logout_')).toList();
    expect(files.length, 1);
    final saved = jsonDecode(files.single.readAsStringSync()) as List;
    expect(saved.single['command_uuid'], 'cmd-1');
  });

  test('an already sent command is not kept (nothing to recover) and no file is written', () async {
    final dir = await Directory.systemTemp.createTemp('pos_iso2_');
    final s = await PosStore.openAt('${dir.path}/pos_data.db');
    await s.enqueue('cmd-2', 'create_sale', {'p_total': 1});
    await s.markSent('cmd-2', {'ok': true});
    await s.clearAll();
    expect(dir.listSync().whereType<File>().where((f) => f.path.contains('pos_unsent')), isEmpty);
  });

  test('seller codes belong to one admin device session and are cleared', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    await PosSellerCodes.save('u1', 'abc-s1-pw');
    expect((await PosSellerCodes.all())['u1'], 'abc-s1-pw');
    await PosSellerCodes.clear();
    expect(await PosSellerCodes.all(), isEmpty);
  });
}
