import 'dart:convert';

import 'package:cryptography/cryptography.dart';

class Tokenize {
  static final Argon2id _algorithm = Cryptography.instance.argon2id(
    memory: 19,
    parallelism: 1,
    iterations: 2,
    hashLength: 20,
  );

  /// Deterministically derives a hex token from [password].
  /// Note: changing this algorithm/nonce strategy invalidates existing stored hashes.
  static Future<String> generate(String password) async {
    if (password.isEmpty) {
      throw ArgumentError('password must not be empty');
    }

    final nonce = _nonceFromPassword(password);

    final secretKey = await _algorithm.deriveKeyFromPassword(
      password: password,
      nonce: nonce,
    );

    final bytes = await secretKey.extractBytes();
    return bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  }

  static List<int> _nonceFromPassword(String password) {
    final bytes = utf8.encode(password);
    // Deterministic 16-byte nonce derived from password bytes.
    return List<int>.generate(16, (i) => bytes[i % bytes.length] ^ (i * 31));
  }
}
