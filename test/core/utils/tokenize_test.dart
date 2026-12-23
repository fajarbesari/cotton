import 'dart:convert';

import 'package:cryptography/cryptography.dart';
import 'package:crypnote/core/utils/tokenize.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Tokenize', () {
    test('generate (legacy-mid) is deterministic for same input', () async {
      final a = await Tokenize.generate('mypin123');
      final b = await Tokenize.generate('mypin123');
      expect(a, equals(b));
      expect(a, isNotEmpty);
    });

    test('generate (legacy-mid) differs for different inputs', () async {
      final a = await Tokenize.generate('pin-a');
      final b = await Tokenize.generate('pin-b');
      expect(a, isNot(equals(b)));
    });

    test('generate throws for empty password', () async {
      await expectLater(() => Tokenize.generate(''), throwsA(isA<ArgumentError>()));
    });

    test('legacy-mid output contains only hex characters', () async {
      final token = await Tokenize.generate('secret');
      expect(RegExp(r'^[0-9a-f]+$').hasMatch(token), isTrue);
    });

    test('create() produces v2 hash with random salt and verify() succeeds', () async {
      final h1 = await Tokenize.create('password123');
      final h2 = await Tokenize.create('password123');

      expect(Tokenize.isV2(h1.encoded), isTrue);
      expect(Tokenize.isV2(h2.encoded), isTrue);
      expect(h1.encoded, isNot(equals(h2.encoded))); // random salt

      expect(await Tokenize.verify('password123', encoded: h1.encoded), isTrue);
      expect(await Tokenize.verify('password123', encoded: h2.encoded), isTrue);
      expect(await Tokenize.verify('wrongpass', encoded: h1.encoded), isFalse);
    });

    test('verify() supports legacy-mid hashes', () async {
      final legacyMid = await Tokenize.generate('password123');
      expect(Tokenize.isV2(legacyMid), isFalse);
      expect(await Tokenize.verify('password123', encoded: legacyMid), isTrue);
      expect(await Tokenize.verify('wrong', encoded: legacyMid), isFalse);
    });

    test('verify() supports legacy-old payload-based hashes', () async {
      // Reproduce original scheme: derive from jsonEncode(login) with fixed nonce.
      // We use Tokenize.verify legacyPayloads path by constructing an old-format hash manually.
      // Easiest: create the expected old hash via internal-compatible check by using a known vector approach.
      // Instead, simulate by generating via legacy-old logic through a local copy.
      const payload = '{"id":null,"username":"alice01","password":"password123"}';
      final old = await _legacyOld(payload);
      expect(await Tokenize.verify('password123', encoded: old, legacyPayloads: [payload]), isTrue);
      expect(await Tokenize.verify('password123', encoded: old, legacyPayloads: ['wrong']), isFalse);
    });
  });
}

Future<String> _legacyOld(String loginPayload) async {
  // Mirror original implementation for test vector.
  // Original used Cryptography.instance.argon2id(memory:19,parallelism:1,iterations:2,hashLength:20)
  // with fixed nonce [64,67,70,73,76,79,82,85,88,91] and password=loginPayload.
  // We can't access private algorithm here; compute via package directly.
  final algorithm = Cryptography.instance.argon2id(
    memory: 19,
    parallelism: 1,
    iterations: 2,
    hashLength: 20,
  );
  final nonce = List<int>.generate(10, (a) => a * 3 + 64);
  final secretKey = await algorithm.deriveKeyFromPassword(password: loginPayload, nonce: nonce);
  final bytes = await secretKey.extractBytes();
  return bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
}

