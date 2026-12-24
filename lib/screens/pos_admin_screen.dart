// ignore_for_file: use_build_context_synchronously, deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../services/app_strings.dart';
import '../services/pos_backend.dart';
import '../services/pos_session.dart';
import 'pos_mode_screen.dart' show posErrorText;

String _t(String arabic) => AppStrings.current(arabic);

/// إدارة نقاط البيع وحسابات البائعين (للأدمن فقط).
class PosAdminScreen extends StatefulWidget {
  const PosAdminScreen({super.key});
  @override
  State<PosAdminScreen> createState() => _PosAdminScreenState();
}

class _PosAdminScreenState extends State<PosAdminScreen> {
  List<Map<String, dynamic>> _pos = [];
  List<Map<String, dynamic>> _members = [];
  bool _loading = true;
  String? _error;

  PosSession? get _session => PosSessionStore.instance.session.value;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    final session = _session;
    if (session == null || !PosAccess.canManagePosAndSellers(session)) {
      setState(() {
        _loading = false;
        _error = _t('لا تملك صلاحية هذه الشاشة');
      });
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final pos = await PosBackend.instance.listPos();
      final members = await PosBackend.instance.listMembers(session.shopId);
      if (!mounted) return;
      setState(() {
        _pos = pos;
        _members = members;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = posErrorText(e);
      });
    }
  }

  Future<void> _guard(Future<void> Function() action) async {
    try {
      await action();
      await _reload();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(posErrorText(e))));
    }
  }

  /// إضافة بائع بخطوة واحدة: الاسم فقط. تُنشأ نقطة بيعه ورمز دخوله تلقائياً.
  Future<void> _addSellerQuick() async {
    final session = _session;
    if (session == null) return;
    final name = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(_t('بائع جديد')),
        content: TextField(
          controller: name,
          autofocus: true,
          decoration: InputDecoration(labelText: _t('اسم البائع')),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(_t('إلغاء'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(_t('إنشاء'))),
        ],
      ),
    );
    final display = name.text.trim();
    name.dispose();
    if (ok != true || display.isEmpty) return;
    try {
      var n = _pos.length + 1;
      final used = _pos.map((p) => '${p['code']}').toSet();
      while (used.contains('P$n')) {
        n++;
      }
      final username = 's${randomCodePart(5)}';
      final password = randomCodePart(10);
      await PosBackend.instance.createPos(session.shopId, 'P$n', display);
      final posId = (await PosBackend.instance.listPos())
          .firstWhere((p) => p['code'] == 'P$n')['id'] as String;
      await PosBackend.instance.createSeller(
        shopId: session.shopId,
        posId: posId,
        username: username,
        displayName: display,
        password: password,
      );
      await _reload();
      if (!mounted) return;
      final code = buildSellerCode(session.loginCode, username, password);
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('${_t('رمز دخول')} $display'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            SelectableText(code, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Text(_t('أرسله للبائع. يلصقه في شاشة «بائع» ويدخل. احفظه الآن: لا يُعرض مرة أخرى.')),
          ]),
          actions: [
            TextButton(
              onPressed: () => Clipboard.setData(ClipboardData(text: code)),
              child: Text(_t('نسخ')),
            ),
            FilledButton(
              onPressed: () => Share.share(code),
              child: Text(_t('مشاركة')),
            ),
            TextButton(onPressed: () => Navigator.pop(ctx), child: Text(_t('تم'))),
          ],
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(posErrorText(e))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = _session;
    return Scaffold(
      appBar: AppBar(title: Text(_t('نقاط البيع والبائعون'))),
      floatingActionButton: session != null && session.isAdmin
          ? FloatingActionButton.extended(
              onPressed: _addSellerQuick,
              icon: const Icon(Icons.person_add_alt),
              label: Text(_t('بائع جديد')),
            )
          : null,
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(child: Text(_error!))
              : RefreshIndicator(
                  onRefresh: _reload,
                  child: ListView(padding: const EdgeInsets.all(16), children: [
                    if (session != null)
                      Card(
                        child: ListTile(
                          title: Text(_t('رمز المحل للبائعين')),
                          subtitle: Text(session.loginCode),
                          trailing: IconButton(
                            icon: const Icon(Icons.copy),
                            onPressed: () => Clipboard.setData(ClipboardData(text: session.loginCode)),
                          ),
                        ),
                      ),
                    const SizedBox(height: 12),
                    if (_pos.isEmpty) Text(_t('لا يوجد بائعون بعد. اضغط «بائع جديد».')),
                    for (final pos in _pos) _posCard(pos, session),
                  ]),
                ),
    );
  }

  Widget _posCard(Map<String, dynamic> pos, PosSession? session) {
    final sellers = _members.where((m) => m['role'] == 'seller' && m['pos_id'] == pos['id']).toList();
    final shopId = session?.shopId;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(
                child: Text('${pos['code']} - ${pos['name']}',
                    style: const TextStyle(fontWeight: FontWeight.bold)),
              ),
              Switch(
                value: pos['active'] == true,
                onChanged: shopId == null
                    ? null
                    : (v) => _guard(() =>
                        PosBackend.instance.setPosActive(shopId, pos['id'] as String, v)),
              ),
            ]),
            for (final s in sellers)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.person_outline),
                title: Text('${s['display_name'] ?? ''}'),
                subtitle: Text('${s['username'] ?? ''}'),
                trailing: Switch(
                  value: s['active'] == true,
                  onChanged: shopId == null
                      ? null
                      : (v) => _guard(() => PosBackend.instance
                          .setMemberActive(shopId, s['user_id'] as String, v)),
                ),
              ),
          ]),
        ),
      ),
    );
  }
}
