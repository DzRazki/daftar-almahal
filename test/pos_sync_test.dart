import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:daftar_almahal/services/pos_cart.dart';
import 'package:daftar_almahal/services/pos_session.dart';
import 'package:daftar_almahal/services/pos_store.dart';
import 'package:daftar_almahal/services/pos_sync.dart';
import 'package:daftar_almahal/services/pos_uuid.dart';

/// خادم مزيّف يحاكي سلوك الخادم الحقيقي: idempotent حسب command، ويمكن فصله عن الإنترنت.
class FakeRemote implements PosRemote {
  bool offline = false;
  bool processThenFailOnce = false;
  bool strictStockShortage = false;
  String? rejectMessage;
  final Set<String> processed = {};
  final List<Map<String, Object?>> sales = [];
  final List<Map<String, Object?>> payments = [];
  final List<Map<String, Object?>> customersInserted = [];
  List<Map<String, Object?>> products = [];
  List<Map<String, Object?>> customers = [];
  int callCount = 0;

  @override
  Future<dynamic> rpc(String fn, Map<String, Object?> params) async {
    callCount++;
    if (offline) throw const PosTransientException('offline');
    if (rejectMessage != null) throw PosRejectedException(rejectMessage!);
    final command = params['p_command'] as String;
    final duplicate = processed.contains(command);
    if (!duplicate) {
      processed.add(command);
      if (fn == 'create_sale') {
        if (strictStockShortage && params['p_allow_shortfall'] == false) {
          processed.remove(command);
          throw const PosRejectedException('insufficient_stock: صنف');
        }
        sales.add(params);
      } else if (fn == 'record_payment') {
        payments.add(params);
      }
    }
    if (processThenFailOnce) {
      processThenFailOnce = false;
      throw const PosTransientException('connection lost after processing');
    }
    if (fn == 'create_sale') {
      return {'sale_no': 'P1-${sales.length.toString().padLeft(6, '0')}', 'shortfall': 0, 'duplicate': duplicate};
    }
    if (fn == 'shop_totals') return {'products': 0};
    return {'duplicate': duplicate};
  }

  @override
  Future<void> insertCustomer(Map<String, Object?> row) async {
    if (offline) throw const PosTransientException('offline');
    customersInserted.add(row);
  }

  @override
  Future<List<Map<String, Object?>>> fetchProducts() async {
    if (offline) throw const PosTransientException('offline');
    return products;
  }

  @override
  Future<List<Map<String, Object?>>> fetchCustomers() async {
    if (offline) throw const PosTransientException('offline');
    return customers;
  }

  @override
  Future<List<Map<String, Object?>>> fetchSales({int limit = 200}) async {
    if (offline) throw const PosTransientException('offline');
    return [];
  }
}

PosSession _seller() => PosSession.fromMembership({
      'shop_id': 'shop-1',
      'shop_name': 'محل',
      'login_code': 'ab12cd',
      'role': 'seller',
      'pos_id': 'pos-1',
      'pos_code': 'P1',
      'pos_name': 'نقطة 1',
      'display_name': 'علي',
      'active': true,
    })!;

