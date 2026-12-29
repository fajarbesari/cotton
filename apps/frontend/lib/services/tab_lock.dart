import 'tab_lock_stub.dart'
    if (dart.library.js_interop) 'tab_lock_web.dart'
    as platform;

/// Keeps browser tabs of the app from changing the same storage at once. Each
/// tab runs its own copy of the app, so a lock in Dart does not reach the
/// others. Elsewhere there is only one copy and nothing to wait for.
class TabLock {
  const TabLock();

  /// Runs [action] while no other tab runs one under the same [name].
  /// Do not nest: a second lock of the same name would wait for the first.
  Future<T> run<T>(String name, Future<T> Function() action) =>
      platform.runInTabLock(name, action);

  /// Waits until this tab sees what other tabs saved before they let go of the
  /// lock. Browsers pass on changes to localStorage with a short delay.
  Future<void> settle() => platform.settleTabs();
}
