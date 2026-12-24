import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:daftar_almahal/db/app_database.dart';
import 'package:daftar_almahal/services/cloud_backup_service.dart';

/// A tiny in-memory "cloud": one object per account, with failure switches.
class FakeCloud implements BackupRemote {
  @override
  String? userId = 'user-1';
  List<int>? object;
  int version = 0;
  bool offline = false; // every call fails like a lost connection
  bool failUpload = false; // upload is refused before anything is stored
  bool corruptUpload = false; // upload "succeeds" but stores different bytes
  int uploads = 0;

  void _net() {
    if (offline) throw const SocketException('connection lost');
  }

  @override
  Future<String?> stamp() async {
    _net();
    return object == null ? null : 'v$version';
  }

  @override
  Future<List<int>?> download() async {
    _net();
    return object;
  }

  @override
  Future<void> upload(List<int> bytes) async {
    _net();
    if (failUpload) throw const SocketException('upload failed');
    object = corruptUpload ? [...bytes, 32] : List<int>.from(bytes);
    version++;
    uploads++;
  }

  String get tag => jsonDecode(utf8.decode(object!))['tag'] as String;
}

/// A fake phone: store data + local automatic backup + recovery copies.
class FakePhone implements BackupLocal {
  String? dataTag; // null = empty installation
  List<int>? autoBackup;
  final recoveries = <String, List<String>>{};
  final DateTime Function() clock;
  FakePhone(this.clock);

  @override
  Future<bool> hasBusinessData() async => dataTag != null;

  /// A user operation: change data, then the app refreshes the local backup.
  void edit(String tag, DateTime at) {
    dataTag = tag;
    autoBackup = utf8.encode(_json(tag, at));
  }

  @override
  Future<void> importData(String json) async {
    final decoded = jsonDecode(json) as Map;
    if (dataTag != null) {
      (recoveries['pre_restore'] ??= []).add(dataTag!);
    }
    dataTag = decoded['tag'] as String;
    // importData refreshes the local automatic backup (like the real app).
    autoBackup = utf8.encode(_json(dataTag!, clock()));
  }

  @override
  Future<List<int>?> readAutomaticBackup() async => autoBackup;

  @override
  Future<void> saveRecovery(String prefix, String content) async {
    (recoveries[prefix] ??= []).add(jsonDecode(content)['tag'] as String);
  }
}

String _json(String tag, DateTime at) => jsonEncode({
      'format': 'daftar-almahal-backup',
      'version': kBackupFormatVersion,
      'created_at': at.toIso8601String(),
      'tag': tag,
    });

/// Each phone has its own SharedPreferences; swap them around the call.
class Device {
  final FakePhone phone;
  Map<String, Object> prefs = {};
  late final CloudBackupService service;
  Device(FakeCloud cloud, DateTime Function() clock) : phone = FakePhone(clock) {
    service = CloudBackupService.withBackends(remote: cloud, local: phone);
  }

  Future<T> run<T>(Future<T> Function() action) async {
    SharedPreferences.setMockInitialValues(prefs);
    try {
      return await action();
    } finally {
      final p = await SharedPreferences.getInstance();
      prefs = {for (final k in p.getKeys()) k: p.get(k)!};
    }
  }

  Future<bool> sync() => run(service.synchronizeAccountBackup);
  Future<Map<String, Object?>> lastUpload() => run(service.getLastUploadInfo);
}

