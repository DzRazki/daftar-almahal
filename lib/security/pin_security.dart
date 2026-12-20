import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';

/// Local PIN hashing with a per-PIN random salt.
/// Legacy unsalted SHA-256 hashes remain verifiable and are upgraded on login.
class PinSecurity {
  static String createHash(String pin) {
    final random = Random.secure();
    final saltBytes = List<int>.generate(16, (_) => random.nextInt(256));
    final salt = base64Url.encode(saltBytes).replaceAll('=', '');
    final digest = sha256.convert(utf8.encode('$salt:$pin')).toString();
    return 'v2:$salt:$digest';
  }

  static bool verify(String pin, String stored) {
    if (stored.startsWith('v2:')) {
      final parts = stored.split(':');
      if (parts.length != 3) return false;
      final digest = sha256.convert(utf8.encode('${parts[1]}:$pin')).toString();
      return _constantTimeEquals(digest, parts[2]);
    }
    final legacy = sha256.convert(utf8.encode(pin)).toString();
    return _constantTimeEquals(legacy, stored);
  }

  static bool needsUpgrade(String stored) => !stored.startsWith('v2:');

  static bool _constantTimeEquals(String a, String b) {
    if (a.length != b.length) return false;
    var difference = 0;
    for (var i = 0; i < a.length; i++) {
      difference |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
    }
    return difference == 0;
  }
}
