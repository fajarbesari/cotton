import 'dart:async';

import 'package:cotton/core/locator_service.dart';
import 'package:cotton/core/providers/cotton_sync_service_provider.dart';
import 'package:cotton/core/services/cotton_sync_service.dart';
import 'package:cotton/core/usesCase/validator_use_case.dart';
import 'package:cotton/features/authentication/domain/entities/login.dart';
import 'package:cotton/features/authentication/domain/entities/user.dart';
import 'package:cotton/features/authentication/domain/models/user_model.dart';
import 'package:cotton/features/authentication/providers/current_user_controller.dart';
import 'package:cotton/features/cotton/domain/entities/encryptbox.dart';
import 'package:cotton/features/cotton/domain/models/encryptbox_collection_model.dart';
import 'package:cotton/features/cotton/domain/models/nearest_encryptbox_model.dart';
import 'package:cotton/features/cotton/providers/encryptbox_collection_controller.dart';
import 'package:cotton/features/cotton/providers/os_notification_service_provider.dart';
import 'package:cotton/features/cotton/providers/refresh_after_pull.dart';
import 'package:cotton/features/dashboard/domain/models/dashboard_model.dart';
import 'package:cotton/features/dashboard/providers/dashboard_controller.dart';
import 'package:cotton/services/os_notification_service.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

class _Sync implements CottonSyncService {
  final pulled = StreamController<void>.broadcast();
  @override
  Stream<void> get pulledNotes => pulled.stream;
  final settings = StreamController<void>.broadcast();
  @override
  Stream<void> get pulledSettings => settings.stream;
  final removed = StreamController<int>.broadcast();
  @override
  Stream<int> get removedNotes => removed.stream;
  var synced = 0;
  @override
  Future<CottonSyncResult> syncNowAuto() async {
    synced++;
    return const CottonSyncResult();
  }

  var scheduled = 0;
  @override
  void scheduleSync({Duration delay = Duration.zero}) => scheduled++;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Notifications implements OsNotificationService {
  final cancelled = <int>[];
  @override
  Future<void> cancelForEncryptBoxId(int encryptBoxId) async =>
      cancelled.add(encryptBoxId);
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

final _notes = <EncryptBox>[];
const _note = EncryptBox(
  id: 7,
  algorithm: 'AesGcm',
  userId: 1,
  codecrypt: 600,
  cipherText: [1],
  nonce: [1],
  mac: [1],
  secretKey: [1],
);

class _Collection implements EncryptBoxCollectionModel {
  @override
  Future<List<EncryptBox>> get(int userId) async => [..._notes];
  @override
  Future<List<EncryptBox>> recycle(int userId) async => [];
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Dashboard implements DashboardModel {
  /// Holds the count back after the notes were read.
  Completer<void>? slow;

  @override
  Future<int> total(int userId) async {
    final count = _notes.length;
    await slow?.future;
    return count;
  }

  @override
  Future<int> waiting(int userId) async => 0;
  @override
  Future<int> deleted(int userId) async => 0;
  @override
  Future<int> importance(int userId) async => 0;
  @override
  Future<EncryptBox?> latest(int userId) async => null;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Nearest implements NearestEncryptBoxModel {
  @override
  Future<EncryptBox?> get(int userId) async => null;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Users implements UserModel {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Validator implements ValidatorUseCase {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  late _Sync sync;
  late _Dashboard dashboard;
  late _Notifications notifications;
  late ProviderContainer container;
  var userReads = 0;

  setUp(() async {
    await locator.reset();
    _notes.clear();
    sync = _Sync();
    dashboard = _Dashboard();
    notifications = _Notifications();
    userReads = 0;
    locator
      ..registerSingleton<EncryptBoxCollectionModel>(_Collection())
      ..registerSingleton<DashboardModel>(dashboard)
      ..registerSingleton<NearestEncryptBoxModel>(_Nearest())
      ..registerSingleton<UserModel>(_Users())
      ..registerSingleton<ValidatorUseCase>(_Validator());
    container = ProviderContainer(
      overrides: [
        cottonSyncServiceProvider.overrideWithValue(sync),
        osNotificationServiceProvider.overrideWithValue(notifications),
        currentUserControllerProvider.overrideWithBuild((_, _) {
          userReads++;
          return const User(
            id: 1,
            login: Login(username: 'a@example.com', password: 'x'),
          );
        }),
      ],
    );
    container
      ..listen(currentUserControllerProvider, (_, _) {})
      ..listen(refreshAfterPullProvider, (_, _) {})
      ..listen(dashboardControllerProvider, (_, _) {})
      ..listen(encryptBoxCollectionControllerProvider, (_, _) {});
  });
  tearDown(() async {
    container.dispose();
    await sync.pulled.close();
    await sync.settings.close();
    await sync.removed.close();
    await locator.reset();
  });

  int? amount() => container.read(dashboardControllerProvider).amount;
  int? listed() => container
      .read(encryptBoxCollectionControllerProvider)
      .encryptBoxCollection
      ?.length;

  void receiveNote() {
    _notes.add(_note);
    sync.pulled.add(null);
  }

  test('notes from another device show up without leaving the screen', () async {
    await pumpEventQueue();
    expect((amount(), listed()), (0, 0));
    receiveNote();
    await pumpEventQueue();
    expect((amount(), listed()), (1, 1));
  });

  test('coming back shows what another tab changed and looks for more', () async {
    await pumpEventQueue();
    _notes.add(_note);
    binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await pumpEventQueue();
    expect((amount(), listed()), (1, 1));
    expect(sync.scheduled, 1);
  });

  test('a PIN or name from another device is used right away', () async {
    await pumpEventQueue();
    final before = userReads;
    sync.settings.add(null);
    await pumpEventQueue();
    expect(userReads, before + 1);
  });

  test('a note deleted elsewhere no longer reminds', () async {
    sync.removed.add(7);
    await pumpEventQueue();
    expect(notifications.cancelled, [7]);
  });

  testWidgets('looks for changes every 30 seconds, but only while visible', (
    tester,
  ) async {
    // Started outside of this test's clock, and it follows the app as well.
    container.dispose();
    final open = ProviderContainer(
      overrides: [cottonSyncServiceProvider.overrideWithValue(sync)],
    );
    open.listen(refreshAfterPullProvider, (_, _) {});
    await tester.pump(const Duration(seconds: 61));
    expect(sync.synced, 2);

    binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    await tester.pump(const Duration(minutes: 5));
    expect(sync.synced, 2);

    binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump(const Duration(seconds: 31));
    expect(sync.synced, 3);

    open.dispose();
    await tester.pump(const Duration(minutes: 5));
    expect(sync.synced, 3);
    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  });

  test('notes that arrive while the dashboard loads are counted', () async {
    final slow = dashboard.slow = Completer<void>();
    await pumpEventQueue();
    receiveNote();
    await pumpEventQueue();
    dashboard.slow = null;
    slow.complete();
    await pumpEventQueue();
    expect(amount(), 1);
  });
}
