import 'dart:io';
import 'dart:typed_data';

import 'package:cotton/core/exceptions/cotton_exception.dart';
import 'package:cotton/core/locator_service.dart';
import 'package:cotton/core/providers/cotton_sync_service_provider.dart';
import 'package:cotton/core/services/cotton_sync_service.dart';
import 'package:cotton/core/usesCase/language_model.dart';
import 'package:cotton/features/authentication/domain/models/auth_model.dart';
import 'package:cotton/features/authentication/domain/models/user_model.dart';
import 'package:cotton/features/authentication/domain/entities/login.dart';
import 'package:cotton/features/authentication/domain/entities/user.dart';
import 'package:cotton/features/authentication/providers/auth_controller.dart';
import 'package:cotton/features/profile/domain/avatar_pick_registry.dart';
import 'package:cotton/features/profile/domain/avatar_store.dart';
import 'package:cotton/features/profile/providers/current_profile_image.dart';
import 'package:cotton/repositories/user_repository.dart';
import 'package:cotton/services/preferences.dart';
import 'package:cotton/services/secure_storage.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:image/image.dart' as img;
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';

// --- Fakes -----------------------------------------------------------------

class _FakePreferences implements Preferences {
  final Map<String, String> store = {};

  @override
  Future<bool> delete(String key) async {
    store.remove(key);
    return true;
  }

  @override
  Future<String?> get(String key) async => store[key];

