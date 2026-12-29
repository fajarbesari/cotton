import 'dart:convert';
import 'dart:io';

import 'package:cotton/core/exceptions/cotton_exception.dart';
import 'package:cotton/services/encryptor_service.dart';
import 'package:cotton/services/hive_box_service.dart';
import 'package:cotton/services/note_key_migration.dart';
import 'package:cotton/services/note_key_vault.dart';
import 'package:cotton/services/preferences.dart';
import 'package:cotton/services/sqflite_service.dart';
import 'package:cotton/services/tab_lock.dart';
import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:path/path.dart' as path;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../support/fakes.dart';

/// The key older releases used for every note of every user.
final _oldKey = List.generate(32, (i) => 200 + i % 50);

class _NoBox implements HiveBoxService {
  var compacted = 0;
  @override
  Future<void> compact() async => compacted++;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// The storage shared by browser tabs. As in a browser, a tab sees what
/// another one saved only after a moment, here after [_Tab.settle].
class _Browser {
  final storage = <String, String>{};
  Future<void> queue = Future.value();
}

class _Tab extends FakeSecureStorage implements TabLock {
  _Tab(this._browser, {this.locks = true, this.waits = true}) {
    store.addAll(_browser.storage);
  }

  final _Browser _browser;
  final bool locks;
  final bool waits;

  @override
  Future<bool> save(String key, String value) {
    if (!failSaves) _browser.storage[key] = value;
    return super.save(key, value);
  }

  @override
  Future<T> run<T>(String name, Future<T> Function() action) {
    if (!locks) return action();
    final result = _browser.queue.then((_) => action());
    _browser.queue = result.then((_) {}, onError: (_) {});
    return result;
  }

  @override
  Future<void> settle() async {
    if (waits) store.addAll(_browser.storage);
  }
}

void main() {
  late Directory dir;
  late SqfliteService sqflite;
  late Database db;
  late FakeSecureStorage storage;
  late NoteKeyVault vault;
  late FakePreferences prefs;
  late _NoBox box;

  String dbFile() => path.join(dir.path, 'cotton.db');

  /// A database as release 6 left it: notes of two users, each algorithm, a
  /// scheduled note and one in the recycle bin.
  Future<void> createVersion6() async {
    final old = await databaseFactoryFfi.openDatabase(
      dbFile(),
      options: OpenDatabaseOptions(
        version: 6,
        onCreate: (db, _) async {
          await db.execute(
            'CREATE TABLE user (id INTEGER PRIMARY KEY AUTOINCREMENT, login TEXT NOT NULL, firstname TEXT, lastname TEXT , pin TEXT)',
          );
          await db.execute(
            'CREATE TABLE encryptbox (id INTEGER PRIMARY KEY AUTOINCREMENT, algorithm TEXT NOT NULL, userId INTEGER NOT NULL, codecrypt INTEGER NOT NULL, cipherText TEXT NOT NULL, nonce TEXT NOT NULL, mac TEXT NOT NULL, secretKey TEXT NOT NULL, latestDecryptionAt TEXT, scheduleAt TEXT, deletedAt TEXT, reminderEnabled INTEGER NOT NULL DEFAULT 1, updatedAt TEXT, FOREIGN KEY(userId) REFERENCES user(id))',
          );
          await db.execute(
            'CREATE TABLE sync_outbox (id INTEGER PRIMARY KEY AUTOINCREMENT, entity TEXT NOT NULL, local_id INTEGER, remote_id TEXT NOT NULL, op TEXT NOT NULL, updated_at TEXT NOT NULL, deleted_at TEXT, payload_json TEXT NOT NULL, attempt_count INTEGER NOT NULL DEFAULT 0, last_error TEXT, last_attempt_at TEXT, created_at TEXT NOT NULL)',
          );
          await db.execute(
            'CREATE TABLE sync_remote_map (remote_id TEXT PRIMARY KEY, local_id INTEGER NOT NULL, entity TEXT NOT NULL, created_at TEXT NOT NULL)',
          );
        },
      ),
    );
    for (final userId in [1, 2]) {
      await old.insert('user', {'login': 'user$userId'});
      for (final (i, cipher) in CipherX.ciphers.indexed) {
        final key = _oldKey.sublist(0, cipher.secretKeyLength);
        final sealed = await cipher.encryptString(
          'note $i of $userId',
          secretKey: SecretKey(key),
        );
        await old.insert('encryptbox', {
          'algorithm': cipher.name,
          'userId': userId,
          'codecrypt': 1,
          'cipherText': jsonEncode(sealed.cipherText),
          'nonce': jsonEncode(sealed.nonce),
          'mac': jsonEncode(sealed.mac.bytes),
          'secretKey': jsonEncode(key),
          'scheduleAt': i == 1 ? '2030-01-01T00:00:00.000Z' : null,
          'deletedAt': i == 2 ? '2026-01-01T00:00:00.000Z' : null,
          'updatedAt': '2026-01-01T00:00:00.000Z',
        });
      }
    }
    await old.close();
  }

  Future<void> open() async {
    sqflite = SqfliteService();
    db = await sqflite.initialize();
  }

  Future<void> migrate() =>
      migrateNoteKeys(db: db, vault: vault, preferences: prefs, box: box);

  Future<List<Map<String, Object?>>> rows() =>
      db.query('encryptbox', orderBy: 'id');

  /// Every note's text, opened like the app does.
  Future<List<String>> texts([NoteKeyVault? with_]) async => [
    for (final row in await rows())
      await CipherX.fromName(row['algorithm'] as String).decryptString(
        SecretBox(
          List<int>.from(jsonDecode(row['cipherText'] as String) as List),
          nonce: List<int>.from(jsonDecode(row['nonce'] as String) as List),
          mac: Mac(List<int>.from(jsonDecode(row['mac'] as String) as List)),
        ),
        secretKey: SecretKey(await (with_ ?? vault).openRow(row)),
      ),
  ];

  final allTexts = [
    for (final u in [1, 2])
      for (final i in [0, 1, 2]) 'note $i of $u',
  ];

  setUp(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    dir = await Directory.systemTemp.createTemp('cotton_vault');
    await databaseFactoryFfi.setDatabasesPath(dir.path);
    storage = FakeSecureStorage();
    vault = NoteKeyVault(secureStorage: storage);
    box = _NoBox();
    prefs = FakePreferences()
      ..store.addAll({
        EncryptorService.cipherKey: 'AesGcm',
        EncryptorService.oldSecretKeyKey: jsonEncode(_oldKey),
      });
    await createVersion6();
    await open();
  });

