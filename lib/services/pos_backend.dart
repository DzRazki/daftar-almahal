import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'pos_runtime.dart';
import 'pos_session.dart';
import 'pos_store.dart';

/// عنوان خادم نقاط البيع. حالياً مشروع الاختبار matjari-test (منفصل تماماً عن مشروع النسخ الاحتياطي).
const posSupabaseUrl = 'https://hguwygstuinivgqbjlxe.supabase.co';
const posSupabasePublishableKey = 'sb_publishable_W98hgLWG6gG1dD9UMR9kxw_iFw8tlXI';

class PosBackendException implements Exception {
  final String code;
  final String? detail;
  const PosBackendException(this.code, [this.detail]);
  @override
  String toString() => 'PosBackendException($code${detail == null ? '' : ': $detail'})';
}

/// بريد البائع الداخلي: اسم المستخدم + رمز المحل (لا يُستعمل للمراسلة).
String sellerEmail(String username, String loginCode) =>
    '${username.trim().toLowerCase()}.${loginCode.trim().toLowerCase()}@sellers.matjari.invalid';

/// رمز دخول البائع الواحد: رمز المحل-اسم المستخدم-كلمة المرور.
String buildSellerCode(String loginCode, String username, String password) =>
    '$loginCode-$username-$password';

/// يفكّ رمز الدخول؛ null إذا كان الشكل غير صحيح.
({String loginCode, String username, String password})? parseSellerCode(String raw) {
  final parts = raw.trim().split('-');
  if (parts.length != 3 || parts.any((p) => p.isEmpty)) return null;
  return (loginCode: parts[0].toLowerCase(), username: parts[1].toLowerCase(), password: parts[2]);
}

final Random _codeRandom = Random.secure();
String randomCodePart(int length, {bool digitsToo = true}) {
  const letters = 'abcdefghjkmnpqrstuvwxyz';
  const all = '$letters${'23456789'}';
  final chars = digitsToo ? all : letters;
  return List.generate(length, (_) => chars[_codeRandom.nextInt(chars.length)]).join();
}

/// عميل Supabase مستقل لخادم نقاط البيع، لا يمسّ حساب النسخ الاحتياطي الحالي.
class PosBackend {
  PosBackend._();
  static final PosBackend instance = PosBackend._();

  static const _authKey = 'pos_auth_session_v1';

  SupabaseClient? _client;

  SupabaseClient get client {
    final existing = _client;
    if (existing != null) return existing;
    final created = SupabaseClient(posSupabaseUrl, posSupabasePublishableKey);
    created.auth.onAuthStateChange.listen((state) async {
      final session = state.session;
      try {
        final prefs = await SharedPreferences.getInstance();
        if (session == null) {
          await prefs.remove(_authKey);
        } else {
          await prefs.setString(_authKey, jsonEncode(session.toJson()));
        }
      } catch (_) {}
    });
    _client = created;
    return created;
  }

