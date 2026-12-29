import 'package:cotton/core/router/route_guard.dart';
import 'package:cotton/features/authentication/providers/current_auth_notifier.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const unknown = AuthGuard.unknown;
  const signedIn = AuthGuard.authenticated;
  const signedOut = AuthGuard.unauthenticated;

  test('reloading a page comes back to it once the session is known', () {
    for (final page in ['/profile', '/encryption', '/encryption/create']) {
      final guard = RouteGuard();
      expect(guard.redirect(unknown, page), '/login');
      expect(guard.redirect(unknown, '/login'), isNull);
      expect(guard.redirect(signedIn, '/login'), page);
      expect(guard.redirect(signedIn, page), isNull);
    }
  });

  test('pages that need a chosen note, and unknown ones, open the home page', () {
    for (final page in ['/decryption', '/validatePin', '', null]) {
      final guard = RouteGuard();
      expect(guard.redirect(unknown, page), '/login');
      expect(guard.redirect(signedIn, '/login'), '/cotton');
    }
  });

  test('signing out and in again starts at the home page', () {
    final guard = RouteGuard()
      ..redirect(unknown, '/profile')
      ..redirect(signedIn, '/login')
      ..redirect(signedIn, '/profile');
    expect(guard.redirect(signedOut, '/profile'), '/login');
    expect(guard.redirect(signedIn, '/login'), '/cotton');
  });
}
