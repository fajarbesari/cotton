import 'package:crypnote/core/utils/codecrypt.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('CodecryptHelper.generate', () {
    test('happy path: returns value in expected range (100..1098)', () {
      final value = CodecryptHelper.generate(10);
      expect(value, greaterThanOrEqualTo(100));
      expect(value, lessThanOrEqualTo(1098));
    });

    test('edge case: length argument does not break generation', () {
      expect(CodecryptHelper.generate(0), inInclusiveRange(100, 1098));
      expect(CodecryptHelper.generate(-1), inInclusiveRange(100, 1098));
      expect(CodecryptHelper.generate(9999), inInclusiveRange(100, 1098));
    });

    test('regression: generates integer values across multiple calls', () {
      final values = List.generate(50, (_) => CodecryptHelper.generate(5));
      expect(values, everyElement(isA<int>()));
      expect(values, everyElement(inInclusiveRange(100, 1098)));
    });
  });
}