  @override
  Future<bool> send(String key, String value) async {
    store[key] = value;
    return true;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeUserRepository implements UserRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeSecureStorage implements SecureStorage {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeLanguageModel implements LanguageModel {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeAuthModel implements AuthModel {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Sync implements CottonSyncService {
  final changed = <(int, String)>[];
  @override
  Future<void> settingChanged(int userId, String name) async =>
      changed.add((userId, name));
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Auth extends AuthStateController {
  @override
  AuthState build() => _signedIn(1);

  static AuthState _signedIn(int id) => AuthState(
    isAuthenticated: true,
    user: User(id: id, login: const Login(username: 'a@b.co', password: 'x')),
  );

  void switchTo(int id) => state = _signedIn(id);
}

class _FakePathProvider extends PathProviderPlatform {
  _FakePathProvider(this.root);

  final String root;

  @override
  Future<String?> getApplicationSupportPath() async => root;
}

// --- Tests -----------------------------------------------------------------

/// Where the avatar of the signed-in user is kept.
const _own = '${AvatarStore.profileImageKey}.1';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;
  late _FakePreferences prefs;
  late _Sync sync;
  late PathProviderPlatform originalPathProvider;

  Directory avatarsDir() => Directory(
        '${tempDir.path}${Platform.pathSeparator}avatars',
      );

  Uint8List sourceJpegBytes() {
    final image = img.Image(width: 400, height: 300);
    for (var y = 0; y < 300; y++) {
      for (var x = 0; x < 400; x++) {
        image.setPixelRgba(x, y, (x * 2) % 256, (y * 3) % 256, (x + y) % 256, 255);
      }
    }
    return img.encodeJpg(image, quality: 90);
  }

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('cotton_profile_image_test');
    prefs = _FakePreferences();
    sync = _Sync();

    await locator.reset();
    locator.registerSingleton<Preferences>(prefs);
    locator.registerSingleton<UserRepository>(_FakeUserRepository());
    locator.registerSingleton<SecureStorage>(_FakeSecureStorage());
    locator.registerSingleton<LanguageModel>(_FakeLanguageModel());
    locator.registerSingleton<AuthModel>(_FakeAuthModel());
    locator.registerSingleton<UserModel>(UserModel());

    originalPathProvider = PathProviderPlatform.instance;
    PathProviderPlatform.instance = _FakePathProvider(tempDir.path);

    AvatarPickRegistry.clear();
  });

  tearDown(() async {
    PathProviderPlatform.instance = originalPathProvider;
    AvatarPickRegistry.clear();
    await locator.reset();
    try {
      await tempDir.delete(recursive: true);
    } catch (_) {
      // Temp cleanup is best effort.
    }
  });

  /// Creates a container with the provider kept alive and lets the initial
  /// async restore settle.
  Future<ProviderContainer> createContainer() async {
    final container = ProviderContainer(
      overrides: [
        authStateControllerProvider.overrideWith(_Auth.new),
        cottonSyncServiceProvider.overrideWithValue(sync),
      ],
    );
    addTearDown(container.dispose);
    final subscription =
        container.listen(currentProfileImageProvider, (_, _) {});
    addTearDown(subscription.close);
    // Restoring reads real files, which takes longer on a busy machine than
    // pumping the event queue does.
    await container.read(currentProfileImageProvider.notifier).initialize();
    await pumpEventQueue();
    return container;
  }

  Future<File> writeSourceFile() async {
    final file = File(
      '${tempDir.path}${Platform.pathSeparator}picked_source.jpg',
    );
    await file.writeAsBytes(sourceJpegBytes());
    return file;
  }

  test('build returns the default preset and exposes 9 presets', () async {
    final container = await createContainer();

    final state = container.read(currentProfileImageProvider);
    expect(state, isA<AssetImage>());
    expect((state as AssetImage).assetName, AvatarStore.defaultAsset);

    final notifier = container.read(currentProfileImageProvider.notifier);
    expect(notifier.isCustom, isFalse);
    expect(notifier.presets, hasLength(9));
    expect(notifier.presets.every((p) => p is AssetImage), isTrue);
  });

  test('restores a legacy asset value from preferences', () async {
    prefs.store[AvatarStore.profileImageKey] = 'assets/avatars/avatar_5.png';

    final container = await createContainer();

    final state = container.read(currentProfileImageProvider);
    expect((state as AssetImage).assetName, 'assets/avatars/avatar_5.png');
    expect(
      container.read(currentProfileImageProvider.notifier).isCustom,
      isFalse,
    );
  });

  test('restores a custom file value as FileImage', () async {
    final dir = avatarsDir();
    await dir.create(recursive: true);
    final file = File('${dir.path}${Platform.pathSeparator}stored.jpg');
    await file.writeAsBytes(sourceJpegBytes());
    prefs.store[AvatarStore.profileImageKey] = 'avatars/stored.jpg';

    final container = await createContainer();

    final state = container.read(currentProfileImageProvider);
    expect(state, isA<FileImage>());
    expect((state as FileImage).file.path, file.path);
    expect(container.read(currentProfileImageProvider.notifier).isCustom, isTrue);
  });

  test('setFromPreset persists the asset and switches state', () async {
    final container = await createContainer();
    final notifier = container.read(currentProfileImageProvider.notifier);

    await notifier.setFromPreset('assets/avatars/avatar_3.png');

    final state = container.read(currentProfileImageProvider);
    expect((state as AssetImage).assetName, 'assets/avatars/avatar_3.png');
    expect(notifier.isCustom, isFalse);
    expect(prefs.store[_own], 'assets/avatars/avatar_3.png');
    expect(sync.changed, [(1, 'avatar')], reason: 'other devices need it too');
  });

  test('setFromPreset rejects values that are not bundled assets', () async {
    final container = await createContainer();
    final notifier = container.read(currentProfileImageProvider.notifier);

    await expectLater(
      notifier.setFromPreset('avatars/hacked.jpg'),
      throwsA(isA<CottonException>()),
    );
    expect(prefs.store[AvatarStore.profileImageKey], isNull);
  });

  test('setFromPickedFile stores a compressed local file', () async {
    final container = await createContainer();
    final notifier = container.read(currentProfileImageProvider.notifier);
    final source = await writeSourceFile();

    await notifier.setFromPickedFile(source.path);

    final state = container.read(currentProfileImageProvider);
    expect(state, isA<FileImage>());
    expect(notifier.isCustom, isTrue);

    final value = prefs.store[_own]!;
    expect(sync.changed, [(1, 'avatar')]);
    expect(AvatarStore.isFileValue(value), isTrue);

    final stored = File(
      '${avatarsDir().path}${Platform.pathSeparator}'
      '${AvatarStore.fileNameOf(value)!}',
    );
    expect(stored.existsSync(), isTrue);
    expect(await stored.length(), lessThan(200 * 1024));
    // The user's original source file is never deleted or moved.
    expect(source.existsSync(), isTrue);
  });

  test('setFromPickedFile throws a clear error for a missing source', () async {
    final container = await createContainer();
    final notifier = container.read(currentProfileImageProvider.notifier);
    final missing = '${tempDir.path}${Platform.pathSeparator}gone.jpg';

    await expectLater(
      notifier.setFromPickedFile(missing),
      throwsA(isA<CottonException>()),
    );

    final state = container.read(currentProfileImageProvider);
    expect((state as AssetImage).assetName, AvatarStore.defaultAsset);
    expect(notifier.isCustom, isFalse);
    expect(prefs.store[AvatarStore.profileImageKey], isNull);
  });

  test('switching from custom to preset cleans up the stored file', () async {
    final container = await createContainer();
    final notifier = container.read(currentProfileImageProvider.notifier);
    final source = await writeSourceFile();

    await notifier.setFromPickedFile(source.path);
    expect(avatarsDir().listSync(), hasLength(1));

    await notifier.setFromPreset('assets/avatars/avatar_7.png');

    expect(avatarsDir().listSync(), isEmpty,
        reason: 'old custom file must not pile up');
    expect(notifier.isCustom, isFalse);
    expect(
      (container.read(currentProfileImageProvider) as AssetImage).assetName,
      'assets/avatars/avatar_7.png',
    );
  });

  test('resetToDefault clears the custom avatar and file', () async {
    final container = await createContainer();
    final notifier = container.read(currentProfileImageProvider.notifier);
    final source = await writeSourceFile();

    await notifier.setFromPickedFile(source.path);
    expect(notifier.isCustom, isTrue);

    await notifier.resetToDefault();

    expect(notifier.isCustom, isFalse);
    expect(avatarsDir().listSync(), isEmpty);
    expect(prefs.store[_own], AvatarStore.defaultAsset);
    final state = container.read(currentProfileImageProvider);
    expect((state as AssetImage).assetName, AvatarStore.defaultAsset);
  });

  String? shown(ProviderContainer container) =>
      (container.read(currentProfileImageProvider) as AssetImage).assetName;

  test('an avatar from another device replaces the one shown', () async {
    prefs.store[_own] = 'assets/avatars/avatar_2.png';
    final container = await createContainer();
    prefs.store[_own] = 'assets/avatars/avatar_4.png';

    container.invalidate(currentProfileImageProvider);
    // No flash of the default avatar in between.
    expect(shown(container), 'assets/avatars/avatar_2.png');
    await pumpEventQueue();
    expect(shown(container), 'assets/avatars/avatar_4.png');
    expect(sync.changed, isEmpty, reason: 'nothing was changed here');
  });

  test('users who share a device each have their own avatar', () async {
    prefs.store['${AvatarStore.profileImageKey}.2'] =
        'assets/avatars/avatar_9.png';
    final container = await createContainer();
    await container
        .read(currentProfileImageProvider.notifier)
        .setFromPreset('assets/avatars/avatar_3.png');

    final auth = container.read(authStateControllerProvider.notifier) as _Auth;
    auth.switchTo(3);
    expect(shown(container), AvatarStore.defaultAsset);
    auth.switchTo(2);
    container.read(currentProfileImageProvider);
    await pumpEventQueue();
    expect(shown(container), 'assets/avatars/avatar_9.png');
  });
}
