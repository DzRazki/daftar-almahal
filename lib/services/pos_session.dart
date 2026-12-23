import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// دور المستخدم في وضع نقاط البيع المتعددة.
enum PosRole { admin, seller }

/// جلسة المستخدم في وضع نقاط البيع. تُحفظ محلياً ليعمل التطبيق دون إنترنت بعد أول دخول.
class PosSession {
  final PosRole role;
  final String shopId;
  final String shopName;
  final String loginCode;
  final String? posId;
  final String? posCode;
  final String? posName;
  final String? displayName;
  final String? userId;

  const PosSession({
    required this.role,
    required this.shopId,
    required this.shopName,
    required this.loginCode,
    this.posId,
    this.posCode,
    this.posName,
    this.displayName,
    this.userId,
  });

  bool get isAdmin => role == PosRole.admin;
  bool get isSeller => role == PosRole.seller;

  /// يبني الجلسة من نتيجة الدالة `my_membership` في الخادم. null إذا لم تكن الجلسة صالحة.
  static PosSession? fromMembership(Map<String, dynamic>? m) {
    if (m == null) return null;
    if (m['active'] == false) return null;
    final role = switch (m['role']) {
      'admin' => PosRole.admin,
      'seller' => PosRole.seller,
      _ => null,
    };
    if (role == null) return null;
    final shopId = m['shop_id'];
    if (shopId is! String) return null;
    return PosSession(
      role: role,
      shopId: shopId,
      shopName: (m['shop_name'] ?? '') as String,
      loginCode: (m['login_code'] ?? '') as String,
      posId: m['pos_id'] as String?,
      posCode: m['pos_code'] as String?,
      posName: m['pos_name'] as String?,
      displayName: m['display_name'] as String?,
      userId: m['user_id'] as String?,
    );
  }

  Map<String, dynamic> toJson() => {
        'role': role.name,
        'shop_id': shopId,
        'shop_name': shopName,
        'login_code': loginCode,
        'pos_id': posId,
        'pos_code': posCode,
        'pos_name': posName,
        'display_name': displayName,
        'user_id': userId,
      };

  static PosSession? fromJson(Map<String, dynamic> j) => PosSession.fromMembership({
        ...j,
        'active': true,
      });
}

/// يخزّن الجلسة الحالية. القيمة null تعني الوضع المستقل (السلوك القديم دون أي قيود).
class PosSessionStore {
  PosSessionStore._();
  static final PosSessionStore instance = PosSessionStore._();

  static const _key = 'pos_session_v1';

  final ValueNotifier<PosSession?> session = ValueNotifier<PosSession?>(null);

  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_key);
      if (raw == null) return;
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) session.value = PosSession.fromJson(decoded);
    } catch (_) {
      session.value = null;
    }
  }

  Future<void> save(PosSession value) async {
    session.value = value;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_key, jsonEncode(value.toJson()));
    } catch (_) {}
  }

  Future<void> clear() async {
    session.value = null;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_key);
    } catch (_) {}
  }
}

/// مصفوفة الصلاحيات. القيمة null (لا جلسة) = الوضع المستقل: كل شيء مسموح كما كان.
class PosAccess {
  const PosAccess._();

  static bool canManageSuppliers(PosSession? s) => s == null || s.isAdmin;
  static bool canManageExpenses(PosSession? s) => s == null || s.isAdmin;
  static bool canViewReports(PosSession? s) => s == null || s.isAdmin;
  static bool canManageInventory(PosSession? s) => s == null || s.isAdmin;
  static bool canViewPurchasePrices(PosSession? s) => s == null || s.isAdmin;
  static bool canChangePrices(PosSession? s) => s == null || s.isAdmin;
  static bool canGiveDiscount(PosSession? s) => s == null || s.isAdmin;
  static bool canUseBackupAndImport(PosSession? s) => s == null || s.isAdmin;
  static bool canManagePosAndSellers(PosSession? s) => s != null && s.isAdmin;
  static bool canSell(PosSession? s) => true;
  static bool canManageCustomers(PosSession? s) => true;
}
