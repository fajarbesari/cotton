import 'package:crypnote/core/utils/tokenize.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Tokenize.generate', () {
    test('happy path: generates deterministic token for same input', () async {
      final a = await Tokenize.generate('mypin123');
      final b = await Tokenize.generate('mypin123');
      expect(a, equals(b));
      expect(a, isNotEmpty);
    });

    test('negative path: different inputs produce different tokens', () async {
      final a = await Tokenize.generate('pin-a');
      final b = await Tokenize.generate('pin-b');
      expect(a, isNot(equals(b)));
    });

    test('edge case: empty string input still produces token', () async {
      final token = await Tokenize.generate('');
      expect(token, isNotEmpty);
    });

    test('regression: output contains only hex characters', () async {
      final token = await Tokenize.generate('secret');
      expect(RegExp(r'^[0-9a-f]+$').hasMatch(token), isTrue);
    });
  });
}
