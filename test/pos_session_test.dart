import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:daftar_almahal/services/pos_backend.dart';
import 'package:daftar_almahal/services/pos_session.dart';

Map<String, dynamic> _membership({String role = 'seller', bool active = true}) => {
      'shop_id': 'shop-1',
      'shop_name': 'محل',
      'login_code': 'ab12cd',
      'role': role,
      'pos_id': role == 'seller' ? 'pos-1' : null,
      'pos_code': role == 'seller' ? 'P1' : null,
      'pos_name': role == 'seller' ? 'نقطة 1' : null,
      'display_name': 'علي',
      'active': active,
    };

void main() {
  group('PosSession.fromMembership', () {
    test('null / unknown role / suspended member give no session', () {
      expect(PosSession.fromMembership(null), isNull);
      expect(PosSession.fromMembership(_membership(role: 'boss')), isNull);
      expect(PosSession.fromMembership(_membership(active: false)), isNull);
    });

    test('seller keeps its POS', () {
      final s = PosSession.fromMembership(_membership())!;
      expect(s.isSeller, isTrue);
      expect(s.posCode, 'P1');
      expect(s.shopName, 'محل');
    });

    test('json round trip', () {
      final s = PosSession.fromMembership(_membership())!;
      final back = PosSession.fromJson(s.toJson())!;
      expect(back.role, PosRole.seller);
      expect(back.posId, 'pos-1');
      expect(back.loginCode, 'ab12cd');
    });
  });

  group('PosAccess matrix', () {
    final admin = PosSession.fromMembership(_membership(role: 'admin'))!;
    final seller = PosSession.fromMembership(_membership())!;

    test('standalone mode (no session) keeps everything allowed except POS admin', () {
      expect(PosAccess.canManageSuppliers(null), isTrue);
      expect(PosAccess.canManageExpenses(null), isTrue);
      expect(PosAccess.canViewReports(null), isTrue);
      expect(PosAccess.canManageInventory(null), isTrue);
      expect(PosAccess.canUseBackupAndImport(null), isTrue);
      expect(PosAccess.canManagePosAndSellers(null), isFalse);
    });

    test('admin can do everything', () {
      expect(PosAccess.canManageSuppliers(admin), isTrue);
      expect(PosAccess.canViewPurchasePrices(admin), isTrue);
      expect(PosAccess.canChangePrices(admin), isTrue);
      expect(PosAccess.canGiveDiscount(admin), isTrue);
      expect(PosAccess.canManagePosAndSellers(admin), isTrue);
    });

    test('seller cannot touch suppliers, expenses, reports, stock, prices, discounts, POS admin', () {
      expect(PosAccess.canManageSuppliers(seller), isFalse);
      expect(PosAccess.canManageExpenses(seller), isFalse);
      expect(PosAccess.canViewReports(seller), isFalse);
      expect(PosAccess.canManageInventory(seller), isFalse);
      expect(PosAccess.canViewPurchasePrices(seller), isFalse);
      expect(PosAccess.canChangePrices(seller), isFalse);
      expect(PosAccess.canGiveDiscount(seller), isFalse);
      expect(PosAccess.canUseBackupAndImport(seller), isFalse);
      expect(PosAccess.canManagePosAndSellers(seller), isFalse);
    });

    test('seller can sell and manage customers', () {
      expect(PosAccess.canSell(seller), isTrue);
      expect(PosAccess.canManageCustomers(seller), isTrue);
    });
  });

  group('PosSessionStore (offline session)', () {
    test('saved session is restored after restart', () async {
      SharedPreferences.setMockInitialValues({});
      final store = PosSessionStore.instance;
      await store.clear();
      await store.save(PosSession.fromMembership(_membership())!);
      store.session.value = null; // simulate a fresh launch
      await store.load();
      expect(store.session.value?.isSeller, isTrue);
      expect(store.session.value?.posCode, 'P1');
      await store.clear();
      expect(store.session.value, isNull);
      await store.load();
      expect(store.session.value, isNull);
    });
  });

  test('seller email is built from username and shop code', () {
    expect(sellerEmail(' Ali ', 'AB12CD'), 'ali.ab12cd@sellers.matjari.invalid');
  });
}
