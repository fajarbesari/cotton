/// Live end-to-end sync tests: the app's real repositories, encryption, local
/// database and sync service against a real backend process.
///
/// Run from `apps/frontend` with `flutter test e2e`. The backend is started on a
/// free port with a throwaway database. Only secure storage and preferences are
/// faked, because they need platform plugins.
@Timeout(Duration(minutes: 3))
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cotton/core/api/cotton_api_client.dart';
import 'package:cotton/core/entities/email_verification.dart';
import 'package:cotton/core/exceptions/cotton_exception.dart';
import 'package:cotton/core/locator_service.dart';
import 'package:cotton/core/services/cotton_sync_service.dart';
import 'package:cotton/core/usesCase/validator_use_case.dart';
import 'package:cotton/features/authentication/domain/entities/login.dart';
import 'package:cotton/features/authentication/domain/entities/user.dart';
import 'package:cotton/features/authentication/domain/models/user_model.dart';
import 'package:cotton/features/cotton/domain/entities/cotton.dart';
import 'package:cotton/features/cotton/domain/entities/encryptbox.dart';
import 'package:cotton/features/profile/domain/avatar_store.dart';
import 'package:cotton/features/profile/domain/avatar_store_platform_io.dart';
import 'package:cotton/features/profile/domain/synced_settings.dart';
import 'package:cotton/repositories/cotton_repository.dart';
import 'package:cotton/repositories/encryptbox_repository.dart';
import 'package:cotton/repositories/user_repository.dart';
import 'package:cotton/services/encryptor_service.dart';
import 'package:cotton/services/note_key_vault.dart';
import 'package:cotton/services/preferences.dart';
import 'package:cotton/services/secure_storage.dart';
import 'package:cotton/services/sqflite_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:uuid/uuid.dart';

const password = 'correct-horse-battery';

late Directory tmp;
late String baseUrl;

class Backend {
  Backend._(this._process, this.url, this.log);
  final Process _process;
  final String url;
  final StringBuffer log;

  static Future<Backend> start({
    String db = 'server.db',
    Map<String, String> environment = const {},
  }) async {
    final probe = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final port = probe.port;
    await probe.close();
    final url = 'http://127.0.0.1:$port';

    final process = await Process.start(
      'dart',
      ['run', 'bin/server.dart'],
      workingDirectory: '../backend',
      runInShell: Platform.isWindows, // dart.bat
      environment: {
        'APP_ENV': 'test',
        'PORT': '$port',
        'DB_PATH': '${tmp.path}/$db',
        'RATE_LIMIT_STORE': 'memory',
        'RATE_LIMIT_MAX': '100000',
        'RATE_LIMIT_AUTH_MAX': '100000',
        'RATE_LIMIT_SYNC_MAX': '100000',
        ...environment,
      },
    );
    final log = StringBuffer();
    for (final s in [process.stdout, process.stderr]) {
      s.transform(const Utf8Decoder(allowMalformed: true)).listen(log.write);
    }
    int? exitCode;
    unawaited(process.exitCode.then((c) => exitCode = c));

    final backend = Backend._(process, url, log);
    final client = HttpClient();
    final deadline = DateTime.now().add(const Duration(seconds: 120));
    try {
      while (exitCode == null && DateTime.now().isBefore(deadline)) {
        try {
          final req = await client.getUrl(Uri.parse('$url/ready'));
          final res = await req.close();
          await res.drain<void>();
          if (res.statusCode == 200) return backend;
        } on IOException {
          // Not listening yet.
        }
        await Future<void>.delayed(const Duration(milliseconds: 200));
      }
    } finally {
      client.close(force: true);
    }
    if (exitCode == null) await backend.stop();
    throw StateError('Backend did not start (exit code $exitCode):\n$log');
  }

  Future<void> stop() async {
    if (Platform.isWindows) {
      // `dart run` starts a child process; end the whole tree.
      await Process.run('taskkill', ['/PID', '${_process.pid}', '/T', '/F']);
    } else {
      _process.kill();
    }
    await _process.exitCode;
  }
}