Map<String, Object?> _product(String id, double stock, {double minOffline = 0, double price = 100}) => {
      'id': id,
      'name': 'صنف $id',
      'barcode': 'bc-$id',
      'sale_price': price,
      'stock_qty': stock,
      'min_offline_stock': minOffline,
      'active': true,
    };

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  late PosStore store;
  late FakeRemote remote;
  late PosSync sync;

  setUp(() async {
    store = await PosStore.openAt(inMemoryDatabasePath);
    remote = FakeRemote();
    sync = PosSync(store, remote);
    await store.replaceCatalog([_product('a', 10, minOffline: 2), _product('b', 3)]);
  });

  tearDown(() => store.close());

  PosCart cartOf(String id, double qty, {double price = 100}) =>
      PosCart()..add(id, 'صنف $id', price, qty: qty);

  test('online sale is sent directly and recorded with the server number', () async {
    final out = await sync.checkout(session: _seller(), cart: cartOf('a', 2));
    expect(out.queued, isFalse);
    expect(out.saleNo, 'P1-000001');
    expect(remote.sales, hasLength(1));
    expect((await store.productById('a'))!['stock_qty'], 8.0);
    final sales = await store.listSales();
    expect(sales.single['synced'], 1);
    expect(sales.single['sale_no'], 'P1-000001');
  });

  test('live sale is strict, queued sale allows the shortfall', () async {
    await sync.checkout(session: _seller(), cart: cartOf('a', 1));
    expect(remote.sales.single['p_allow_shortfall'], false);
    remote.offline = true;
    await sync.checkout(session: _seller(), cart: cartOf('b', 1));
    remote.offline = false;
    await sync.flush();
    expect(remote.sales.last['p_allow_shortfall'], true);
  });

  test('server refuses a live sale when stock ran out: nothing is saved locally', () async {
    remote.strictStockShortage = true;
    await expectLater(
      sync.checkout(session: _seller(), cart: cartOf('a', 1)),
      throwsA(isA<PosRejectedException>()),
    );
    expect(await store.listSales(), isEmpty);
    expect(await store.pendingCount(), 0);
    expect((await store.productById('a'))!['stock_qty'], 10.0);
  });

  test('items sent to the server carry no price (server decides)', () async {
    await sync.checkout(session: _seller(), cart: cartOf('a', 1, price: 1));
    final items = remote.sales.single['p_items'] as List;
    expect((items.single as Map).keys, unorderedEquals(['product_id', 'qty']));
  });

  test('offline sale is queued when stock is enough, then synced once', () async {
    remote.offline = true;
    final out = await sync.checkout(session: _seller(), cart: cartOf('a', 3));
    expect(out.queued, isTrue);
    expect(sync.pending.value, 1);
    expect((await store.listSales()).single['synced'], 0);
    expect((await store.productById('a'))!['stock_qty'], 7.0);

    remote.offline = false;
    expect(await sync.flush(), isTrue);
    expect(remote.sales, hasLength(1));
    expect(await store.pendingCount(), 0);
    expect((await store.listSales()).single['synced'], 1);

    await sync.flush();
    expect(remote.sales, hasLength(1));
  });

  test('offline sale of a low-stock item is blocked and nothing is saved', () async {
    remote.offline = true;
    // a: stock 10, min_offline 2 -> selling 9 would leave 1 < 2
    await expectLater(
      sync.checkout(session: _seller(), cart: cartOf('a', 9)),
      throwsA(isA<PosOfflineBlockedException>()),
    );
    expect(await store.pendingCount(), 0);
    expect(await store.listSales(), isEmpty);
    expect((await store.productById('a'))!['stock_qty'], 10.0);
  });

  test('offline sales lower the cached stock, so later offline sales are blocked', () async {
    remote.offline = true;
    await sync.checkout(session: _seller(), cart: cartOf('b', 2)); // 3 -> 1
    await expectLater(
      sync.checkout(session: _seller(), cart: cartOf('b', 2)),
      throwsA(isA<PosOfflineBlockedException>()),
    );
    expect(remote.sales, isEmpty);
    expect(await store.pendingCount(), 1);
  });

  test('connection lost after the server processed the sale: resend does not duplicate', () async {
    remote.processThenFailOnce = true; // server saved it, the reply never arrived
    final out = await sync.checkout(session: _seller(), cart: cartOf('b', 1));
    expect(out.queued, isTrue);
    expect(remote.sales, hasLength(1));
    expect(await sync.flush(), isTrue); // same command id sent again
    expect(remote.sales, hasLength(1));
    expect((await store.listSales()).single['synced'], 1);
  });

  test('flush keeps order, stops at a transient failure and resumes later', () async {
    remote.offline = true;
    await sync.checkout(session: _seller(), cart: cartOf('b', 1));
    await sync.checkout(session: _seller(), cart: cartOf('a', 1));
    expect(sync.pending.value, 2);
    expect(await sync.flush(), isFalse);
    remote.offline = false;
    expect(await sync.flush(), isTrue);
    expect(remote.sales, hasLength(2));
    expect(((remote.sales[0]['p_items'] as List).single as Map)['product_id'], 'b');
  });

  test('a server rejection marks the command and the sale as failed without blocking others', () async {
    remote.offline = true;
    await sync.checkout(session: _seller(), cart: cartOf('b', 1));
    remote.offline = false;
    remote.rejectMessage = 'pos not found or inactive';
    expect(await sync.flush(), isTrue);
    expect(await store.failedCommands(), hasLength(1));
    final sale = (await store.listSales()).single;
    expect(sale['failed'], 1);
    expect(sale['note'], 'pos not found or inactive');
    expect(await store.pendingCount(), 0);
  });

  test('pull replaces the catalog only when the outbox is empty', () async {
    remote.products = [_product('z', 5)];
    remote.offline = true;
    await sync.checkout(session: _seller(), cart: cartOf('b', 1));
    remote.offline = false;
    expect(await sync.pull(), isFalse);
    expect(await store.productById('z'), isNull);
    expect(await sync.flush(), isTrue);
    expect(await sync.pull(), isTrue);
    expect(await store.productById('z'), isNotNull);
    expect(await store.productById('a'), isNull);
  });

  test('credit sale needs a customer and raises the cached balance', () async {
    await store.replaceCustomers([
      {'id': 'c1', 'name': 'زبون', 'phone': '', 'balance': 50.0}
    ]);
    expect(() => sync.checkout(session: _seller(), cart: cartOf('a', 1), paid: 10),
        throwsArgumentError);
    await sync.checkout(session: _seller(), cart: cartOf('a', 1), paid: 40, customerId: 'c1');
    expect((await store.customerById('c1'))!['balance'], 110.0);
    expect(remote.sales.single['p_customer'], 'c1');
  });

  test('payments work offline, are queued, and cannot exceed the debt', () async {
    await store.replaceCustomers([
      {'id': 'c1', 'name': 'زبون', 'phone': '', 'balance': 50.0}
    ]);
    remote.offline = true;
    expect(await sync.recordPayment(session: _seller(), customerId: 'c1', amount: 20), isFalse);
    expect((await store.customerById('c1'))!['balance'], 30.0);
    expect(() => sync.recordPayment(session: _seller(), customerId: 'c1', amount: 99),
        throwsArgumentError);
    remote.offline = false;
    await sync.flush();
    expect(remote.payments, hasLength(1));
  });

  test('a customer created offline stays pending until the server accepts it', () async {
    remote.offline = true;
    final id = await sync.createCustomer(session: _seller(), userId: 'u1', name: 'جديد', phone: '055');
    expect((await store.customerById(id))!['pending'], 1);
    remote.offline = false;
    await sync.flush();
    expect(remote.customersInserted.single['id'], id);
    expect((await store.customerById(id))!['pending'], 0);
  });

  group('PosCart', () {
    test('totals and merge of the same product', () {
      final cart = PosCart()
        ..add('a', 'A', 10.5, qty: 2)
        ..add('a', 'A', 10.5)
        ..add('b', 'B', 4);
      expect(cart.lines, hasLength(2));
      expect(cart.total, 35.5);
      cart.setQty('a', 0);
      expect(cart.total, 4);
    });

    test('offline rule', () {
      final cart = PosCart()..add('a', 'A', 1, qty: 3);
      expect(offlineBlockReason(cart, (_) => (stock: 5.0, minOffline: 2.0)), isNull);
      expect(offlineBlockReason(cart, (_) => (stock: 4.0, minOffline: 2.0)), isNotNull);
      expect(offlineBlockReason(cart, (_) => null), isNotNull);
    });
  });

  test('newUuid has the v4 shape and is unique', () {
    final a = newUuid();
    expect(RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$').hasMatch(a), isTrue);
    expect(newUuid(), isNot(a));
  });
}
