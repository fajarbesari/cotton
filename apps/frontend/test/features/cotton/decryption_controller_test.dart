import 'dart:async';

import 'package:cotton/core/locator_service.dart';
import 'package:cotton/core/providers/cotton_sync_service_provider.dart';
import 'package:cotton/core/services/cotton_sync_service.dart';
import 'package:cotton/features/authentication/domain/entities/user.dart';
import 'package:cotton/features/authentication/providers/current_user_controller.dart';
import 'package:cotton/features/cotton/domain/entities/cotton.dart';
import 'package:cotton/features/cotton/domain/entities/encryptbox.dart';
import 'package:cotton/features/cotton/domain/models/decryption_model.dart';
import 'package:cotton/features/cotton/domain/models/encryptbox_collection_model.dart';
import 'package:cotton/features/cotton/domain/models/encryption_model.dart';
import 'package:cotton/features/cotton/providers/current_encryption_controller.dart';
import 'package:cotton/features/cotton/providers/decryption_controller.dart';
import 'package:cotton/features/authentication/domain/entities/login.dart';
import 'package:cotton/features/authentication/domain/models/user_model.dart';
import 'package:cotton/core/usesCase/validator_use_case.dart';
import 'package:cotton/features/cotton/domain/models/nearest_encryptbox_model.dart';
import 'package:cotton/features/dashboard/domain/models/dashboard_model.dart';
import 'package:cotton/features/cotton/providers/os_notification_service_provider.dart';
import 'package:cotton/services/note_key_vault.dart';
import 'package:cotton/services/os_notification_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:uuid/uuid.dart';

class _Decryption implements DecryptionModel {
  final calls = <String>[];
  Object? failure;

  @override
  Future<Cotton> decryptById(int encryptBoxId) async {
    calls.add('decrypt');
    if (failure case final f?) throw f;
    return Cotton(id: const Uuid().v8obj(), userId: 1, body: 'secret');
  }

  @override
  Future<EncryptBox> updatedLatestDecryption(int id, EncryptBox box) async {
    calls.add('opened');
    return box;
  }

