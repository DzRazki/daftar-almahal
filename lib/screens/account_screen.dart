// ignore_for_file: use_build_context_synchronously, deprecated_member_use
import 'dart:async';

import 'package:flutter/material.dart' hide Text;
import '../widgets/auto_text.dart';
import '../services/app_strings.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../services/cloud_backup_service.dart';

/// Email and Google authentication UI for the Metjari cloud account.
class AccountScreen extends StatefulWidget {
  AccountScreen({super.key});

  @override
  State<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends State<AccountScreen> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _storeName = TextEditingController(text: AppStrings.current('متجري'));
  bool _creating = false;
  bool _busy = false;
  bool _obscure = true;
  String? _message;
  bool _messageIsError = false;
  bool _googleSignInPending = false;
  late final StreamSubscription<AuthState> _authSubscription;
  static const _googleRedirectUrl =
      'com.dzrazki.daftaralmahal://login-callback';

  @override
  void initState() {
    super.initState();
    _authSubscription = _client?.auth.onAuthStateChange.listen((state) {
          if (state.event == AuthChangeEvent.signedIn &&
              _googleSignInPending) {
            _googleSignInPending = false;
            unawaited(_completeGoogleSignIn());
          }
        }) ??
        const Stream<AuthState>.empty().listen((_) {});
  }

  Future<void> _completeGoogleSignIn() async {
    if (!mounted) return;
    // Authentication is complete. Do not keep the login screen busy while
    // the independent cloud-backup operation runs.
    setState(() {
      _busy = false;
      _message = 'تم تسجيل الدخول باستخدام Google. جارٍ مزامنة النسخة الاحتياطية في الخلفية.';
      _messageIsError = false;
    });
    unawaited(_synchronizeGoogleBackupInBackground());
  }

  Future<void> _synchronizeGoogleBackupInBackground() async {
    try {
      final synchronized =
          await CloudBackupService.instance.synchronizeAccountBackup();
      if (!mounted) return;
      setState(() {
        _message = synchronized
            ? 'تم تسجيل الدخول ومزامنة النسخة الاحتياطية التلقائية بنجاح.'
            : 'تم تسجيل الدخول. المزامنة مستمرة أو ستُعاد تلقائياً عند توفر الاتصال.';
        _messageIsError = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _message =
            'تم تسجيل الدخول، لكن تعذرت المزامنة الآن. بياناتك المحلية محفوظة وستتم إعادة المحاولة عند عودة الاتصال.';
        _messageIsError = true;
      });
    }
  }

