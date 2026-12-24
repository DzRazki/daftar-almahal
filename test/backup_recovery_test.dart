import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:daftar_almahal/db/app_database.dart';
import 'package:daftar_almahal/services/cloud_backup_service.dart';

void main() {
  late Directory dir;
  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    dir = await Directory.systemTemp.createTemp('backup_recovery_');
    await databaseFactory.setDatabasesPath(dir.path);
  });

  test('recovery copies are timestamped and only the three newest are kept', () async {
    final local = AppBackupLocal();
    for (var i = 1; i <= 5; i++) {
      await local.saveRecovery('cloud_before_overwrite', jsonEncode({'n': i}));
      await Future<void>.delayed(const Duration(milliseconds: 3));
    }
    final files = dir
        .listSync()
        .whereType<File>()
        .where((f) => f.path.contains('cloud_before_overwrite_'))
        .toList()
      ..sort((a, b) => a.path.compareTo(b.path));
    expect(files.length, 3);
    expect(jsonDecode(files.last.readAsStringSync())['n'], 5);
    expect(jsonDecode(files.first.readAsStringSync())['n'], 3);
  });

  test('a second restore does not destroy the first recovery copy', () async {
    final db = AppDatabase.instance;
    await db.saveStoreProfile({'name': 'الحالة الأولى'});
    final first = jsonEncode(await db.exportData());
    await db.saveStoreProfile({'name': 'الحالة الثانية'});
    final second = jsonEncode(await db.exportData());

    await db.saveStoreProfile({'name': 'بيانات حالية 1'});
    await db.importData(first); // recovery = "بيانات حالية 1"
    await db.saveStoreProfile({'name': 'بيانات حالية 2'});
    await db.importData(second); // recovery = "بيانات حالية 2", previous one moves back

    final current = jsonDecode(File('${dir.path}/pre_restore_backup.json').readAsStringSync());
    final previous = jsonDecode(File('${dir.path}/pre_restore_backup.prev.json').readAsStringSync());
    String nameOf(Map backup) =>
        jsonDecode((backup['store_profile'] as List).first['profile_json'] as String)['name'] as String;
    expect(nameOf(current), 'بيانات حالية 2');
    expect(nameOf(previous), 'بيانات حالية 1');
  });
}
