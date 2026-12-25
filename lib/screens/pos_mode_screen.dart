// ignore_for_file: use_build_context_synchronously, deprecated_member_use
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show AuthException;

import '../services/app_strings.dart';
import '../services/pos_backend.dart';
import '../services/pos_session.dart';
import 'account_screen.dart';
import 'pos_admin_screen.dart';
import 'pos_center_screen.dart';
import 'pos_upload_screen.dart';
import '../services/pos_runtime.dart';

String _t(String arabic) => AppStrings.current(arabic);

/// رسالة مفهومة لخطأ من الخادم.
String posErrorText(Object error) {
  if (error is PosBackendException) {
    switch (error.code) {
      case 'username_taken':
        return _t('اسم المستخدم مستعمل مسبقاً');
      case 'invalid_username':
        return _t('اسم المستخدم: 3 إلى 30 حرفاً لاتينياً صغيراً أو أرقاماً');
      case 'weak_password':
        return _t('كلمة المرور يجب ألا تقل عن 8 أحرف');
      case 'not_a_seller':
        return _t('هذا الحساب ليس حساب بائع');
      case 'not_google_account':
        return _t('سجّل الدخول بحساب Google من شاشة الحساب أولاً');
      case 'unauthorized':
      case 'link_failed':
        return _t('تعذّر التحقق من حساب Google. سجّل الدخول من شاشة الحساب ثم أعد المحاولة');
      case 'bad_code':
        return _t('رمز الدخول غير صحيح. الصقه كما وصلك');
      case 'forbidden':
        return _t('لا تملك صلاحية هذه العملية');
    }
  }
  final text = error.toString().toLowerCase();
  if (error is AuthException) {
    if (text.contains('already registered') || text.contains('already been registered')) {
      return _t('هذا البريد مسجَّل مسبقاً. اضغط دخول بدل إنشاء حساب');
    }
    if (text.contains('rate limit') || text.contains('too many')) {
      return _t('محاولات كثيرة. انتظر قليلاً ثم أعد المحاولة');
    }
    if (text.contains('signups not allowed') || text.contains('signup is disabled')) {
      return _t('إنشاء الحسابات بالبريد معطّل. استعمل الدخول بحساب Google');
    }
    if (text.contains('valid email') || text.contains('invalid format') || text.contains('invalid email')) {
      return _t('البريد الإلكتروني غير صالح');
    }
  }
  if (text.contains('invalid login')) return _t('بيانات الدخول غير صحيحة');
  if (text.contains('socket') || text.contains('failed host lookup') || text.contains('network')) {
    return _t('لا يوجد اتصال بالإنترنت');
  }
  return _t('تعذر إتمام العملية');
}

/// نقطة الدخول إلى وضع نقاط البيع المتعددة (من الإعدادات). مغلق افتراضياً: لا يؤثر على التطبيق قبل الدخول.
class PosModeScreen extends StatefulWidget {
  const PosModeScreen({super.key});
  @override
  State<PosModeScreen> createState() => _PosModeScreenState();
}

class _PosModeScreenState extends State<PosModeScreen> {
  bool _sellerMode = false;
  bool _busy = false;
  String? _message;
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _shopCode = TextEditingController();
  final _username = TextEditingController();
  final _shopName = TextEditingController();
  final _sellerCode = TextEditingController();
  bool _needShopName = false;
  bool _sellerOverride = false; // هاتف مسجَّل بـ Google لكن المستخدم بائع