void main() {
  late FakeCloud cloud;
  var tick = 0;
  // Strictly increasing fake clock so "newer" is unambiguous.
  DateTime clock() => DateTime(2026, 12, 1).add(Duration(minutes: ++tick));
  Device newDevice() => Device(cloud, clock);

  setUp(() {
    cloud = FakeCloud();
    tick = 0;
  });

  test('new phone: restores the account data automatically and never uploads an empty database', () async {
    final a = newDevice()..phone.edit('shop-data', clock());
    expect(await a.sync(), isTrue);
    expect(cloud.tag, 'shop-data');

    final fresh = newDevice();
    expect(await fresh.phone.hasBusinessData(), isFalse);
    expect(await fresh.sync(), isTrue);
    expect(fresh.phone.dataTag, 'shop-data');
    expect(cloud.tag, 'shop-data'); // cloud still holds the real data
  });

  test('new phone with no connection: nothing happens, local stays empty, later retry restores', () async {
    final a = newDevice()..phone.edit('shop-data', clock());
    await a.sync();
    final fresh = newDevice();
    cloud.offline = true;
    await expectLater(fresh.sync(), throwsA(isA<SocketException>()));
    expect(fresh.phone.dataTag, isNull);
    cloud.offline = false;
    await fresh.sync();
    expect(fresh.phone.dataTag, 'shop-data');
  });

  test('connection lost during upload: local data and local backup are untouched, retry succeeds', () async {
    final d = newDevice()..phone.edit('v1', clock());
    await d.sync();
    d.phone.edit('v2', clock());
    final localBefore = List<int>.from(d.phone.autoBackup!);

    cloud.offline = true;
    await expectLater(d.sync(), throwsA(isA<SocketException>()));
    expect(d.phone.dataTag, 'v2');
    expect(d.phone.autoBackup, localBefore);
    expect(cloud.tag, 'v1'); // cloud keeps the last good copy

    cloud.offline = false;
    expect(await d.sync(), isTrue);
    expect(cloud.tag, 'v2');
  });

  test('upload refused: local copy intact, no success is recorded', () async {
    final d = newDevice()..phone.edit('v1', clock());
    cloud.failUpload = true;
    final localBefore = List<int>.from(d.phone.autoBackup!);
    await expectLater(d.sync(), throwsA(isA<SocketException>()));
    expect(d.phone.dataTag, 'v1');
    expect(d.phone.autoBackup, localBefore);
    expect((await d.lastUpload())['uploaded_at'], isNull);
    expect(cloud.object, isNull);
  });

  test('upload that cannot be verified is not reported as success and keeps local data', () async {
    final d = newDevice()..phone.edit('v1', clock());
    cloud.corruptUpload = true;
    await expectLater(d.sync(), throwsA(isA<FormatException>()));
    expect(d.phone.dataTag, 'v1');
    expect((await d.lastUpload())['uploaded_at'], isNull);
  });

  test('two phones, cloud copy is newer: the older phone restores it and keeps its own copy as recovery', () async {
    final a = newDevice()..phone.edit('base', clock());
    await a.sync();
    final b = newDevice();
    await b.sync(); // B restores "base" and records the cloud stamp

    a.phone.edit('from-A', clock());
    await a.sync(); // cloud now has A's newer data
    b.phone.edit('from-B-older', DateTime(2026, 12, 1)); // B edited earlier, offline
    await b.sync();

    expect(b.phone.dataTag, 'from-A');
    expect(b.phone.recoveries['pre_restore'], contains('from-B-older'));
    expect(cloud.tag, 'from-A');
  });

  test('two phones, local copy is newer: it replaces the cloud copy and the old cloud copy is kept', () async {
    final a = newDevice()..phone.edit('base', clock());
    await a.sync();
    final b = newDevice();
    await b.sync();

    a.phone.edit('from-A', clock());
    await a.sync();
    b.phone.edit('from-B-newer', clock()); // later than A's upload
    await b.sync();

    expect(cloud.tag, 'from-B-newer');
    expect(b.phone.recoveries['cloud_before_overwrite'], ['from-A']);
  });

  test('normal repeated syncs on one phone never download or create recovery copies', () async {
    final d = newDevice()..phone.edit('v1', clock());
    await d.sync();
    d.phone.edit('v2', clock());
    await d.sync();
    d.phone.edit('v3', clock());
    await d.sync();
    expect(cloud.tag, 'v3');
    expect(d.phone.recoveries, isEmpty);
  });

  test('logged out: nothing is uploaded or restored', () async {
    cloud.userId = null;
    final d = newDevice()..phone.edit('v1', clock());
    expect(await d.sync(), isFalse);
    expect(cloud.object, isNull);
  });
}
