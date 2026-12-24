import 'package:flutter_test/flutter_test.dart';
import 'package:daftar_almahal/services/pos_backend.dart';

void main() {
  test('seller code round trip', () {
    final code = buildSellerCode('a1b2c3', 'sab12c', 'k7m2q9xz4p');
    final p = parseSellerCode('  $code \n')!;
    expect(p.loginCode, 'a1b2c3');
    expect(p.username, 'sab12c');
    expect(p.password, 'k7m2q9xz4p');
  });

  test('bad codes are rejected', () {
    expect(parseSellerCode(''), isNull);
    expect(parseSellerCode('a-b'), isNull);
    expect(parseSellerCode('a--c'), isNull);
    expect(parseSellerCode('a-b-c-d'), isNull);
  });

  test('random parts have no separator and the right length', () {
    for (var i = 0; i < 50; i++) {
      final s = randomCodePart(10);
      expect(s.length, 10);
      expect(s.contains('-'), isFalse);
    }
  });
}