class MemorySecureStorage implements SecureStorage {
  final _store = <String, String>{};
  @override
  Future<bool> save(String key, String value) async {
    _store[key] = value;
    return true;
  }

  @override
  Future<String?> read(String key) async => _store[key];
  @override
  Future<bool> delete(String key) async {
    _store.remove(key);
    return true;
  }

  @override
  Future<Map<String, dynamic>> query(String passwordHash) =>
      throw UnimplementedError();
}

class MemoryPreferences implements Preferences {
  final _store = <String, String>{};
  @override
  Future<bool> send(String key, String value) async {
    _store[key] = value;
    return true;
  }

  @override
  Future<bool> delete(String key) async {
    _store.remove(key);
    return true;
  }

  @override
  Future<String?> get(String key) async => _store[key];
}

/// [AvatarSetting] with files in a folder of its own for each device.
class _Avatar extends AvatarSetting {
  _Avatar(this._store);
  final AvatarStore _store;
  @override
  Future<List<int>?> read(int userId) => _store.export();
  @override
  Future<void> write(int userId, List<int> value) =>
      _store.import(Uint8List.fromList(value));
  @override
  Future<bool> isInitial(int userId) async =>
      await _store.readValue() == AvatarStore.defaultAsset;
}

/// One installation of the app: its own database, key and sync state.
class Device {
  Device._(
    this.db,
    this.api,
    this.sync,
    this.vault,
    this._notes,
    this._boxes,
    this._locate,
    this.avatar,
  );

  final Database db;
  final CottonApiClient api;
  final CottonSyncService sync;
  final NoteKeyVault vault;
  final CottonRepository _notes;
  final EncryptBoxRepository _boxes;

  /// Puts this device's services into the locator, which its settings use.
  final Future<void> Function() _locate;
  final AvatarStore avatar;

  static var _count = 0;

  static Future<Device> create({int localUsers = 1}) async {
    await databaseFactoryFfi.setDatabasesPath('${tmp.path}/device${_count++}');
    final support = Directory('${tmp.path}/files$_count');
    final sqflite = SqfliteService();
    final db = await sqflite.initialize();
    for (var i = 1; i <= localUsers; i++) {
      await db.insert(
        'user',
        User(
          login: Login(username: 'local$i', password: 'x'),
          firstname: 'local$i',
        ).toDbMap(),
      );
    }

    // Services read their dependencies from the locator when constructed, so
    // each device can be wired up in turn.
    final vault = NoteKeyVault(secureStorage: MemorySecureStorage());
    final preferences = MemoryPreferences();
    final storage = MemorySecureStorage();
    Future<void> locate() async {
      await locator.reset();
      locator
        ..registerSingleton<SqfliteService>(sqflite)
        ..registerSingleton<Preferences>(preferences)
        ..registerSingleton<SecureStorage>(storage)
        ..registerSingleton(vault)
        ..registerSingleton(EncryptorService())
        ..registerSingleton(UserRepository())
        ..registerSingleton(UserModel())
        ..registerSingleton(ValidatorUseCase());
    }

    await locate();
    final avatar = AvatarStore(
      userId: 1,
      preferences: preferences,
      platform: AvatarStorePlatformImpl(supportDirectory: () async => support),
    );
    final api = CottonApiClient(baseUrl: baseUrl);
    addTearDown(() async {
      api.dispose();
      await db.close();
    });
    return Device._(
      db,
      api,
      CottonSyncService(
        api,
        secureStorage: MemorySecureStorage(),
        vault: vault,
        settings: [PinSetting(), NameSetting(), _Avatar(avatar)],
      ),
      vault,
      CottonRepository(),
      EncryptBoxRepository(),
      locate,
      avatar,
    );
  }

  Future<void> signIn(String username, {int localUser = 1}) async {
    final ok = await sync.signInOrRegisterBackend(
      username: username,
      password: password,
      localUserId: localUser,
    );
    expect(ok, isTrue, reason: 'sign-in as $username');
  }

