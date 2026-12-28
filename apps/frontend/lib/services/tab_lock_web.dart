import 'dart:async';
import 'dart:js_interop';

@JS('navigator.locks')
external _LockManager? get _locks;

extension type _LockManager(JSObject _) implements JSObject {
  external JSPromise<JSAny?> request(String name, JSFunction callback);
}

/// Uses the Web Locks API. The browser frees the lock when a tab is closed.
Future<T> runInTabLock<T>(String name, Future<T> Function() action) {
  final locks = _locks;
  if (locks == null) return action(); // browsers from before 2022

  final result = Completer<T>();
  Future<void> run() async {
    try {
      result.complete(await action());
    } catch (e, stackTrace) {
      result.completeError(e, stackTrace);
    }
  }

  final request = locks.request(name, ((JSAny? _) => run().toJS).toJS);
  unawaited(
    request.toDart.then<void>(
      (_) {},
      onError: (Object e, StackTrace stackTrace) {
        if (!result.isCompleted) result.completeError(e, stackTrace);
      },
    ),
  );
  return result.future;
}

/// In Chrome changes arrived within 20 ms.
Future<void> settleTabs() =>
    Future<void>.delayed(const Duration(milliseconds: 100));