  @override
  Future<EncryptBox?> tombstoneAndEnqueueDestroy(int id) async {
    calls.add('erase');
    return null;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Encryption implements EncryptionModel {
  Object? failure;

  @override
  Future<EncryptBox?> encryption(
    Cotton cotton,
    DateTime? scheduleAt, {
    bool reminderEnabled = true,
  }) async {
    if (failure case final f?) throw f;
    return _box();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// A device without a connection: a sync never finishes.
class _OfflineSync implements CottonSyncService {
  @override
  Future<CottonSyncResult> syncNowAuto() =>
      Completer<CottonSyncResult>().future;
  @override
  void scheduleSync({Duration delay = const Duration(seconds: 2)}) {}
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _EncryptBoxCollectionModel implements EncryptBoxCollectionModel {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _NearestEncryptBoxModel implements NearestEncryptBoxModel {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _DashboardModel implements DashboardModel {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Notifications implements OsNotificationService {
  @override
  Future<void> cancelForEncryptBoxId(int encryptBoxId) async {}
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _UserModel implements UserModel {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _ValidatorUseCase implements ValidatorUseCase {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

EncryptBox _box({DateTime? scheduleAt}) => EncryptBox(
  id: 7,
  algorithm: 'AesGcm',
  userId: 1,
  codecrypt: 600,
  cipherText: const [1],
  nonce: const [1],
  mac: const [1],
  secretKey: const [1],
  scheduleAt: scheduleAt,
);

void main() {
  late _Decryption decryption;
  late _Encryption encryption;
  late ProviderContainer container;

  setUp(() async {
    await locator.reset();
    decryption = _Decryption();
    encryption = _Encryption();
    locator
      ..registerSingleton<DecryptionModel>(decryption)
      ..registerSingleton<EncryptionModel>(encryption)
      ..registerSingleton<EncryptBoxCollectionModel>(
        _EncryptBoxCollectionModel(),
      )
      ..registerSingleton<NearestEncryptBoxModel>(_NearestEncryptBoxModel())
      ..registerSingleton<DashboardModel>(_DashboardModel())
      ..registerSingleton<UserModel>(_UserModel())
      ..registerSingleton<ValidatorUseCase>(_ValidatorUseCase());
    container = ProviderContainer(
      overrides: [
        osNotificationServiceProvider.overrideWithValue(_Notifications()),
        cottonSyncServiceProvider.overrideWithValue(_OfflineSync()),
        currentUserControllerProvider.overrideWithBuild(
          (_, _) => const User(
            id: 1,
            login: Login(username: 'a@example.com', password: 'x'),
          ),
        ),
      ],
    );
    container.listen(decryptionControllerProvider, (_, _) {});
    container.listen(currentUserControllerProvider, (_, _) {});
  });
  tearDown(() async {
    container.dispose();
    await locator.reset();
  });

  DecryptionState state() => container.read(decryptionControllerProvider);

  Future<void> open(
    WidgetTester tester,
    EncryptBox box, {
    Duration? leaveAfter,
  }) async {
    await tester.pump();
    container
        .read(decryptionControllerProvider.notifier)
        .decryption(box)
        .ignore();
    if (leaveAfter != null) {
      await tester.pump(leaveAfter);
      container.invalidate(decryptionControllerProvider);
    }
    await tester.pump(const Duration(seconds: 10));
  }

  testWidgets('a note opens and is marked as opened', (tester) async {
    await open(tester, _box());
    expect(state().decryptedCotton?.body, 'secret');
    expect(state().isLoading, isFalse);
    expect(decryption.calls, ['decrypt', 'opened']);
  });

  testWidgets('a note that cannot be decrypted stops loading and says so', (
    tester,
  ) async {
    decryption.failure = Exception('wrong key');
    await open(tester, _box(scheduleAt: DateTime(2099)));
    expect(state().isLoading, isFalse);
    expect(state().error, isNotNull);
    expect(state().isKeyMissing, isFalse);
    expect(state().decryptedCotton, isNull);
    // Neither marked as opened nor erased.
    expect(decryption.calls, ['decrypt']);
  });

  testWidgets('a note whose key is gone is told apart', (tester) async {
    decryption.failure = NoteKeyUnavailableException();
    await open(tester, _box());
    expect(state().isLoading, isFalse);
    expect(state().isKeyMissing, isTrue);
  });

  testWidgets('offline, a scheduled note shows without waiting for the sync', (
    tester,
  ) async {
    await open(tester, _box(scheduleAt: DateTime(2099)));
    expect(state().decryptedCotton?.body, 'secret');
    expect(decryption.calls, ['decrypt', 'opened', 'erase']);
  });

  testWidgets('leaving before the note is shown does not erase it', (
    tester,
  ) async {
    await open(
      tester,
      _box(scheduleAt: DateTime(2099)),
      leaveAfter: const Duration(seconds: 1),
    );
    expect(decryption.calls, isEmpty);
  });

  testWidgets(
    'a failed encryption returns nothing, and a retry clears the error',
    (tester) async {
      await tester.pump();
      final note = Cotton(id: const Uuid().v8obj(), userId: 1, body: 'x');
      final notifier = container.read(
        currentEncryptionControllerProvider.notifier,
      );
      encryption.failure = Exception('disk full');
      EncryptBox? created = _box();
      notifier.encryption(note, null).then((v) => created = v).ignore();
      await tester.pump(const Duration(seconds: 5));
      expect(created, isNull);
      expect(
        container.read(currentEncryptionControllerProvider).error,
        isNotNull,
      );

      encryption.failure = null;
      notifier.encryption(note, null).then((v) => created = v).ignore();
      await tester.pump(const Duration(seconds: 5));
      expect(created, isNotNull);
      expect(container.read(currentEncryptionControllerProvider).error, isNull);
    },
  );
}