  Future<void> _signInWithGoogle() async {
    final client = _client;
    if (client == null) {
      setState(() {
        _message = 'تعذر الاتصال بخدمة الحسابات. تحقق من الإنترنت ثم أعد المحاولة.';
        _messageIsError = true;
      });
      return;
    }
    setState(() {
      _busy = true;
      _message = null;
      _googleSignInPending = true;
    });
    try {
      final launched = await client.auth.signInWithOAuth(
        OAuthProvider.google,
        redirectTo: _googleRedirectUrl,
      );
      if (!launched) {
        _googleSignInPending = false;
        _message = 'تعذر فتح صفحة تسجيل الدخول باستخدام Google.';
        _messageIsError = true;
      } else {
        _message = 'أكمل تسجيل الدخول في Google، وسيعود التطبيق تلقائياً.';
        _messageIsError = false;
      }
    } on AuthException catch (error) {
      _googleSignInPending = false;
      _message = _friendlyAuthError(error);
      _messageIsError = true;
    } catch (_) {
      _googleSignInPending = false;
      _message = 'تعذر بدء تسجيل الدخول باستخدام Google. تحقق من إعداد الخدمة والإنترنت.';
      _messageIsError = true;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  SupabaseClient? get _client {
    try {
      return Supabase.instance.client;
    } catch (_) {
      return null;
    }
  }

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _storeName.dispose();
    _authSubscription.cancel();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    final client = _client;
    if (client == null) {
      setState(() {
        _message = 'تعذر الاتصال بخدمة الحسابات. تحقق من الإنترنت ثم أعد المحاولة.';
        _messageIsError = true;
      });
      return;
    }
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      if (_creating) {
        final response = await client.auth.signUp(
          email: _email.text.trim(),
          password: _password.text,
          data: {'store_name': _storeName.text.trim()},
        );
        if (response.session == null) {
          _message = 'تم إنشاء طلب الحساب. تحقق من بريدك الإلكتروني لتأكيد التسجيل، ثم سجّل الدخول.';
        } else {
          _message = 'تم إنشاء الحساب وتسجيل الدخول بنجاح.';
        }
      } else {
        await client.auth.signInWithPassword(
          email: _email.text.trim(),
          password: _password.text,
        );
        _message = 'تم تسجيل الدخول بنجاح.';
      }
      _messageIsError = false;
      if (client.auth.currentUser != null) {
        try {
          final synchronized = await CloudBackupService.instance.synchronizeAccountBackup();
          _message = synchronized
              ? 'تم تسجيل الدخول ومزامنة النسخة الاحتياطية التلقائية. إذا كان هذا هاتفاً جديداً فقد استُعيدت بيانات المتجر تلقائياً.'
              : 'تم تسجيل الدخول. ستتم استعادة النسخة أو رفعها تلقائياً عند توفر الاتصال.';
          _messageIsError = false;
        } catch (_) {
          _message = 'تم تسجيل الدخول، لكن تعذرت مزامنة النسخة الآن. بياناتك المحلية محفوظة، وستتم إعادة المحاولة عند عودة الاتصال.';
          _messageIsError = true;
        }
      }
    } on AuthException catch (error) {
      _message = _friendlyAuthError(error);
      _messageIsError = true;
    } catch (_) {
      _message = 'تعذرت العملية حالياً. تحقق من الاتصال وحاول مجدداً.';
      _messageIsError = true;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _friendlyAuthError(AuthException error) {
    final message = error.message.toLowerCase();
    if (message.contains('invalid login credentials')) {
      return AppStrings.current('البريد الإلكتروني أو كلمة المرور غير صحيحة.');
    }
    if (message.contains('already registered') ||
        message.contains('user already registered')) {
      return AppStrings.current('هذا البريد مسجل مسبقاً. اختر تسجيل الدخول.');
    }
    if (message.contains('password') &&
        (message.contains('weak') || message.contains('short'))) {
      return AppStrings.current('كلمة المرور ضعيفة. استخدم 8 أحرف على الأقل.');
    }
    if (message.contains('email not confirmed')) {
      return AppStrings.current('أكد بريدك الإلكتروني أولاً من رسالة Supabase.');
    }
    if (message.contains('rate limit')) {
      return AppStrings.current('محاولات كثيرة. انتظر قليلاً ثم أعد المحاولة.');
    }
    return AppStrings.current('تعذر إتمام العملية: ${error.message}');
  }

  Future<void> _signOut() async {
    final client = _client;
    if (client == null) return;
    setState(() => _busy = true);
    try {
      await client.auth.signOut();
      if (mounted) {
        setState(() {
          _message = 'تم تسجيل الخروج. بياناتك المحلية لم تتغير.';
          _messageIsError = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _message = 'تعذر تسجيل الخروج. حاول مجدداً.';
          _messageIsError = true;
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final client = _client;
    final user = client?.auth.currentUser;
    return Scaffold(
      appBar: AppBar(title: Text(AppStrings.current('الحساب السحابي'))),
      body: ListView(
        padding: const EdgeInsets.all(18),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                children: [
                  Icon(Icons.cloud_done_outlined,
                      size: 44, color: Color(0xFF176B57)),
                  SizedBox(height: 10),
                  Text(
                    user == null ? 'حساب متجري' : 'الحساب متصل',
                    style: TextStyle(
                        fontSize: 20, fontWeight: FontWeight.bold),
                  ),
                  SizedBox(height: 6),
                  Text(
                    user == null
                        ? 'أنشئ حساباً لحماية إمكانية استرجاع بيانات متجرك عند تغيير الهاتف.'
                        : user.email ?? '',
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          ),
          SizedBox(height: 16),
          if (user != null) ...[
            Card(
              child: Padding(
                padding: EdgeInsets.all(14),
                child: Text(
                    'الحساب مرتبط. يرفع التطبيق ملف النسخة الاحتياطية التلقائية الوحيد إلى مساحة خاصة بحسابك بعد تحديثه، ويمكن استعادته على هاتف آخر.'),
              ),
            ),
            SizedBox(height: 12),
            FilledButton.icon(
              onPressed: _busy ? null : _signOut,
              icon: Icon(Icons.logout),
              label: Text(AppStrings.current('تسجيل الخروج')),
            ),
          ] else ...[
            SegmentedButton<bool>(
              segments: [
                ButtonSegment(
                    value: false,
                    label: Text(AppStrings.current('تسجيل الدخول')),
                    icon: Icon(Icons.login)),
                ButtonSegment(
                    value: true,
                    label: Text(AppStrings.current('إنشاء حساب')),
                    icon: Icon(Icons.person_add_alt_1)),
              ],
              selected: {_creating},
              onSelectionChanged: _busy
                  ? null
                  : (value) => setState(() {
                        _creating = value.first;
                        _message = null;
                      }),
            ),
            SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: _busy ? null : _signInWithGoogle,
                icon: Icon(Icons.g_mobiledata, size: 30),
                label: Text(_creating
                    ? 'إنشاء حساب باستخدام Google'
                    : 'المتابعة باستخدام Google'),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(50),
                  side: BorderSide(color: Color(0xFFD5DDD9)),
                  foregroundColor: Color(0xFF26332E),
                ),
              ),
            ),
            SizedBox(height: 14),
            Row(
              children: [
                Expanded(child: Divider()),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Text('أو باستخدام البريد الإلكتروني',
                      style: TextStyle(color: Colors.grey.shade700)),
                ),
                Expanded(child: Divider()),
              ],
            ),
            SizedBox(height: 14),
            Form(
              key: _formKey,
              child: Column(
                children: [
                  if (_creating) ...[
                    TextFormField(
                      controller: _storeName,
                      textInputAction: TextInputAction.next,
                      decoration:
                          InputDecoration(labelText: AppStrings.current('اسم المتجر')),
                      validator: (value) =>
                          _creating && (value == null || value.trim().isEmpty)
                              ? 'أدخل اسم المتجر.'
                              : null,
                    ),
                    SizedBox(height: 12),
                  ],
                  TextFormField(
                    controller: _email,
                    keyboardType: TextInputType.emailAddress,
                    textInputAction: TextInputAction.next,
                    decoration: InputDecoration(
                      labelText: AppStrings.current('البريد الإلكتروني'),
                      prefixIcon: Icon(Icons.email_outlined),
                    ),
                    validator: (value) {
                      final email = value?.trim() ?? '';
                      if (!email.contains('@') || !email.contains('.')) {
                        return AppStrings.current('أدخل بريداً إلكترونياً صحيحاً.');
                      }
                      return null;
                    },
                  ),
                  SizedBox(height: 12),
                  TextFormField(
                    controller: _password,
                    obscureText: _obscure,
                    onFieldSubmitted: (_) {
                      if (!_busy) _submit();
                    },
                    decoration: InputDecoration(
                      labelText: AppStrings.current('كلمة المرور'),
                      prefixIcon: Icon(Icons.lock_outline),
                      suffixIcon: IconButton(
                        onPressed: () =>
                            setState(() => _obscure = !_obscure),
                        icon: Icon(_obscure
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined),
                      ),
                    ),
                    validator: (value) {
                      final password = value ?? '';
                      if (_creating && password.length < 8) {
                        return AppStrings.current('كلمة المرور يجب أن تكون 8 أحرف على الأقل.');
                      }
                      if (password.isEmpty) return AppStrings.current('أدخل كلمة المرور.');
                      return null;
                    },
                  ),
                  SizedBox(height: 18),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: _busy ? null : _submit,
                      child: _busy
                          ? SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Text(_creating ? 'إنشاء الحساب' : 'تسجيل الدخول'),
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (_message != null) ...[
            SizedBox(height: 14),
            Text(
              _message!,
              style: TextStyle(
                  color: _messageIsError
                      ? Colors.red.shade700
                      : Color(0xFF176B57)),
              textAlign: TextAlign.center,
            ),
          ],
          SizedBox(height: 20),
          Text(
            'النسخ السحابي يستخدم ملف النسخة التلقائية الوحيد فقط. تبقى قاعدة البيانات المحلية هي الأساس ويعمل التطبيق دون إنترنت.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, color: Colors.black54),
          ),
        ],
      ),
    );
  }
}
