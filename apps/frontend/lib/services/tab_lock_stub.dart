Future<T> runInTabLock<T>(String name, Future<T> Function() action) => action();

Future<void> settleTabs() async {}