  Future<CottonSyncResult> doSync() async {
    await _locate();
    final result = await sync.syncNow(db);
    expect(result.error, isNull);
    expect(result.skipped, isFalse);
    return result;
  }

  Future<User> user() async {
    await _locate();
    return (await locator<UserModel>().getById(1))!;
  }

  /// Changes a setting the way the app does.
  Future<void> change(String name, Future<void> Function() save) async {
    await _tick();
    await _locate();
    await save();
    await sync.settingChanged(1, name);
  }

  Future<void> setPin(String pin) async {
    final current = await user();
    await change('pin', () => locator<UserModel>().createPin(pin, current));
  }

  Future<bool> opensWith(String pin) async {
    final current = await user();
    return locator<ValidatorUseCase>().pinValidation(pin, current);
  }

  Cotton _note(String body, int user) =>
      Cotton(id: const Uuid().v4obj(), userId: user, body: body);

  // Keeps updatedAt values distinct, so last-write-wins is unambiguous.
  static Future<void> _tick() =>
      Future<void>.delayed(const Duration(milliseconds: 5));

  Future<int> add(String body, {int localUser = 1}) async {
    await _tick();
    await _notes.encryption(_note(body, localUser), null);
    return (await db.rawQuery('SELECT MAX(id) AS id FROM encryptbox'))
        .single['id']! as int;
  }

  Future<int> idOf(String body) async {
    for (final row in await db.query('encryptbox')) {
      final id = row['id']! as int;
      if ((await _boxes.decryptById(id)).body == body) return id;
    }
    throw StateError('No note "$body"');
  }

  Future<void> edit(String from, String to) async {
    await _tick();
    await _notes.updateById(await idOf(from), _note(to, 1));
  }

  Future<void> recycle(int id) async {
    await _tick();
    await _boxes.deleteById(id);
  }

  Future<List<EncryptBox>> recycled() => _boxes.recycle(1);

  Future<void> restore(int id) async {
    await _tick();
    await _boxes.restoreById(id);
  }

  Future<void> destroy(int id) async {
    await _tick();
    await _boxes.destroyById(id);
  }

  /// Bodies of the active notes. Fails if any of them cannot be decrypted.
  Future<List<String>> notes({int localUser = 1}) async {
    final readable = await _notes.getById(localUser);
    final active = await _boxes.get(localUser);
    expect(readable.length, active.length, reason: 'undecryptable notes');
    return readable.map((n) => n.body).toList()..sort();
  }
}

