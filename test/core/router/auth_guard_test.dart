import 'package:crypnote/features/authentication/providers/current_auth_notifier.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('AuthGuard (routing/auth feature)', () {
    test('happy path: unauthenticated redirects to /login', () {
      expect(AuthGuard.unauthenticated.redirectPath, '/login');
      expect(AuthGuard.unknown.redirectPath, '/login');
    });

    test('happy path: authenticated redirects to /crypnote', () {
      expect(AuthGuard.authenticated.redirectPath, '/crypnote');
    });

    test('happy path: unauthenticated allows login/register only', () {
      expect(AuthGuard.unauthenticated.allowedPath, containsAll(['/login', '/register']));
      expect(AuthGuard.unauthenticated.allowedPath, isNot(contains('/crypnote')));
    });

    test('happy path: authenticated allows core app routes', () {
      const required = [
        '/crypnote',
        '/encryption',
        '/encryption/create',
        '/encryption/recycle',
        '/decryption',
        '/createPin',
        '/validatePin',
        '/profile',
        '/profile/modifyProfile',
        '/profile/modifyEncryptor',
        '/profile/logout',
        '/elapsedEncryptBox',
      ];
      expect(AuthGuard.authenticated.allowedPath, containsAll(required));
    });

    test('negative: authenticated should not allow login/register', () {
      expect(AuthGuard.authenticated.allowedPath, isNot(contains('/login')));
      expect(AuthGuard.authenticated.allowedPath, isNot(contains('/register')));
    });

    test('edge case: unknown behaves like unauthenticated for access', () {
      expect(AuthGuard.unknown.allowedPath, AuthGuard.unauthenticated.allowedPath);
      expect(AuthGuard.unknown.redirectPath, AuthGuard.unauthenticated.redirectPath);
    });

    test('regression: redirect target is always inside allowed paths', () {
      for (final guard in AuthGuard.values) {
        expect(guard.allowedPath, contains(guard.redirectPath),
            reason: '${guard.name} redirectPath must be allowed');
      }
    });
  });
}