  tearDown(() async {
    await db.close();
    await dir.delete(recursive: true);
  });

  group('migration', () {
    test('wraps every key and keeps every note', () async {
      final before = await rows();
      expect(before.map((r) => r['wrappedKey']), everyElement(isNull));

      await migrate();

      final after = await rows();
      expect(await texts(), allTexts);
      expect(after.map((r) => r['secretKey']), everyElement('[]'));
      expect(storage.store.keys, {
        NoteKeyVault.storageKey(1),
        NoteKeyVault.storageKey(2),
      });
      // Nothing else changes, so nothing is pushed again.
      for (final (i, row) in after.indexed) {
        for (final column in row.keys) {
          if (column == 'secretKey' || column == 'wrappedKey') continue;
          expect(row[column], before[i][column], reason: column);
        }
      }
    });

    test('leaves no trace of the old key in the database file', () async {
      final trace = _oldKey.take(16).join(',');
      String contents() => latin1.decode(File(dbFile()).readAsBytesSync());
      expect(contents(), contains(trace));
      await migrate();
      expect(contents(), isNot(contains(trace)));
    });

    test('forgets the old key and moves on from the old default', () async {
      await migrate();
      expect(prefs.store, {EncryptorService.cipherKey: 'Xchacha20'});
      expect(box.compacted, 1);

      // Choosing AES-GCM afterwards is respected.
      prefs.store[EncryptorService.cipherKey] = 'AesGcm';
      await migrate();
      expect(prefs.store[EncryptorService.cipherKey], 'AesGcm');
      expect(box.compacted, 1);
    });

    test('keeps another algorithm that was chosen before', () async {
      prefs.store[EncryptorService.cipherKey] = 'Chacha20';
      await migrate();
      expect(prefs.store[EncryptorService.cipherKey], 'Chacha20');
    });

    for (final (name, breakStorage) in <(String, void Function())>[
      ('cannot be read', () => storage.failReads = true),
      ('refuses to save', () => storage.failSaves = true),
      ('loses what it saved', () => storage.loseSaves = true),
    ]) {
      test('changes nothing when secure storage $name', () async {
        final before = await rows();
        breakStorage();
        await migrate();

        expect(await rows(), before);
        expect(await texts(), allTexts);
        expect(prefs.store, contains(EncryptorService.oldSecretKeyKey));

        storage
          ..failReads = false
          ..failSaves = false
          ..loseSaves = false;
        await migrate();
        expect(await texts(), allTexts);
        expect(prefs.store, isNot(contains(EncryptorService.oldSecretKeyKey)));
      });
    }

    test('goes on where it was interrupted', () async {
      // The second user's last note cannot be written.
      await db.execute(
        'CREATE TRIGGER stop BEFORE UPDATE ON encryptbox WHEN NEW.id = 6 '
        "BEGIN SELECT RAISE(ABORT, 'interrupted'); END",
      );
      await migrate();

      final halfway = await rows();
      expect(halfway.map((r) => r['wrappedKey'] != null), [
        true, true, true, false, false, false, //
      ]);
      expect(await texts(), allTexts);
      expect(prefs.store, contains(EncryptorService.oldSecretKeyKey));

      await db.execute('DROP TRIGGER stop');
      await db.close();
      await open();
      vault = NoteKeyVault(secureStorage: storage);
      await migrate();
      expect(
        (await rows()).map((r) => r['wrappedKey']),
        everyElement(isNotNull),
      );
      expect(await texts(), allTexts);
      expect(prefs.store, isNot(contains(EncryptorService.oldSecretKeyKey)));
    });

    test('an unusable old key does not stop the other notes', () async {
      await db.update('encryptbox', {'secretKey': 'broken'}, where: 'id = 2');
      await migrate();
      final after = await rows();
      expect(after[1]['secretKey'], 'broken');
      expect(
        after.where((r) => r['id'] != 2).map((r) => r['wrappedKey']),
        everyElement(isNotNull),
      );
    });

    test('the old key disappears from the preferences file too', () async {
      Hive.init(dir.path);
      addTearDown(Hive.close);
      final hive = HiveBoxService();
      await hive.insert(EncryptorService.oldSecretKeyKey, jsonEncode(_oldKey));
      await migrateNoteKeys(
        db: db,
        vault: vault,
        preferences: _HivePreferences(hive),
        box: hive,
      );
      await Hive.close();
      final file = dir.listSync().whereType<File>().singleWhere(
        (f) => f.path.endsWith('.hive'),
      );
      expect(
        latin1.decode(file.readAsBytesSync()),
        isNot(contains(_oldKey.take(16).join(','))),
      );
    });
  });