void main() {
  late Backend backend;
  var users = 0;
  String newUser() => 'e2e-user-${users++}@example.com';

  setUpAll(() async {
    // Desktop code path: file databases through FFI instead of a plugin.
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    sqfliteFfiInit();
    tmp = await Directory.systemTemp.createTemp('cotton_e2e_');
    backend = await Backend.start();
    baseUrl = backend.url;
  });

  tearDownAll(() async {
    await backend.stop();
    debugDefaultTargetPlatformOverride = null;
    try {
      await tmp.delete(recursive: true);
    } on FileSystemException {
      // Windows can hold the files a moment longer; it is only a temp folder.
    }
  });

  test('auth: refresh rotates tokens and logout ends the session', () async {
    final d = await Device.create();
    await d.signIn(newUser());
    final oldRefresh = d.api.refreshToken;
    expect(await d.api.refreshSession(), isTrue);
    expect(d.api.refreshToken, isNot(oldRefresh));
    expect(await d.api.listSessions(), isNotEmpty);

    final revoked = d.api.token;
    await d.sync.signOutBackend();
    d.api.setToken(revoked);
    await expectLater(
      d.api.listSessions(),
      throwsA(isA<CottonApiException>()
          .having((e) => e.statusCode, 'statusCode', 401)),
    );
  });

  test('a new user gets an account; a wrong password does not sign in',
      () async {
    final user = newUser();
    await (await Device.create()).signIn(user);

    final other = await Device.create();
    expect(
      await other.sync.signInOrRegisterBackend(
          username: user, password: 'not-the-password', localUserId: 1),
      isFalse,
    );
    expect((await other.sync.syncNow(other.db)).skipped, isTrue);
    await other.signIn(user); // the right password still works
  });

  test('with email verification an account needs the emailed code', () async {
    final verifying = await Backend.start(
      db: 'verifying.db',
      environment: {'EMAIL_LOG_CODES': 'true'},
    );
    addTearDown(verifying.stop);
    final previousUrl = baseUrl;
    baseUrl = verifying.url;
    addTearDown(() => baseUrl = previousUrl);
    Matcher fails(String code) =>
        throwsA(isA<AuthException>().having((e) => e.code, 'code', code));

    final user = newUser();
    final d = await Device.create();
    EmailVerification? asked;
    Future<bool> signIn() => d.sync.signInOrRegisterBackend(
          username: user,
          password: password,
          localUserId: 1,
          onVerificationNeeded: (v) => asked = v,
        );
    expect(await signIn(), isFalse);
    expect(asked!.email, user);
    expect(d.api.hasSession, isFalse);
    await expectLater(
      d.sync.resendRegistrationCode(asked!),
      fails('auth.code_recently_sent'),
    );

    String? code;
    for (var i = 0; code == null && i < 50; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
      code = RegExp('code for ${RegExp.escape(user)}: ([0-9]{6})')
          .firstMatch('${verifying.log}')
          ?.group(1);
    }
    await expectLater(
      d.sync.verifyRegistration(asked!, code == '000000' ? '1' : '000000'),
      fails('auth.code_invalid'),
    );
    await d.sync.verifyRegistration(asked!, code!);
    expect(
      await d.sync.finishBackendSignIn(
          username: user, password: password, localUserId: 1),
      isTrue,
    );
    await d.add('verified');
    await d.doSync();

    final other = await Device.create();
    await other.signIn(user);
    await other.doSync();
    expect(await other.notes(), ['verified']);
  });

  test('notes reach an empty second device whatever order they arrive in',
      () async {
    final user = newUser();
    final a = await Device.create();
    final b = await Device.create();
    await a.signIn(user);
    await a.add('first');
    await a.add('second');
    await a.edit('first', 'first v2'); // now the newest, so it arrives last
    await a.doSync();

    await b.signIn(user);
    await b.doSync();
    expect(await b.notes(), ['first v2', 'second']);
  });

  test('edits travel both ways between devices with different keys', () async {
    final user = newUser();
    final a = await Device.create();
    final b = await Device.create();
    await a.signIn(user);
    await a.add('one');
    await a.add('two');
    await a.edit('one', 'one v2');
    await a.doSync();
    await b.signIn(user);
    await b.doSync();

    await b.edit('two', 'two edited on B');
    await b.doSync();
    await a.doSync();
    expect(await a.notes(), ['one v2', 'two edited on B']);

    await a.edit('two edited on B', 'two edited on A');
    await a.doSync();
    await b.doSync();
    expect(await b.notes(), ['one v2', 'two edited on A']);
  });

  test('two devices that already have notes keep all of them', () async {
    final user = newUser();
    final a = await Device.create();
    final b = await Device.create();
    await b.add('from B');
    await a.add('from A');
    await a.signIn(user);
    await a.doSync();
    await b.signIn(user);
    await b.doSync();
    await a.doSync();
    expect(await a.notes(), ['from A', 'from B']);
    expect(await b.notes(), ['from A', 'from B']);

    // Repeated syncs settle instead of duplicating.
    await b.doSync();
    await a.doSync();
    expect(await a.notes(), ['from A', 'from B']);
    expect(await b.notes(), ['from A', 'from B']);
  });

  test('recycle, restore and permanent delete reach the other device',
      () async {
    final user = newUser();
    final a = await Device.create();
    final b = await Device.create();
    await a.signIn(user);
    final id = await a.add('note');
    await a.doSync();
    await b.signIn(user);
    await b.doSync();
    expect(await b.notes(), ['note']);

    await a.recycle(id);
    await a.doSync();
    await b.doSync();
    expect(await b.notes(), isEmpty);
    expect(await b.recycled(), hasLength(1));

    // Also on a device that never had the note.
    final c = await Device.create();
    await c.signIn(user);
    await c.doSync();
    expect(await c.notes(), isEmpty);
    expect(await c.recycled(), hasLength(1));

    // Restored on the other device, not where it was deleted.
    await b.restore((await b.recycled()).single.id!);
    await b.doSync();
    await a.doSync();
    await c.doSync();
    expect(await a.notes(), ['note']);
    expect(await c.notes(), ['note']);
    expect(await a.recycled(), isEmpty);

    // Destroyed on B, where the note never had the same local id history.
    await b.destroy(await b.idOf('note'));
    await b.doSync();
    expect(await b.db.query('encryptbox'), isEmpty);
    expect(await b.db.query('sync_outbox'), isEmpty);
    await a.doSync();
    expect(await a.db.query('encryptbox'), isEmpty);
    // C moved it to the bin meanwhile, which came too late.
    await c.doSync();
    expect(await c.db.query('encryptbox'), isEmpty);
  });

  test('emptying the bin on one device empties it on the other', () async {
    final user = newUser();
    final a = await Device.create();
    final b = await Device.create();
    await a.signIn(user);
    await b.signIn(user);
    final id = await a.add('note');
    await a.recycle(id);
    await a.doSync();
    await b.doSync();
    await b.destroy((await b.recycled()).single.id!);
    await b.doSync();
    await a.doSync();
    expect(await a.db.query('encryptbox'), isEmpty);

    // Without a stop in the bin, as for scheduled notes.
    await a.destroy(await a.add('scheduled'));
    await a.doSync();
    await b.doSync();
    expect(await b.db.query('encryptbox'), isEmpty);
  });

  test('PIN, name and avatar follow the user to another device', () async {
    final user = newUser();
    final a = await Device.create();
    await a.signIn(user);
    await a.setPin('1234567');
    await a.change(
      'name',
      () => locator<UserModel>().modifyName(
        id: 1,
        firstname: 'Zoë',
        lastname: 'Lefèvre',
      ),
    );
    final picture = img.Image(width: 900, height: 600)
      ..clear(img.ColorRgb8(200, 30, 60));
    await a.change('avatar', () => a.avatar.saveFromBytes(img.encodePng(picture)));
    await a.doSync();

    final b = await Device.create();
    expect(await b.opensWith('1234567'), isFalse);
    await b.signIn(user);
    var changes = 0;
    final listening = b.sync.pulledSettings.listen((_) => changes++);
    addTearDown(listening.cancel);
    await b.doSync();
    await pumpEventQueue();
    expect(changes, 1);
    expect(await b.opensWith('1234567'), isTrue);
    expect(await b.opensWith('7654321'), isFalse);
    expect(((await b.user()).firstname, (await b.user()).lastname), (
      'Zoë',
      'Lefèvre',
    ));
    expect(await b.avatar.export(), await a.avatar.export());

    // And back.
    await b.setPin('7654321');
    await b.change('avatar', () => b.avatar.writeValue(AvatarStore.defaultAsset));
    await b.doSync();
    await a.doSync();
    expect(await a.opensWith('7654321'), isTrue);
    expect(await a.opensWith('1234567'), isFalse);
    expect(await a.avatar.readValue(), AvatarStore.defaultAsset);
    expect((await a.user()).firstname, 'Zoë');
    expect(changes, 1, reason: 'own changes do not come back as news');
  });

  test('a new device does not replace a chosen name or avatar', () async {
    final user = newUser();
    final a = await Device.create();
    await a.signIn(user);
    final b = await Device.create();
    await b.signIn(user);
    await b.doSync();
    // From before settings were synced.
    await a.user();
    await locator<UserModel>().modifyName(id: 1, firstname: 'Zoë');
    await a.doSync();
    await b.doSync();
    expect((await b.user()).firstname, 'Zoë');
  });

  test('users who share a device keep their own settings', () async {
    final d = await Device.create(localUsers: 2);
    await d.signIn(newUser());
    await d.setPin('1234567');
    await d.doSync();
    await d.signIn(newUser(), localUser: 2);
    await d.doSync();
    expect(await d.opensWith('1234567'), isTrue);
    expect((await locator<UserModel>().getById(2))!.pin, isNull);
  });

  test('a note recycled on a second device can be restored later', () async {
    final user = newUser();
    final a = await Device.create();
    await a.signIn(user);
    await a.add('from A');
    await a.doSync();
    final b = await Device.create();
    await b.signIn(user);
    expect((await b.doSync()).conflicts, 0);
    await b.add('from B');
    await b.doSync();

    final id = await b.idOf('from A');
    await b.recycle(id);
    for (var i = 0; i < 3; i++) {
      expect((await b.doSync()).conflicts, 0);
      expect((await b.recycled()).map((box) => box.id), [id]);
    }
    await b.restore(id);
    await b.doSync();
    await a.doSync();
    expect(await a.notes(), ['from A', 'from B']);
    expect(await b.notes(), ['from A', 'from B']);

    // Deleting forever from the bin still reaches the other device.
    await b.recycle(id);
    await b.doSync();
    await b.destroy(id);
    await b.doSync();
    expect(await b.recycled(), isEmpty);
    await a.doSync();
    expect(await a.db.query('encryptbox'), hasLength(1));
  });

  test('users on different devices do not affect each other', () async {
    final a = await Device.create();
    final b = await Device.create();
    await a.add('A private');
    await b.add('B private');
    await a.signIn(newUser());
    await b.signIn(newUser());
    expect((await a.doSync()).pushed, 1);
    expect((await b.doSync()).pushed, 1);
    await a.doSync();
    expect(await a.notes(), ['A private']);
    expect(await b.notes(), ['B private']);
  });

  test('users sharing a device do not mix', () async {
    final userA = newUser();
    final userB = newUser();
    final shared = await Device.create(localUsers: 2);
    await shared.add('A private', localUser: 1);
    await shared.add('B private', localUser: 2);
    await shared.signIn(userA, localUser: 1);
    await shared.doSync();
    await shared.sync.signOutBackend();
    await shared.signIn(userB, localUser: 2);
    await shared.doSync();
    expect(await shared.notes(localUser: 1), ['A private']);
    expect(await shared.notes(localUser: 2), ['B private']);

    for (final (user, note) in [(userA, 'A private'), (userB, 'B private')]) {
      final fresh = await Device.create();
      await fresh.signIn(user);
      await fresh.doSync();
      expect(await fresh.notes(), [note], reason: user);
    }
  });

  test('notes move to a new account without touching the old one', () async {
    final oldUser = newUser();
    final renamed = newUser();
    final a = await Device.create();
    await a.add('note');
    await a.signIn(oldUser);
    await a.doSync();

    await a.signIn(renamed);
    await a.doSync(); // the server reports that the old id is taken
    await a.doSync(); // pushed again under a new id
    expect(await a.notes(), ['note']);

    for (final user in [oldUser, renamed]) {
      final fresh = await Device.create();
      await fresh.signIn(user);
      await fresh.doSync();
      expect(await fresh.notes(), ['note'], reason: user);
    }
  });

  test('notes synced by an older release are matched, not duplicated',
      () async {
    final user = newUser();
    final a = await Device.create();
    final b = await Device.create();
    final idA = await a.add('old note from A');
    final idB = await b.add('old note from B');
    expect(idA, idB, reason: 'both devices would have used the same remote id');

    // Upload A's note under the id an older release would have given it.
    await a.signIn(user);
    await a.doSync();
    final item = ((await a.api.pullSync())['items'] as List).single as Map;
    await a.api.pushSync([
      {
        ...Map<String, dynamic>.from(item)..remove('userId'),
        'deletedAt': DateTime.now().toUtc().toIso8601String(),
        'updatedAt': DateTime.now().toUtc().toIso8601String(),
      },
      {
        ...Map<String, dynamic>.from(item)..remove('userId'),
        'id': CottonSyncService.legacyRemoteIds(idA).first,
      },
    ]);
    // Make A look like it was just upgraded: no mapping and no sync state.
    await a.db.delete('sync_remote_map');
    final upgraded = Device._(
      a.db,
      a.api,
      CottonSyncService(
        a.api,
        secureStorage: MemorySecureStorage(),
        vault: a.vault,
      ),
      a.vault,
      a._notes,
      a._boxes,
      a._locate,
      a.avatar,
    );
    await upgraded.signIn(user);
    await upgraded.doSync();
    expect(await upgraded.notes(), ['old note from A']);

    await b.signIn(user);
    await b.doSync();
    expect(await b.notes(), ['old note from A', 'old note from B']);
  });

  test('an older note uploaded late reaches a device that already synced',
      () async {
    final user = newUser();
    final a = await Device.create();
    final b = await Device.create();
    await b.add('written offline on B');
    await a.signIn(user);
    await a.add('newer note on A');
    await a.doSync();
    await a.doSync(); // A's cursor is now past B's note
    await b.signIn(user);
    await b.doSync();
    await a.doSync();
    expect(await a.notes(), ['newer note on A', 'written offline on B']);
  });

  test('a device that lost its account key gets synced notes back', () async {
    final user = newUser();
    final a = await Device.create();
    await a.signIn(user);
    await a.add('synced note');
    await a.doSync();
    await a.add('never synced');

    final fresh = NoteKeyVault(secureStorage: MemorySecureStorage());
    await locator.unregister<NoteKeyVault>();
    await locator.unregister<EncryptorService>();
    locator
      ..registerSingleton(fresh)
      ..registerSingleton(EncryptorService());
    final after = Device._(
      a.db,
      a.api,
      CottonSyncService(
        a.api,
        secureStorage: MemorySecureStorage(),
        vault: fresh,
      ),
      fresh,
      CottonRepository(),
      EncryptBoxRepository(),
      () async {}, // the locator was set up above
      a.avatar,
    );
    await after.signIn(user);
    await after.doSync();
    final onServer = (await a.api.pullSync(limit: 100))['items'] as List;
    expect(onServer, hasLength(1), reason: 'the unreadable note stays here');
    await after.add('written afterwards');
    await after.doSync();

    final readable = await CottonRepository().getById(1);
    expect(
      readable.map((n) => n.body),
      unorderedEquals(['synced note', 'written afterwards']),
    );

    final b = await Device.create();
    await b.signIn(user);
    await b.doSync();
    expect(await b.notes(), ['synced note', 'written afterwards']);
  });

  test('changing the account key keeps notes and sync working', () async {
    final user = newUser();
    final a = await Device.create();
    await a.signIn(user);
    await a.add('before');
    await a.vault.rotate(a.db, 1);
    await a.add('after');
    expect(await a.notes(), ['after', 'before']);
    await a.doSync();

    final b = await Device.create();
    await b.signIn(user);
    await b.doSync();
    expect(await b.notes(), ['after', 'before']);
  });

  test('the server stores no plaintext', () async {
    final d = await Device.create();
    await d.signIn(newUser());
    await d.add('PLAINTEXT-MARKER');
    await d.setPin('8642097');
    await d.change(
      'name',
      () => locator<UserModel>().modifyName(id: 1, firstname: 'NAME-MARKER'),
    );
    expect((await d.doSync()).pushed, 1);

    final files = tmp.listSync().whereType<File>().toList();
    expect(files, isNotEmpty);
    for (final file in files) {
      final raw = latin1.decode(await file.readAsBytes());
      expect(raw, isNot(contains('PLAINTEXT-MARKER')));
      expect(raw, isNot(contains('NAME-MARKER')));
      expect(raw, isNot(contains('8642097')));
      expect(raw, isNot(contains(password)));
    }
  });
}