  /// يستعيد جلسة تسجيل الدخول المحفوظة إن أمكن (يفشل بصمت دون إنترنت).
  Future<void> restoreAuth() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_authKey);
      if (raw == null) return;
      await client.auth.recoverSession(raw);
    } catch (_) {}
  }

  Future<PosSession?> _loadMembership() async {
    final res = await client.rpc('my_membership');
    if (res == null) return null;
    return PosSession.fromMembership(Map<String, dynamic>.from(res as Map));
  }

  Future<PosSession?> signInAdmin(String email, String password) async {
    await client.auth.signInWithPassword(email: email.trim(), password: password);
    return _finish(await _loadMembership());
  }

  /// true إذا فُعّل الحساب مباشرة، false إذا يلزم تأكيد البريد أولاً.
  Future<bool> signUpAdmin(String email, String password) async {
    final res = await client.auth.signUp(email: email.trim(), password: password);
    return res.session != null;
  }

  /// بريد حساب Google المسجَّل به في التطبيق (مشروع النسخ الاحتياطي)، أو null.
  static String? get googleEmail {
    try {
      final user = Supabase.instance.client.auth.currentUser;
      if (user == null || user.email == null) return null;
      final google = (user.identities ?? []).any((i) => i.provider == 'google') ||
          user.appMetadata['provider'] == 'google';
      return google ? user.email : null;
    } catch (_) {
      return null;
    }
  }

  /// يثبت الخادم هوية Google ثم يعيد رمزاً لمرة واحدة لإنشاء جلسة POS دون كلمة مرور ثانية.
  Future<PosSession?> signInAdminWithGoogle() async {
    final token = Supabase.instance.client.auth.currentSession?.accessToken;
    if (token == null || googleEmail == null) {
      throw const PosBackendException('not_google_account');
    }

    final dynamic response;
    try {
      response = await client.functions.invoke(
        'admin_from_google',
        body: {'access_token': token},
      );
    } on FunctionException catch (e) {
      final details = e.details;
      final code = details is Map && details['error'] is String
          ? details['error'] as String
          : 'create_failed';
      throw PosBackendException(code);
    }

    final data = response.data;
    final tokenHash =
        data is Map && data['token_hash'] is String
            ? (data['token_hash'] as String).trim()
            : '';
    if (tokenHash.isEmpty) {
      throw const PosBackendException('link_failed');
    }

    if (client.auth.currentUser != null) await signOut();
    try {
      await client.auth.verifyOTP(
        type: OtpType.magiclink,
        tokenHash: tokenHash,
      );
    } on AuthException catch (e) {
      throw PosBackendException('link_failed', e.message);
    }
    // لا تبقَ جلسة/بيانات لمستخدم آخر، ثم نسجّل صاحب هذه الجلسة (حساب Google)
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_googleOwnerKey, googleUserId ?? '');
    return _finish(await _loadMembership());
  }

  static const _googleOwnerKey = 'pos_google_owner_v1';

  /// معرّف مستخدم Google الحالي في التطبيق (null إذا لم يسجَّل بـ Google).
  static String? get googleUserId {
    try {
      final user = Supabase.instance.client.auth.currentUser;
      if (user == null || googleEmail == null) return null;
      return user.id;
    } catch (_) {
      return null;
    }
  }

  /// إذا كانت جلسة نقاط البيع مرتبطة بحساب Google وتغيّر الحساب أو خرج المستخدم:
  /// تُقفل الجلسة وتُمسح بيانات الحساب السابق من الواجهة والذاكرة والقاعدة المحلية.
  Future<void> reconcileGoogleAccount() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final owner = prefs.getString(_googleOwnerKey);
      if (owner == null) return;
      if (googleUserId != owner) await signOut();
    } catch (_) {}
  }

  StreamSubscription<AuthState>? _googleWatch;

  /// يراقب تغيّر حساب Google في التطبيق (خروج أو تبديل حساب).
  void watchGoogleAccount() {
    if (_googleWatch != null) return;
    try {
      _googleWatch = Supabase.instance.client.auth.onAuthStateChange.listen((_) {
        unawaited(reconcileGoogleAccount());
      });
    } catch (_) {}
  }

  Future<PosSession?> signInSellerWithCode(String raw) {
    final c = parseSellerCode(raw);
    if (c == null) throw const PosBackendException('bad_code');
    return signInSeller(c.loginCode, c.username, c.password);
  }

  Future<PosSession?> signInSeller(String loginCode, String username, String password) async {
    await client.auth.signInWithPassword(
      email: sellerEmail(username, loginCode),
      password: password,
    );
    final session = await _loadMembership();
    if (session == null || !session.isSeller) {
      await client.auth.signOut();
      throw const PosBackendException('not_a_seller');
    }
    return _finish(session);
  }

  Future<PosSession?> createShop(String name) async {
    final res = await client.rpc('create_shop', params: {'p_name': name});
    final session = PosSession.fromMembership(Map<String, dynamic>.from(res as Map));
    // نقطة البيع الأولى تُنشأ تلقائياً ليبيع الأدمن فوراً
    if (session != null) {
      try {
        await createPos(session.shopId, 'P1', 'الرئيسية');
      } catch (_) {}
    }
    return _finish(session);
  }

  Future<PosSession?> refreshMembership() async => _finish(await _loadMembership());

  Future<PosSession?> _finish(PosSession? session) async {
    if (session != null) {
      await PosSessionStore.instance.save(session);
      try {
        await PosRuntime.start();
      } catch (_) {}
    }
    return session;
  }

  Future<void> signOut() async {
    try {
      await client.auth.signOut();
    } catch (_) {}
    PosRuntime.stop();
    await PosSessionStore.instance.clear();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_authKey);
      await prefs.remove(_googleOwnerKey);
    } catch (_) {}
    // لا تبقى بيانات الحساب السابق (كاش، زبائن، رموز البائعين) على الجهاز.
    // أي مبيعات لم تُرسل بعد تُحفظ في ملف استرداد قبل المسح.
    await PosSellerCodes.clear();
    try {
      await (await PosStore.instance).clearAll();
    } catch (_) {}
  }

  Future<List<Map<String, dynamic>>> listPos() async {
    final rows = await client.from('pos_points').select('id, code, name, active').order('code');
    return List<Map<String, dynamic>>.from(rows);
  }

  Future<void> createPos(String shopId, String code, String name) async {
    await client.rpc('create_pos', params: {'p_shop': shopId, 'p_code': code, 'p_name': name});
  }

  Future<void> setPosActive(String shopId, String posId, bool active) async {
    await client.rpc('set_pos_active', params: {'p_shop': shopId, 'p_pos': posId, 'p_active': active});
  }

  Future<List<Map<String, dynamic>>> listMembers(String shopId) async {
    final rows = await client.rpc('list_members', params: {'p_shop': shopId});
    return List<Map<String, dynamic>>.from(rows as List);
  }

  Future<void> setMemberActive(String shopId, String userId, bool active) async {
    await client.rpc('set_member_active',
        params: {'p_shop': shopId, 'p_user': userId, 'p_active': active});
  }

  Future<String?> createSeller({
    required String shopId,
    required String posId,
    required String username,
    required String displayName,
    required String password,
  }) async {
    try {
      final res = await client.functions.invoke('create_seller', body: {
        'shop_id': shopId,
        'pos_id': posId,
        'username': username,
        'display_name': displayName,
        'password': password,
      });
      final data = res.data;
      return data is Map ? data['user_id'] as String? : null;
    } on FunctionException catch (e) {
      final details = e.details;
      final code = details is Map && details['error'] is String ? details['error'] as String : 'create_failed';
      throw PosBackendException(code);
    }
  }
}