  @override
  void initState() {
    super.initState();
    if (PosBackend.googleEmail != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _googleAdminSignIn();
      });
    }
  }

  Future<void> _googleAdminSignIn() => _run(() async {
        final session = await PosBackend.instance.signInAdminWithGoogle();
        if (session == null && mounted) {
          setState(() => _needShopName = true);
        }
      });

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _shopCode.dispose();
    _username.dispose();
    _shopName.dispose();
    _sellerCode.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      await action();
    } catch (e) {
      if (mounted) setState(() => _message = posErrorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _adminSignIn() => _run(() async {
        if (_email.text.trim().isEmpty || _password.text.isEmpty) {
          setState(() => _message = _t('أدخل البريد الإلكتروني وكلمة المرور أولاً'));
          return;
        }
        final session = await PosBackend.instance.signInAdmin(_email.text, _password.text);
        if (session == null) {
          setState(() => _needShopName = true);
        }
      });

  Future<void> _adminSignUp() => _run(() async {
        if (_email.text.trim().isEmpty || _password.text.isEmpty) {
          setState(() => _message = _t('أدخل البريد الإلكتروني وكلمة المرور أولاً'));
          return;
        }
        final immediate = await PosBackend.instance.signUpAdmin(_email.text, _password.text);
        if (!immediate) {
          setState(() => _message = _t('أُرسل رابط تأكيد إلى بريدك. أكّده ثم اضغط دخول'));
        } else {
          setState(() => _needShopName = true);
        }
      });

  Future<void> _createShop() => _run(() async {
        if (_shopName.text.trim().isEmpty) {
          setState(() => _message = _t('أدخل اسم المحل'));
          return;
        }
        await PosBackend.instance.createShop(_shopName.text.trim());
        setState(() => _needShopName = false);
      });

  Future<void> _sellerSignInCode() => _run(() async {
        await PosBackend.instance.signInSellerWithCode(_sellerCode.text);
      });

  Future<void> _sellerSignIn() => _run(() async {
        await PosBackend.instance.signInSeller(
            _shopCode.text.trim(), _username.text.trim(), _password.text);
      });

  Future<void> _logout() => _run(() async {
        await PosBackend.instance.signOut();
      });

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<PosSession?>(
      valueListenable: PosSessionStore.instance.session,
      builder: (context, session, _) {
        return Scaffold(
          appBar: AppBar(title: Text(_t('نقاط البيع المتعددة'))),
          body: ListView(padding: const EdgeInsets.all(16), children: [
            if (session != null) ..._signedIn(session) else ..._signedOut(),
            if (_message != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(_message!, style: const TextStyle(color: Colors.red)),
              ),
            if (_busy) const Padding(
              padding: EdgeInsets.only(top: 16),
              child: Center(child: CircularProgressIndicator()),
            ),
          ]),
        );
      },
    );
  }

  List<Widget> _signedIn(PosSession session) => [
        Card(
          child: ListTile(
            leading: const Icon(Icons.storefront_outlined),
            title: Text(session.shopName),
            subtitle: Text(session.isAdmin
                ? _t('مسجّل كأدمن')
                : '${_t('مسجّل كبائع')} - ${session.posCode ?? ''} ${session.posName ?? ''}'),
          ),
        ),
        const SizedBox(height: 12),
        if (session.isAdmin)
          FilledButton.icon(
            onPressed: () => Navigator.push(
                context, MaterialPageRoute(builder: (_) => const PosAdminScreen())),
            icon: const Icon(Icons.admin_panel_settings_outlined),
            label: Text(_t('إدارة نقاط البيع والبائعين')),
          ),
        if (session.isAdmin) ...[
          const SizedBox(height: 8),
          FilledButton.tonalIcon(
            onPressed: () => Navigator.push(
                context, MaterialPageRoute(builder: (_) => const PosCenterScreen())),
            icon: const Icon(Icons.inventory_2_outlined),
            label: Text(_t('المركز: المخزون والسجل والمبيعات')),
          ),
          const SizedBox(height: 8),
          FilledButton.tonalIcon(
            onPressed: () => Navigator.push(
                context, MaterialPageRoute(builder: (_) => const PosUploadScreen())),
            icon: const Icon(Icons.cloud_upload_outlined),
            label: Text(_t('رفع المحل إلى المركز')),
          ),
        ],
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: () async {
            final sync = await PosRuntime.start();
            await sync.syncAll().catchError((_) {});
            if (mounted) setState(() => _message = '${_t('بانتظار الإرسال')}: ${sync.pending.value}');
          },
          icon: const Icon(Icons.sync),
          label: Text(_t('مزامنة الآن')),
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: _busy ? null : _logout,
          icon: const Icon(Icons.logout),
          label: Text(_t('تسجيل الخروج والعودة للوضع المستقل')),
        ),
      ];

  List<Widget> _signedOut() {
    if (PosBackend.googleEmail != null && !_sellerOverride) {
      if (_needShopName) {
        return [
          Text(_t('حسابك جاهز. أنشئ نقطة البيع للمتابعة.')),
          const SizedBox(height: 8),
          TextField(
            controller: _shopName,
            decoration: InputDecoration(labelText: _t('اسم المحل')),
          ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: _busy ? null : _createShop,
            child: Text(_t('إنشاء نقطة بيع')),
          ),
        ];
      }
      if (_message != null && !_busy) {
        return [
          FilledButton.tonal(
            onPressed: _googleAdminSignIn,
            child: Text(_t('إعادة المحاولة')),
          ),
          TextButton(
            onPressed: () => setState(() {
              _sellerOverride = true;
              _sellerMode = true;
            }),
            child: Text(_t('الدخول كبائع برمز الدخول')),
          ),
        ];
      }
      return [
        Text(_t('جارٍ تجهيز نقاط البيع لحساب Google الحالي...')),
        TextButton(
          onPressed: () => setState(() {
            _sellerOverride = true;
            _sellerMode = true;
          }),
          child: Text(_t('الدخول كبائع برمز الدخول')),
        ),
      ];
    }

    return [
        Text(
          _t('هذا الوضع اختياري. دون تسجيل الدخول يعمل التطبيق كما كان تماماً.'),
        ),
        const SizedBox(height: 12),
        SegmentedButton<bool>(
          segments: [
            ButtonSegment(value: false, label: Text(_t('أدمن'))),
            ButtonSegment(value: true, label: Text(_t('بائع'))),
          ],
          selected: {_sellerMode},
          onSelectionChanged: (v) => setState(() {
            _sellerMode = v.first;
            _message = null;
            _needShopName = false;
          }),
        ),
        const SizedBox(height: 12),
        if (_sellerMode) ..._sellerForm() else ..._adminForm(),
      ];
  }

  List<Widget> _adminForm() {
    if (_needShopName) {
      return [
        Text(_t('حسابك جاهز. أنشئ نقطة البيع للمتابعة.')),
        const SizedBox(height: 8),
        TextField(
          controller: _shopName,
          decoration: InputDecoration(labelText: _t('اسم المحل')),
        ),
        const SizedBox(height: 12),
        FilledButton(onPressed: _busy ? null : _createShop, child: Text(_t('إنشاء نقطة بيع'))),
      ];
    }
    return [
      Text(_t('سجّل الدخول بحساب Google ليصبح هذا الحساب هو أدمن المتجر، دون كلمة مرور ثانية.')),
      const SizedBox(height: 12),
      FilledButton.icon(
        onPressed: _busy ? null : _openGoogleAccount,
        icon: const Icon(Icons.login),
        label: Text(_t('تسجيل الدخول بحساب Google')),
      ),
      ExpansionTile(
        title: Text(_t('خيارات متقدمة (بريد وكلمة مرور)')),
        children: [
          TextField(
            controller: _email,
            keyboardType: TextInputType.emailAddress,
            decoration: InputDecoration(labelText: _t('البريد الإلكتروني')),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _password,
            obscureText: true,
            decoration: InputDecoration(labelText: _t('كلمة المرور')),
          ),
          const SizedBox(height: 12),
          FilledButton(onPressed: _busy ? null : _adminSignIn, child: Text(_t('دخول'))),
          TextButton(onPressed: _busy ? null : _adminSignUp, child: Text(_t('إنشاء حساب أدمن جديد'))),
        ],
      ),
    ];
  }

  Future<void> _openGoogleAccount() async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => AccountScreen()));
    if (!mounted) return;
    setState(() => _message = null);
    if (PosBackend.googleEmail != null) {
      unawaited(_googleAdminSignIn());
    }
  }

  List<Widget> _sellerForm() => [
        TextField(
          controller: _sellerCode,
          decoration: InputDecoration(
            labelText: _t('رمز الدخول (الصقه كما وصلك من الأدمن)'),
            suffixIcon: IconButton(
              icon: const Icon(Icons.paste),
              onPressed: () async {
                final d = await Clipboard.getData('text/plain');
                if (d?.text != null) _sellerCode.text = d!.text!.trim();
              },
            ),
          ),
        ),
        const SizedBox(height: 12),
        FilledButton(onPressed: _busy ? null : _sellerSignInCode, child: Text(_t('دخول البائع'))),
        ExpansionTile(
          title: Text(_t('الدخول بالبيانات يدوياً')),
          children: [
            TextField(
              controller: _shopCode,
              decoration: InputDecoration(labelText: _t('رمز المحل')),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _username,
              decoration: InputDecoration(labelText: _t('اسم المستخدم')),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _password,
              obscureText: true,
              decoration: InputDecoration(labelText: _t('كلمة المرور')),
            ),
            const SizedBox(height: 12),
            OutlinedButton(onPressed: _busy ? null : _sellerSignIn, child: Text(_t('دخول'))),
          ],
        ),
      ];
}
