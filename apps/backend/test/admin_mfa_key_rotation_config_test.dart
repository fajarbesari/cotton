import 'package:cotton_backend/src/config.dart';
import 'package:test/test.dart';

void main() {
  group('Admin MFA encryption key config', () {
    const current = 'MDEyMzQ1Njc4OWFiY2RlZjAxMjM0NTY3ODlhYmNkZWY=';
    const prev1 = 'QUJDREVGR0hJSktMTU5PUFFSU1RVVldYWVphYmNkZWY=';
    const prev2 = 'Z2dnZ2dnZ2dnZ2dnZ2dnZ2dnZ2dnZ2dnZ2dnZ2dnZ2c=';

    test('accepts current key only', () {
      final cfg = AppConfig.fromEnv({
        'ADMIN_MFA_ENCRYPTION_KEY': current,
      });
      expect(cfg.adminMfaEncryptionKey, isNotNull);
      expect(cfg.adminMfaEncryptionKey!.length, 32);
      expect(cfg.adminMfaEncryptionPreviousKeys, isEmpty);
    });

    test('accepts current + single previous key', () {
      final cfg = AppConfig.fromEnv({
        'ADMIN_MFA_ENCRYPTION_KEY': current,
        'ADMIN_MFA_ENCRYPTION_KEY_PREVIOUS': prev1,
      });
      expect(cfg.adminMfaEncryptionKey, isNotNull);
      expect(cfg.adminMfaEncryptionPreviousKeys.length, 1);
      expect(cfg.adminMfaEncryptionPreviousKeys.first.length, 32);
    });

    test('accepts comma-separated previous keys', () {
      final cfg = AppConfig.fromEnv({
        'ADMIN_MFA_ENCRYPTION_KEY': current,
        'ADMIN_MFA_ENCRYPTION_KEY_PREVIOUS': '$prev1, $prev2',
      });
      expect(cfg.adminMfaEncryptionPreviousKeys.length, 2);
    });

    test('rejects previous keys without current key', () {
      expect(
        () => AppConfig.fromEnv({
          'ADMIN_MFA_ENCRYPTION_KEY_PREVIOUS': prev1,
        }),
        throwsA(isA<FormatException>().having(
          (e) => e.message,
          'message',
          contains('ADMIN_MFA_ENCRYPTION_KEY is required'),
        )),
      );
    });

    test('rejects invalid previous key format', () {
      expect(
        () => AppConfig.fromEnv({
          'ADMIN_MFA_ENCRYPTION_KEY': current,
          'ADMIN_MFA_ENCRYPTION_KEY_PREVIOUS': 'not-base64!!!',
        }),
        throwsA(isA<FormatException>().having(
          (e) => e.message,
          'message',
          contains('ADMIN_MFA_ENCRYPTION_KEY_PREVIOUS entry 1'),
        )),
      );
    });

    test('rejects wrong-length previous key', () {
      expect(
        () => AppConfig.fromEnv({
          'ADMIN_MFA_ENCRYPTION_KEY': current,
          'ADMIN_MFA_ENCRYPTION_KEY_PREVIOUS': 'c2hvcnQ=', // "short"
        }),
        throwsA(isA<FormatException>().having(
          (e) => e.message,
          'message',
          contains('32 bytes'),
        )),
      );
    });
  });
}
