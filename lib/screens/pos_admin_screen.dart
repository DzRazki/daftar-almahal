// ignore_for_file: use_build_context_synchronously, deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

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

  Future<void> _addPos() async {
    final code = TextEditingController();
    final name = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(_t('نقطة بيع جديدة')),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: code, decoration: InputDecoration(labelText: _t('الرمز (مثل P1)'))),
          TextField(controller: name, decoration: InputDecoration(labelText: _t('الاسم'))),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(_t('إلغاء'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(_t('إنشاء'))),
        ],
      ),
    );
    final shopId = _session?.shopId;
    if (ok == true && shopId != null && code.text.trim().isNotEmpty && name.text.trim().isNotEmpty) {
      await _guard(() => PosBackend.instance.createPos(shopId, code.text.trim(), name.text.trim()));
    }
    code.dispose();
    name.dispose();
  }

  Future<void> _addSeller(Map<String, dynamic> pos) async {
    final username = TextEditingController();
    final display = TextEditingController();
    final password = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('${_t('بائع جديد')} - ${pos['code']}'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(
              controller: username,
              decoration: InputDecoration(labelText: _t('اسم المستخدم (لاتيني)'))),
          TextField(
              controller: display, decoration: InputDecoration(labelText: _t('الاسم الظاهر'))),
          TextField(
              controller: password,
              obscureText: true,
              decoration: InputDecoration(labelText: _t('كلمة المرور (8 أحرف فأكثر)'))),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(_t('إلغاء'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(_t('إنشاء'))),
        ],
      ),
    );
    final shopId = _session?.shopId;
    if (ok == true && shopId != null) {
      await _guard(() => PosBackend.instance.createSeller(
            shopId: shopId,
            posId: pos['id'] as String,
            username: username.text,
            displayName: display.text,
            password: password.text,
          ));
    }
    username.dispose();
    display.dispose();
    password.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final session = _session;
    return Scaffold(
      appBar: AppBar(title: Text(_t('نقاط البيع والبائعون'))),
      floatingActionButton: session != null && session.isAdmin
          ? FloatingActionButton.extended(
              onPressed: _addPos,
              icon: const Icon(Icons.add),
              label: Text(_t('نقطة بيع')),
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
                    if (_pos.isEmpty) Text(_t('لا توجد نقاط بيع بعد. أنشئ أولى نقاطك.')),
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
            TextButton.icon(
              onPressed: () => _addSeller(pos),
              icon: const Icon(Icons.person_add_alt),
              label: Text(_t('إضافة بائع')),
            ),
          ]),
        ),
      ),
    );
  }
}