  group('several browser tabs', () {
    late _Browser browser;
    setUp(() => browser = _Browser());

    NoteKeyVault tab({bool locks = true, bool waits = true}) {
      final tab = _Tab(browser, locks: locks, waits: waits);
      return NoteKeyVault(secureStorage: tab, tabLock: tab);
    }

    Future<void> migrateIn(List<NoteKeyVault> tabs) => Future.wait([
      for (final vault in tabs)
        migrateNoteKeys(db: db, vault: vault, preferences: prefs, box: box),
    ]);

    test('that migrate at the same time keep every note', () async {
      await migrateIn([for (var i = 0; i < 4; i++) tab()]);
      expect((await rows()).map((r) => r['secretKey']).toSet(), {'[]'});
      expect(await texts(tab()), allTexts);
    });

    // Shows that the test above can fail, and that both halves are needed.
    for (final (name, locks, waits) in [
      ('the lock', false, true),
      ('waiting for the storage', true, false),
    ]) {
      test('need $name', () async {
        final wrapped = await Future.wait([
          for (var i = 0; i < 4; i++)
            tab(locks: locks, waits: waits).wrap(db, 1, [i]),
        ]);
        final reader = tab();
        await expectLater(
          Future.wait([for (final w in wrapped) reader.unwrap(1, w)]),
          throwsA(isA<NoteKeyUnavailableException>()),
        );
      });
    }

    test('that save their first notes at the same time share one key', () async {
      final wrapped = await Future.wait([
        for (var i = 0; i < 4; i++) tab().wrap(db, 1, [i]),
      ]);
      final reader = tab();
      for (final (i, w) in wrapped.indexed) {
        expect(await reader.unwrap(1, w), [i]);
      }
    });

    test('that change the key at the same time keep every note', () async {
      await migrateIn([tab()]);
      final storages = [for (var i = 0; i < 3; i++) _Tab(browser)];
      final tabs = [
        for (final s in storages) NoteKeyVault(secureStorage: s, tabLock: s),
      ];
      await Future.wait([for (final vault in tabs) vault.rotate(db, 1)]);
      expect(await texts(tab()), allTexts);
      await Future.wait([for (final s in storages) s.settle()]);
      for (final vault in tabs) {
        expect(await texts(vault), allTexts, reason: 'tabs that stay open');
      }
      await tab().prepare(db);
      expect(await texts(tab()), allTexts);
    });

    test('go on after one of them fails', () async {
      final broken = _Tab(browser)..failSaves = true;
      final vault = NoteKeyVault(secureStorage: broken, tabLock: broken);
      await migrateIn([vault, tab()]);
      expect(await texts(tab()), allTexts);
    });
  });

