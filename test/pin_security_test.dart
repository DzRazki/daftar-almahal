import 'package:flutter_test/flutter_test.dart';
import 'package:daftar_almahal/security/pin_security.dart';
import 'package:crypto/crypto.dart';
import 'dart:convert';

void main() {
  group('PinSecurity', () {
    test('creates salted hashes and verifies the matching PIN only', () {
      final first = PinSecurity.createHash('2580');
      final second = PinSecurity.createHash('2580');
      expect(first, isNot(second));
      expect(PinSecurity.verify('2580', first), isTrue);
      expect(PinSecurity.verify('0000', first), isFalse);
      expect(PinSecurity.needsUpgrade(first), isFalse);
    });

    test('accepts legacy hashes for seamless migration', () {
      final legacy = sha256.convert(utf8.encode('2580')).toString();
      expect(PinSecurity.verify('2580', legacy), isTrue);
      expect(PinSecurity.verify('0000', legacy), isFalse);
      expect(PinSecurity.needsUpgrade(legacy), isTrue);
    });
  });
}
