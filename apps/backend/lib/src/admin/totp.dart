import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

/// Minimal RFC4648 base32 (no padding) for TOTP secrets.
class Base32 {
  static const _alphabet = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ234567';

  static String encode(List<int> bytes) {
    if (bytes.isEmpty) return '';
    final out = StringBuffer();
    var buffer = 0;
    var bitsLeft = 0;
    for (final b in bytes) {
      buffer = (buffer << 8) | (b & 0xff);
      bitsLeft += 8;
      while (bitsLeft >= 5) {
        final index = (buffer >> (bitsLeft - 5)) & 0x1f;
        bitsLeft -= 5;
        out.write(_alphabet[index]);
      }
    }
    if (bitsLeft > 0) {
      final index = (buffer << (5 - bitsLeft)) & 0x1f;
      out.write(_alphabet[index]);
    }
    return out.toString();
  }

  static Uint8List decode(String input) {
    final cleaned = input
        .toUpperCase()
        .replaceAll('=', '')
        .replaceAll(' ', '')
        .replaceAll('-', '');
    if (cleaned.isEmpty) return Uint8List(0);
    final out = BytesBuilder();
    var buffer = 0;
    var bitsLeft = 0;
    for (var i = 0; i < cleaned.length; i++) {
      final ch = cleaned[i];
      final val = _alphabet.indexOf(ch);
      if (val < 0) {
        throw const FormatException('Invalid base32 character');
      }
      buffer = (buffer << 5) | val;
      bitsLeft += 5;
      if (bitsLeft >= 8) {
        bitsLeft -= 8;
        out.addByte((buffer >> bitsLeft) & 0xff);
      }
    }
    return out.toBytes();
  }
}

/// RFC6238 TOTP (HMAC-SHA1, 30s, 6 digits).
class Totp {
  static const int digits = 6;
  static const int periodSeconds = 30;

  static String generateSecret({int bytes = 20}) {
    final rng = Random.secure();
    return Base32.encode(List<int>.generate(bytes, (_) => rng.nextInt(256)));
  }

  static String otpauthUri({
    required String secretBase32,
    required String account,
    required String issuer,
  }) {
    final encIssuer = Uri.encodeQueryComponent(issuer);
    final encAccount = Uri.encodeQueryComponent(account);
    final encSecret = Uri.encodeQueryComponent(secretBase32);
    // Label format: issuer:account (common convention)
    return 'otpauth://totp/$encIssuer:$encAccount'
        '?secret=$encSecret&issuer=$encIssuer&algorithm=SHA1&digits=$digits&period=$periodSeconds';
  }

  /// Verifies [code] against [secretBase32] at [time], allowing +/- [window] steps.
  static bool verify(
    String secretBase32,
    String code, {
    DateTime? time,
    int window = 1,
  }) {
    return verifyStep(secretBase32, code, time: time, window: window) != null;
  }

  /// Like [verify], but returns the matched counter step (or null).
  ///
  /// This enables replay protection (reject a step that was already used).
  static int? verifyStep(
    String secretBase32,
    String code, {
    DateTime? time,
    int window = 1,
  }) {
    final normalized = code.trim().replaceAll(' ', '');
    if (!RegExp(r'^\d{6}$').hasMatch(normalized)) return null;
    final now = (time ?? DateTime.now().toUtc());
    final counter = now.millisecondsSinceEpoch ~/ 1000 ~/ periodSeconds;
    for (var offset = -window; offset <= window; offset++) {
      final step = counter + offset;
      final expected = _codeForCounter(secretBase32, step);
      if (_constantTimeEquals(expected, normalized)) return step;
    }
    return null;
  }

  /// Current counter step for [time] (UTC now by default).
  static int stepAt({DateTime? time}) {
    final now = (time ?? DateTime.now().toUtc());
    return now.millisecondsSinceEpoch ~/ 1000 ~/ periodSeconds;
  }

  /// Returns the current code for [secretBase32] at [time]. Useful for tests/clients.
  static String codeAt(String secretBase32, {DateTime? time}) {
    final now = (time ?? DateTime.now().toUtc());
    final counter = now.millisecondsSinceEpoch ~/ 1000 ~/ periodSeconds;
    return _codeForCounter(secretBase32, counter);
  }

  static String _codeForCounter(String secretBase32, int counter) {
    final key = Base32.decode(secretBase32);
    final msg = _int64Be(counter);
    final hmac = Hmac(sha1, key);
    final digest = hmac.convert(msg).bytes;
    final offset = digest.last & 0x0f;
    final binary = ((digest[offset] & 0x7f) << 24) |
        ((digest[offset + 1] & 0xff) << 16) |
        ((digest[offset + 2] & 0xff) << 8) |
        (digest[offset + 3] & 0xff);
    final otp = binary % 1000000;
    return otp.toString().padLeft(digits, '0');
  }

  static List<int> _int64Be(int value) {
    final out = List<int>.filled(8, 0);
    var v = value;
    for (var i = 7; i >= 0; i--) {
      out[i] = v & 0xff;
      v = v >> 8;
    }
    return out;
  }

  static bool _constantTimeEquals(String a, String b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
    }
    return diff == 0;
  }
}
