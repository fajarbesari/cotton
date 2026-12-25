import 'dart:math';

import 'package:cotton/core/services/key_envelope_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('KeyEnvelopeService', () {
    test('wrap/unwrap AMK round-trip with password-derived KEK', () async {
      final svc = KeyEnvelopeService(random: Random(1));
      final amk = svc.generateAmk();
      expect(amk.length, 32);

      final salt = svc.generateSaltB64();
      final params = svc.defaultKdfParams();
      final kek = await svc.deriveKek(password: 'correct horse battery staple', saltB64: salt, kdfParams: params);
      final wrapped = await svc.wrapAmk(amkBytes: amk, kek: kek);

      final kek2 = await svc.deriveKek(password: 'correct horse battery staple', saltB64: salt, kdfParams: params);
      final unwrapped = await svc.unwrapAmk(wrapped: wrapped, kek: kek2);
      expect(unwrapped, amk);
    });

    test('unwrap AMK fails with wrong password', () async {
      final svc = KeyEnvelopeService(random: Random(2));
      final amk = svc.generateAmk();
      final salt = svc.generateSaltB64();
      final params = svc.defaultKdfParams();
      final kek = await svc.deriveKek(password: 'password-A', saltB64: salt, kdfParams: params);
      final wrapped = await svc.wrapAmk(amkBytes: amk, kek: kek);

      final wrongKek = await svc.deriveKek(password: 'password-B', saltB64: salt, kdfParams: params);
      await expectLater(
        () => svc.unwrapAmk(wrapped: wrapped, kek: wrongKek),
        throwsA(anything),
      );
    });

    test('wrap/unwrap DEK round-trip with AMK', () async {
      final svc = KeyEnvelopeService(random: Random(3));
      final amk = svc.generateAmk();
      final dek = List<int>.generate(32, (i) => i);

      final wrapped = await svc.wrapDek(dekBytes: dek, amkBytes: amk);
      final unwrapped = await svc.unwrapDek(wrapped: wrapped, amkBytes: amk);
      expect(unwrapped, dek);
    });

    test('unwrap DEK fails with wrong AMK', () async {
      final svc = KeyEnvelopeService(random: Random(4));
      final amk = svc.generateAmk();
      final otherAmk = svc.generateAmk();
      final dek = [1, 2, 3, 4, 5];

      final wrapped = await svc.wrapDek(dekBytes: dek, amkBytes: amk);
      await expectLater(
        () => svc.unwrapDek(wrapped: wrapped, amkBytes: otherAmk),
        throwsA(anything),
      );
    });
  });
}
