import '../../features/authentication/providers/current_auth_notifier.dart';

/// Decides where to send someone who may not see the page they asked for.
class RouteGuard {
  /// Pages that work on their own, so the app can open on them. The others need
  /// something chosen before, such as the note to unlock.
  static const _entryPages = {'/encryption', '/encryption/create', '/profile'};

  bool _starting = true;
  String? _returnTo;

  /// Returns the path to go to instead of [path], or null to stay.
  String? redirect(AuthGuard guard, String? path) {
    // Reloading the page starts the app on its address, before it is known who
    // is signed in. Later redirects, such as after signing out, start over.
    if (_starting && _entryPages.contains(path)) _returnTo = path;
    _starting = false;

    final signedIn = guard == AuthGuard.authenticated;
    if (guard.allowedPath.contains(path)) {
      if (signedIn) _returnTo = null;
      return null;
    }
    if (!signedIn) return guard.redirectPath;
    final target = _returnTo ?? guard.redirectPath;
    _returnTo = null;
    return target;
  }
}