  group('changing the account key', () {
    setUp(migrate);

    test('keeps every note and changes the fingerprint', () async {
      final before = await vault.fingerprint(db, 1);
      final other = await vault.fingerprint(db, 2);
      expect(before, matches(RegExp(r'^([0-9A-F]{4} ){3}[0-9A-F]{4}$')));

      await vault.rotate(db, 1);

      expect(await vault.fingerprint(db, 1), isNot(before));
      expect(await vault.fingerprint(db, 2), other);
      expect(await texts(), allTexts);
      expect(await texts(NoteKeyVault(secureStorage: storage)), allTexts);
    });

    test('drops the old key at the next start', () async {
      final old = Map.of(storage.store);
      await vault.rotate(db, 1);
      await migrate();

      expect(await texts(), allTexts);
      final ring = jsonDecode(storage.store[NoteKeyVault.storageKey(1)]!);
      expect((ring as Map)['keys'], hasLength(1));
      // Someone with the old key and the new database gets nothing.
      final attacker = NoteKeyVault(
        secureStorage: FakeSecureStorage()..store.addAll(old),
      );
      await expectLater(
        attacker.openRow((await rows()).first),
        throwsA(isA<NoteKeyUnavailableException>()),
      );
    });

    test('keeps a note that was being saved meanwhile', () async {
      final wrapped = await vault.wrap(db, 1, [1, 2, 3]);
      await vault.rotate(db, 1);
      await db.update('encryptbox', {'wrappedKey': wrapped}, where: 'id = 1');
      expect(await vault.openRow((await rows()).first), [1, 2, 3]);
      await migrate();
      expect(await vault.openRow((await rows()).first), [1, 2, 3]);
    });

    test('that stops halfway leaves notes readable', () async {
      await db.execute(
        'CREATE TRIGGER stop BEFORE UPDATE ON encryptbox WHEN NEW.id = 3 '
        "BEGIN SELECT RAISE(ABORT, 'interrupted'); END",
      );
      await expectLater(vault.rotate(db, 1), throwsA(anything));
      expect(await texts(NoteKeyVault(secureStorage: storage)), allTexts);
      await db.execute('DROP TRIGGER stop');
      await migrate();
      expect(await texts(NoteKeyVault(secureStorage: storage)), allTexts);
    });

    test('that cannot be saved changes nothing', () async {
      final before = await rows();
      storage.failSaves = true;
      await expectLater(
        vault.rotate(db, 1),
        throwsA(isA<StorageException>()),
      );
      expect(await rows(), before);
      expect(await texts(), allTexts);
    });
  });

  group('a lost account key', () {
    setUp(migrate);

    test('does not open old notes but allows new ones', () async {
      storage.store.clear();
      final fresh = NoteKeyVault(secureStorage: storage);
      final old = (await rows()).first;
      await expectLater(
        fresh.openRow(old),
        throwsA(isA<NoteKeyUnavailableException>()),
      );

      final wrapped = await fresh.wrap(db, 1, [1, 2, 3]);
      expect(await fresh.unwrap(1, wrapped), [1, 2, 3]);
      await expectLater(
        fresh.openRow(old),
        throwsA(isA<NoteKeyUnavailableException>()),
      );
    });

    test('is not assumed when the storage only fails for now', () async {
      storage.failReads = true;
      final fresh = NoteKeyVault(secureStorage: storage);
      final saved = Map.of(storage.store);
      await expectLater(
        fresh.openRow((await rows()).first),
        throwsA(isA<StorageException>()),
      );
      await expectLater(
        fresh.wrap(db, 1, [1]),
        throwsA(isA<StorageException>()),
      );
      expect(storage.store, saved);
      storage.failReads = false;
      expect(await texts(fresh), allTexts);
    });
  });

  test('a key does not open for another user', () async {
    final wrapped = await vault.wrap(db, 1, [1, 2, 3]);
    storage.store[NoteKeyVault.storageKey(2)] =
        storage.store[NoteKeyVault.storageKey(1)]!;
    await expectLater(
      vault.unwrap(2, wrapped),
      throwsA(isA<NoteKeyUnavailableException>()),
    );
  });

  test('keys saved at the same time share one account key', () async {
    final wrapped = await Future.wait([
      for (var i = 0; i < 10; i++) vault.wrap(db, 1, [i]),
    ]);
    final fresh = NoteKeyVault(secureStorage: storage);
    for (final (i, w) in wrapped.indexed) {
      expect(await fresh.unwrap(1, w), [i]);
    }
  });
}

class _HivePreferences implements Preferences {
  _HivePreferences(this._box);
  final HiveBoxService _box;
  @override
  Future<bool> send(String key, String value) => _box.insert(key, value);
  @override
  Future<bool> delete(String key) => _box.delete(key);
  @override
  Future<String?> get(String key) => _box.read(key);
}