extension PosBackendPassword on PosBackend {
  Future<void> resetSellerPassword(String shopId, String userId, String password) async {
    try {
      await client.functions.invoke('reset_seller_password',
          body: {'shop_id': shopId, 'user_id': userId, 'password': password});
    } on FunctionException catch (e) {
      final d = e.details;
      throw PosBackendException(d is Map && d['error'] is String ? d['error'] as String : 'update_failed');
    }
  }
}

/// رموز دخول البائعين محفوظة على جهاز الأدمن فقط (لا تُخزَّن كلمات المرور على الخادم).
class PosSellerCodes {
  const PosSellerCodes._();
  static const _key = 'pos_seller_codes_v1';

  static Future<Map<String, String>> all() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_key);
      if (raw == null) return {};
      return Map<String, String>.from(jsonDecode(raw) as Map);
    } catch (_) {
      return {};
    }
  }

  static Future<void> clear() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_key);
    } catch (_) {}
  }

  static Future<void> save(String userId, String code) async {
    final map = await all();
    map[userId] = code;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, jsonEncode(map));
  }
}

/// المستخدم الحالي في جلسة نقاط البيع (null إذا لم يسجّل الدخول).
class PosBackendUser {
  const PosBackendUser._();
  static String? get currentId {
    try {
      return PosBackend.instance.client.auth.currentUser?.id;
    } catch (_) {
      return null;
    }
  }
}
