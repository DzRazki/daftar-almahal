import 'package:flutter_test/flutter_test.dart';
import 'package:daftar_almahal/utils/format.dart';

void main() {
  group('parseAmount', () {
    test('accepts positive decimal with comma separator', () {
      expect(parseAmount('125,50'), 125.5);
    });
    test('accepts positive whole amount with spaces', () {
      expect(parseAmount('1 250'), 1250);
    });
    test('rejects zero, negative and invalid values', () {
      expect(parseAmount('0'), isNull);
      expect(parseAmount('-12'), isNull);
      expect(parseAmount('abc'), isNull);
    });
  });
}
