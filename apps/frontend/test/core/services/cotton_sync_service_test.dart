import 'dart:convert';

import 'package:cotton/core/api/cotton_api_client.dart';
import 'package:cotton/core/exceptions/cotton_exception.dart';
import 'package:cotton/core/services/cotton_sync_service.dart';
import 'package:cotton/core/services/key_envelope_service.dart';
import 'package:cotton/services/note_key_vault.dart';
import 'package:cotton/services/secure_storage.dart';
import 'package:cotton/services/tab_lock.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:uuid/uuid.dart';

const _remoteId = 'remote-1';

/// A note key as older releases stored it.
const _localKey = '[11,12,13,14,15,16,17,18,19,20,21,22,23,24,25,26]';

/// Per-account storage key, as built by CottonSyncService.
String _scoped(String key) =>
    '$key.${const Uuid().v5(Namespace.url.value, 'cotton.account.alice')}';

/// Storage of a device signed in as alice, with the account key unlocked.
FakeSecureStorage _signedInStorage() => FakeSecureStorage()
  ..store.addAll({
    'cotton.backend.accessToken': 'access',
    'cotton.backend.refreshToken': 'refresh',
    'cotton.backend.account': 'alice',
    'cotton.backend.localUserId': '1',
    _scoped('cotton.key.amk.b64'): base64Encode(List.filled(32, 7)),
    _scoped('cotton.key.amk.version'): '1',
    // Already fetched the notes in the recycle bin of other devices.
    _scoped('cotton.sync.binPulled'): '1',
  });

class FakeSecureStorage implements SecureStorage {
  FakeSecureStorage([Map<String, String>? store]) : store = store ?? {};

  /// Browser tabs share one.
  final Map<String, String> store;

  @override
  Future<bool> save(String key, String value) async {
    store[key] = value;
    return true;
  }

  @override
  Future<String?> read(String key) async => store[key];

  @override
  Future<Map<String, dynamic>> query(String passwordHash) async {
    throw UnimplementedError('not needed in sync tests');
  }

  @override
  Future<bool> delete(String key) async {
    store.remove(key);
    return true;
  }
}

/// One lock of each name for every tab, as the browser has.
class _Queue implements TabLock {
  final _last = <String, Future<void>>{};

  @override
  Future<T> run<T>(String name, Future<T> Function() action) {
    final result = (_last[name] ?? Future.value()).then((_) => action());
    _last[name] = result.then((_) {}, onError: (_) {});
    return result;
  }

  @override
  Future<void> settle() async {}
}

Future<Database> _openTestDb() async {
  final db = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
  await db.execute('''
    CREATE TABLE encryptbox (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      algorithm TEXT NOT NULL,
      userId INTEGER NOT NULL,
      codecrypt INTEGER NOT NULL,
      cipherText TEXT NOT NULL,
      nonce TEXT NOT NULL,
      mac TEXT NOT NULL,
      secretKey TEXT NOT NULL,
      wrappedKey TEXT,
      latestDecryptionAt TEXT,
      scheduleAt TEXT,
      deletedAt TEXT,
      reminderEnabled INTEGER NOT NULL DEFAULT 1,
      updatedAt TEXT
    )
  ''');
  await db.execute('''
    CREATE TABLE sync_outbox (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      entity TEXT NOT NULL,
      local_id INTEGER,
      remote_id TEXT NOT NULL,
      op TEXT NOT NULL,
      updated_at TEXT NOT NULL,
      deleted_at TEXT,
      payload_json TEXT NOT NULL,
      attempt_count INTEGER NOT NULL DEFAULT 0,
      last_error TEXT,
      last_attempt_at TEXT,
      created_at TEXT NOT NULL
    )
  ''');
  await db.execute(
    "CREATE UNIQUE INDEX IF NOT EXISTS idx_sync_outbox_entity_remote_op ON sync_outbox(entity, remote_id, op)",
  );
  await db.execute('''
    CREATE TABLE sync_remote_map (
      remote_id TEXT PRIMARY KEY,
      local_id INTEGER NOT NULL,
      entity TEXT NOT NULL,
      created_at TEXT NOT NULL
    )
  ''');
  await db.insert('sync_remote_map', {
    'remote_id': _remoteId,
    'local_id': 1,
    'entity': 'encryptbox',
    'created_at': '2026-01-01T00:00:00.000Z',
  });
  return db;
}

Map<String, dynamic> _localRow({
  required int id,
  String secretKey = _localKey,
  String updatedAt = '2026-01-01T00:00:00.000Z',
  String? deletedAt,
  List<int> cipherText = const [1, 2, 3],
}) {
  return {
    'id': id,
    'algorithm': 'xchacha20',
    'userId': 1,
    'codecrypt': 1,
    'cipherText': jsonEncode(cipherText),
    'nonce': jsonEncode([9, 9]),
    'mac': jsonEncode([8, 8]),
    'secretKey': secretKey,
    'latestDecryptionAt': null,
    'scheduleAt': null,
    'deletedAt': deletedAt,
    'reminderEnabled': 1,
    'updatedAt': updatedAt,
  };
}

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  group('CottonSyncService', () {
    test('signInOrRegisterBackend does not sign in with a wrong password', () async {
      var loginCalls = 0;
      var registerCalls = 0;
      final client = MockClient((request) async {
        if (request.url.path == '/api/auth/login') {
          loginCalls++;
          return http.Response(
            jsonEncode({'error': 'invalid_credentials'}),
            401,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.url.path == '/api/auth/register') {
          registerCalls++;
          return http.Response(
            jsonEncode({'error': 'Username already exists'}),
            409,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('not found', 404);
      });

      final api = CottonApiClient(client: client, baseUrl: 'http://localhost:3000');
      final storage = FakeSecureStorage();
      final service = CottonSyncService(
        api,
        secureStorage: storage,
        vault: NoteKeyVault(secureStorage: storage),
      );

      final ok = await service.signInOrRegisterBackend(
        username: 'alice',
        password: 'wrong',
        localUserId: 1,
      );

      expect(ok, isFalse);
      expect(loginCalls, 1);
      expect(registerCalls, 1, reason: '409 tells a wrong password from an unknown user');
      expect(storage.store.containsKey('cotton.backend.accessToken'), isFalse);
    });

    group('signInExistingBackend (account not on this device)', () {
      CottonSyncService serviceAnswering(
        int status,
        List<String> paths, [
        String? code,
      ]) {
        final client = MockClient((request) async {
          paths.add(request.url.path);
          return http.Response(
            jsonEncode({'error': 'x', 'code': ?code}),
            status,
            headers: {'content-type': 'application/json'},
          );
        });
        return CottonSyncService(
          CottonApiClient(client: client, baseUrl: 'http://localhost:3000'),
          secureStorage: FakeSecureStorage(),
          vault: NoteKeyVault(secureStorage: FakeSecureStorage()),
        );
      }

      Matcher authError(String code) =>
          throwsA(isA<AuthException>().having((e) => e.code, 'code', code));

      test('reports wrong credentials and never registers', () async {
        final paths = <String>[];
        await expectLater(
          serviceAnswering(401, paths)
              .signInExistingBackend(username: 'alice', password: 'wrong'),
          authError('auth.invalid_credentials'),
        );
        expect(paths, ['/api/auth/login']);
      });

      test('registerBackend reports refusals and tolerates an outage', () async {
        Future<bool> register(int status) => serviceAnswering(status, [])
            .registerBackend(
              username: 'a@example.com',
              password: 'password123',
              onVerificationNeeded: (_) => fail('no code was sent'),
            );

        await expectLater(register(409), authError('auth.email_taken'));
        await expectLater(register(429), authError('auth.register_refused'));
        expect(await register(503), isFalse);
      });

      test('says when an account was disabled', () async {
        await expectLater(
          serviceAnswering(403, [], 'account_disabled')
              .signInExistingBackend(username: 'alice', password: 'secret'),
          authError('auth.account_disabled'),
        );
      });

      test('reports a server failure separately', () async {
        await expectLater(
          serviceAnswering(503, [])
              .signInExistingBackend(username: 'alice', password: 'secret'),
          authError('auth.backend_failed'),
        );
      });
    });

    test('signInOrRegisterBackend logs in again when the account appears during registration', () async {
      var loginCalls = 0;
      var registerCalls = 0;
      final client = MockClient((request) async {
        if (request.url.path == '/api/auth/login') {
          loginCalls++;
          if (loginCalls == 1) {
            return http.Response(
              jsonEncode({'error': 'user_not_found', 'code': 'USER_NOT_FOUND'}),
              404,
              headers: {'content-type': 'application/json'},
            );
          }
          return http.Response(
            jsonEncode({
              'accessToken': 'access-2',
              'refreshToken': 'refresh-2',
              'session': {'id': 's2'},
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.url.path == '/api/auth/register') {
          registerCalls++;
          return http.Response(
            jsonEncode({'error': 'conflict'}),
            409,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('not found', 404);
      });

      final api = CottonApiClient(client: client, baseUrl: 'http://localhost:3000');
      final storage = FakeSecureStorage();
      final service = CottonSyncService(
        api,
        secureStorage: storage,
        vault: NoteKeyVault(secureStorage: storage),
      );

      final ok = await service.signInOrRegisterBackend(
        username: 'alice',
        password: 'pw',
        localUserId: 1,
      );

      expect(ok, isTrue);
      expect(loginCalls, 2);
      expect(registerCalls, 1);
      expect(storage.store['cotton.backend.accessToken'], 'access-2');
      expect(storage.store['cotton.backend.refreshToken'], 'refresh-2');
    });

    test('a schedule is sent with its zone, also from older versions', () async {
      final db = await _openTestDb();
      addTearDown(db.close);
      final storage = _signedInStorage();
      final vault = NoteKeyVault(secureStorage: storage);
      await db.insert('encryptbox', {
        ..._localRow(id: 1),
        'scheduleAt': '2026-02-03T15:30:00.000',
      });
      final pushed = <Map<String, dynamic>>[];
      final service = CottonSyncService(
        CottonApiClient(
          baseUrl: 'http://localhost:3000',
          client: MockClient((request) async {
            if (request.url.path == '/v1/sync/push') {
              final body = jsonDecode(request.body) as Map<String, dynamic>;
              pushed.addAll((body['items'] as List).cast());
            }
            return http.Response(jsonEncode({'items': <Object>[]}), 200);
          }),
        ),
        secureStorage: storage,
        vault: vault,
      );
      await service.syncNow(db);
      expect(
        pushed.single['scheduleAt'],
        DateTime(2026, 2, 3, 15, 30).toUtc().toIso8601String(),
      );
    });

    group('several browser tabs', () {
      late Map<String, String> browser;
      late Set<String> used;
      late int issued;
      late bool revoked;

      setUp(() {
        browser = _signedInStorage().store;
        used = {};
        issued = 0;
        revoked = false;
      });

      /// Like the backend: every access token has run out, and a refresh token
      /// that is used twice ends the session.
      Future<http.Response> backend(http.Request request) async {
        if (request.url.path == '/api/auth/refresh') {
          final token = (jsonDecode(request.body) as Map)['refreshToken'] as String;
          if (!used.add(token)) revoked = true;
          if (revoked) return http.Response('{}', 401);
          issued++;
          return http.Response(
            jsonEncode({
              'accessToken': 'access-$issued',
              'refreshToken': 'refresh-$issued',
            }),
            200,
          );
        }
        final ok = !revoked &&
            issued > 0 &&
            request.headers['authorization'] == 'Bearer access-$issued';
        if (!ok) return http.Response('{}', 401);
        return http.Response(jsonEncode({'items': <Object>[]}), 200);
      }

      CottonSyncService tab(TabLock lock) {
        final storage = FakeSecureStorage(browser);
        return CottonSyncService(
          CottonApiClient(
            client: MockClient(backend),
            baseUrl: 'http://localhost:3000',
          ),
          secureStorage: storage,
          vault: NoteKeyVault(secureStorage: storage),
          tabLock: lock,
        );
      }

      test('share one refresh and stay signed in', () async {
        final db = await _openTestDb();
        addTearDown(db.close);
        final lock = _Queue();
        final tabs = [for (var i = 0; i < 3; i++) tab(lock)];
        // Loaded before any of them refreshes, as when a browser starts.
        await Future.wait(tabs.map((t) => t.restoreSession()));
        final results = await Future.wait(tabs.map((t) => t.syncNow(db)));
        expect(results.map((r) => r.ok), everyElement(isTrue));
        expect(revoked, isFalse);
        expect(browser['cotton.backend.refreshToken'], 'refresh-$issued');
      });

      test('a tab with old tokens takes over the new ones', () async {
        final service = tab(_Queue());
        await service.restoreSession();
        issued = 1;
        used.add('refresh');
        browser['cotton.backend.accessToken'] = 'access-1';
        browser['cotton.backend.refreshToken'] = 'refresh-1';
        await service.ensureKeyEnvelope(password: 'pw');
        expect(revoked, isFalse);
        expect(issued, 1, reason: 'no second refresh');
      });

      test('new tokens are saved before the sync goes on', () async {
        final db = await _openTestDb();
        addTearDown(db.close);
        String? savedAtPull;
        final storage = FakeSecureStorage(browser);
        final service = CottonSyncService(
          CottonApiClient(
            baseUrl: 'http://localhost:3000',
            client: MockClient((request) async {
              final response = await backend(request);
              if (response.statusCode == 200 && request.url.path.contains('pull')) {
                savedAtPull = browser['cotton.backend.refreshToken'];
              }
              return response;
            }),
          ),
          secureStorage: storage,
          vault: NoteKeyVault(secureStorage: storage),
        );
        await service.syncNow(db);
        // Closing the page now must not lose the only token that still works.
        expect(savedAtPull, 'refresh-1');
      });

      test('a tab does not take over the session of another account', () async {
        final service = tab(_Queue());
        await service.restoreSession();
        browser['cotton.backend.account'] = 'bob';
        browser['cotton.backend.refreshToken'] = 'refresh-bob';
        await service.ensureKeyEnvelope(password: 'pw');
        expect(used, isEmpty);
        expect(browser['cotton.backend.refreshToken'], 'refresh-bob');
      });
    });

    test('does not sync while the account key is locked', () async {
      final db = await _openTestDb();
      addTearDown(() async => db.close());
      final storage = _signedInStorage()
        ..store.remove(_scoped('cotton.key.amk.b64'));
      var calls = 0;
      final client = MockClient((request) async {
        calls++;
        return http.Response('{}', 200);
      });

      final api = CottonApiClient(client: client, baseUrl: 'http://localhost:3000');
      final result = await CottonSyncService(
        api,
        secureStorage: storage,
        vault: NoteKeyVault(secureStorage: storage),
      ).syncNow(db);
      expect(result.skipped, isTrue);
      expect(result.error, isNotNull);
      expect(calls, 0, reason: 'pulled notes would be skipped for good');
    });

    test('pull apply preserves local secretKey and applies tombstone/conflict metadata', () async {
      final db = await _openTestDb();
      addTearDown(() async => db.close());
      await db.insert('encryptbox', _localRow(id: 1, secretKey: _localKey));

      final storage = _signedInStorage();

      final client = MockClient((request) async {
        if (request.url.path == '/v1/sync/pull') {
          return http.Response(
            jsonEncode({
              'items': [
                {
                  'id': _remoteId,
                  'algorithm': 'xchacha20',
                  'codecrypt': 1,
                  'cipherText': [7, 7, 7],
                  'nonce': [1, 1],
                  'mac': [2, 2],
                  'deletedAt': '2026-02-01T00:00:00.000Z',
                  'reminderEnabled': false,
                  'updatedAt': '2026-02-01T00:00:01.000Z',
                }
              ],
              'nextSince': '2026-02-01T00:00:00.000Z',
              'hasMore': false,
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.url.path == '/v1/sync/push') {
          return http.Response(
            jsonEncode({'accepted': <Object>[], 'conflicts': <Object>[]}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('not found', 404);
      });

      final api = CottonApiClient(client: client, baseUrl: 'http://localhost:3000');
      final service = CottonSyncService(
        api,
        secureStorage: storage,
        vault: NoteKeyVault(secureStorage: storage),
      );

      final result = await service.syncNow(db);
      expect(result.ok, isTrue);
      expect(result.pulled, 1);

      // Pull-applied tombstone clears matching outbox and purges the local tombstoned row.
      // The critical invariant is that secretKey was never sent/overwritten by remote payload.
      final rows = await db.query('encryptbox', where: 'id = ?', whereArgs: [1]);
      expect(rows, isEmpty, reason: 'pull-applied tombstone should purge local tombstoned row');
      final outbox = await db.query('sync_outbox');
      expect(outbox, isEmpty);
    });

    test('pull apply preserves local secretKey for non-tombstone updates', () async {
      final db = await _openTestDb();
      addTearDown(() async => db.close());
      await db.insert('encryptbox', _localRow(id: 1, secretKey: _localKey));

      final storage = _signedInStorage();

      final client = MockClient((request) async {
        if (request.url.path == '/v1/sync/pull') {
          return http.Response(
            jsonEncode({
              'items': [
                {
                  'id': _remoteId,
                  'algorithm': 'xchacha20',
                  'codecrypt': 1,
                  'cipherText': [7, 7, 7],
                  'nonce': [1, 1],
                  'mac': [2, 2],
                  'deletedAt': null,
                  'reminderEnabled': false,
                  'updatedAt': '2026-02-01T00:00:00.000Z',
                }
              ],
              'nextSince': '2026-02-01T00:00:00.000Z',
              'hasMore': false,
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.url.path == '/v1/sync/push') {
          return http.Response(
            jsonEncode({'accepted': <Object>[], 'conflicts': <Object>[]}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('not found', 404);
      });

      final api = CottonApiClient(client: client, baseUrl: 'http://localhost:3000');
      final service = CottonSyncService(
        api,
        secureStorage: storage,
        vault: NoteKeyVault(secureStorage: storage),
      );
      var refreshes = 0;
      service.pulledNotes.listen((_) => refreshes++);

      final result = await service.syncNow(db);
      expect(result.ok, isTrue);
      expect(result.pulled, 1);
      expect(refreshes, 1, reason: 'screens reload after a pull');

      final rows = await db.query('encryptbox', where: 'id = ?', whereArgs: [1]);
      expect(rows, hasLength(1));
      final row = rows.single;
      expect(row['secretKey'], _localKey, reason: 'secretKey must never be overwritten by remote');
      expect(row['deletedAt'], isNull);
      expect(row['reminderEnabled'], 0);
      expect(row['cipherText'], jsonEncode([7, 7, 7]));
    });

    test('push does not advance watermark when item is not accepted', () async {
      final db = await _openTestDb();
      addTearDown(() async => db.close());
      await db.insert('encryptbox', _localRow(id: 1, secretKey: _localKey, updatedAt: '2026-03-01T00:00:00.000Z'));

      final storage = _signedInStorage();

      var pushCalls = 0;
      final client = MockClient((request) async {
        if (request.url.path == '/v1/sync/pull') {
          return http.Response(
            jsonEncode({'items': <Object>[], 'nextSince': '2026-03-01T00:00:00.000Z', 'hasMore': false}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.url.path == '/v1/sync/push') {
          pushCalls++;
          // Simulate server accepting nothing (failure/unaccepted).
          return http.Response(
            jsonEncode({'accepted': <Object>[], 'conflicts': <Object>[]}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('not found', 404);
      });

      final api = CottonApiClient(client: client, baseUrl: 'http://localhost:3000');
      final service = CottonSyncService(
        api,
        secureStorage: storage,
        vault: NoteKeyVault(secureStorage: storage),
      );

      final result = await service.syncNow(db);
      expect(result.ok, isTrue);
      expect(pushCalls, 1);
      expect(result.pushed, 0);
      expect(storage.store.containsKey(_scoped('cotton.sync.lastPushAt')), isFalse,
          reason: 'failed/unaccepted push must not advance watermark');

      // Next sync should attempt push again.
      final result2 = await service.syncNow(db);
      expect(result2.ok, isTrue);
      expect(pushCalls, 2, reason: 'item should still be pending for push');
    });

    test('conflict apply is server-authoritative but preserves local secretKey', () async {
      final db = await _openTestDb();
      addTearDown(() async => db.close());
      await db.insert(
        'encryptbox',
        _localRow(
          id: 1,
          secretKey: _localKey,
          updatedAt: '2026-03-01T00:00:00.000Z',
          cipherText: const [1, 1, 1],
        ),
      );

      final storage = _signedInStorage();

      final client = MockClient((request) async {
        if (request.url.path == '/v1/sync/pull') {
          return http.Response(
            jsonEncode({'items': <Object>[], 'nextSince': '2026-03-01T00:00:00.000Z', 'hasMore': false}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.url.path == '/v1/sync/push') {
          return http.Response(
            jsonEncode({
              'accepted': <Object>[],
              'conflicts': [
                {
                  'id': _remoteId,
                  'server': {
                    'id': _remoteId,
                    'algorithm': 'xchacha20',
                    'codecrypt': 1,
                    'cipherText': [9, 9, 9],
                    'nonce': [3, 3],
                    'mac': [4, 4],
                    'deletedAt': null,
                    'reminderEnabled': true,
                    'updatedAt': '2026-03-02T00:00:00.000Z',
                  },
                }
              ],
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('not found', 404);
      });

      final api = CottonApiClient(client: client, baseUrl: 'http://localhost:3000');
      final service = CottonSyncService(
        api,
        secureStorage: storage,
        vault: NoteKeyVault(secureStorage: storage),
      );

      final result = await service.syncNow(db);
      expect(result.ok, isTrue);
      expect(result.conflicts, 1);

      final rows = await db.query('encryptbox', where: 'id = ?', whereArgs: [1]);
      final row = rows.single;
      expect(row['secretKey'], _localKey, reason: 'conflict apply must not overwrite secretKey');
      expect(row['cipherText'], jsonEncode([9, 9, 9]));
      expect(row['updatedAt'], '2026-03-02T00:00:00.000Z');
      // Conflict item was not accepted; watermark must not advance.
      expect(storage.store.containsKey(_scoped('cotton.sync.lastPushAt')), isFalse);
    });

    test('pull persists composite cursor and resumes with sinceId/cursor', () async {
      final db = await _openTestDb();
      addTearDown(() async => db.close());
      await db.insert('encryptbox', _localRow(id: 1, secretKey: _localKey));

      final storage = _signedInStorage();

      final pullRequests = <Uri>[];
      var pullCall = 0;
      final client = MockClient((request) async {
        if (request.url.path == '/v1/sync/pull') {
          pullRequests.add(request.url);
          pullCall++;
          if (pullCall == 1) {
            return http.Response(
              jsonEncode({
                'items': [
                  {
                    'id': _remoteId,
                    'algorithm': 'xchacha20',
                    'codecrypt': 1,
                    'cipherText': [5, 5, 5],
                    'nonce': [1, 1],
                    'mac': [2, 2],
                    'deletedAt': null,
                    'reminderEnabled': true,
                    'updatedAt': '2026-04-01T00:00:00.000Z',
                  }
                ],
                'nextSince': '2026-04-01T00:00:00.000Z',
                'nextId': _remoteId,
                'nextCursor': 'opaque-cursor-1',
                'hasMore': false,
              }),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          // Second sync should resume from stored composite cursor.
          return http.Response(
            jsonEncode({
              'items': <Object>[],
              'nextSince': request.url.queryParameters['since'],
              'nextId': request.url.queryParameters['sinceId'],
              'nextCursor': request.url.queryParameters['cursor'],
              'hasMore': false,
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.url.path == '/v1/sync/push') {
          return http.Response(
            jsonEncode({'accepted': <Object>[], 'conflicts': <Object>[]}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('not found', 404);
      });

      final api = CottonApiClient(client: client, baseUrl: 'http://localhost:3000');
      final service = CottonSyncService(
        api,
        secureStorage: storage,
        vault: NoteKeyVault(secureStorage: storage),
      );

      final first = await service.syncNow(db);
      expect(first.ok, isTrue);
      expect(first.pulled, 1);
      expect(storage.store[_scoped('cotton.sync.cursorSince')], '2026-04-01T00:00:00.000Z');
      expect(storage.store[_scoped('cotton.sync.cursorSinceId')], _remoteId);
      expect(storage.store[_scoped('cotton.sync.cursor')], 'opaque-cursor-1');

      final second = await service.syncNow(db);
      expect(second.ok, isTrue);
      expect(pullRequests.length, 2);
      final resumed = pullRequests[1].queryParameters;
      expect(resumed['since'], '2026-04-01T00:00:00.000Z');
      expect(resumed['sinceId'], _remoteId);
      expect(resumed['cursor'], 'opaque-cursor-1');
    });

    test('pull keeps legacy since-only cursor fallback when sinceId is absent', () async {
      final db = await _openTestDb();
      addTearDown(() async => db.close());

      final storage = _signedInStorage();
      storage.store[_scoped('cotton.sync.cursorSince')] = '2026-05-01T00:00:00.000Z';

      final pullRequests = <Uri>[];
      final client = MockClient((request) async {
        if (request.url.path == '/v1/sync/pull') {
          pullRequests.add(request.url);
          return http.Response(
            jsonEncode({
              'items': <Object>[],
              'nextSince': '2026-05-01T00:00:00.000Z',
              'hasMore': false,
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.url.path == '/v1/sync/push') {
          return http.Response(
            jsonEncode({'accepted': <Object>[], 'conflicts': <Object>[]}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('not found', 404);
      });

      final api = CottonApiClient(client: client, baseUrl: 'http://localhost:3000');
      final service = CottonSyncService(
        api,
        secureStorage: storage,
        vault: NoteKeyVault(secureStorage: storage),
      );

      final result = await service.syncNow(db);
      expect(result.ok, isTrue);
      expect(pullRequests, hasLength(1));
      expect(pullRequests.single.queryParameters['since'], '2026-05-01T00:00:00.000Z');
      expect(pullRequests.single.queryParameters.containsKey('sinceId'), isFalse);
      expect(pullRequests.single.queryParameters.containsKey('cursor'), isFalse);
    });
    test('destroy outbox is pushed, cleared on acceptance, and local tombstone row purged', () async {
      final db = await _openTestDb();
      addTearDown(() async => db.close());
      await db.insert('encryptbox', _localRow(id: 1, secretKey: _localKey, updatedAt: '2026-03-01T00:00:00.000Z', deletedAt: '2026-03-01T00:00:00.000Z'));

      final storage = _signedInStorage();

      final pushedPayloads = <Map<String, dynamic>>[];
      final client = MockClient((request) async {
        if (request.url.path == '/v1/sync/pull') {
          return http.Response(
            jsonEncode({'items': <Object>[], 'nextSince': '2026-03-01T00:00:00.000Z', 'hasMore': false}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.url.path == '/v1/sync/push') {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          final items = (body['items'] as List).cast<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
          pushedPayloads.addAll(items);
          final accepted = items
              .map((e) => {'id': e['id'], 'updatedAt': e['updatedAt']})
              .toList();
          return http.Response(
            jsonEncode({'accepted': accepted, 'conflicts': <Object>[]}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('not found', 404);
      });

      final api = CottonApiClient(client: client, baseUrl: 'http://localhost:3000');
      final service = CottonSyncService(
        api,
        secureStorage: storage,
        vault: NoteKeyVault(secureStorage: storage),
      );

      await db.insert('sync_outbox', {
        'entity': 'encryptbox',
        'local_id': 1,
        'remote_id': _remoteId,
        'op': 'destroy',
        'updated_at': '2026-03-01T00:00:00.000Z',
        'deleted_at': '2026-03-01T00:00:00.000Z',
        'payload_json': jsonEncode({
          'id': _remoteId,
          'algorithm': 'xchacha20',
          'codecrypt': 1,
          'cipherText': [1, 2, 3],
          'nonce': [9, 9],
          'mac': [8, 8],
          'latestDecryptionAt': null,
          'scheduleAt': null,
          'deletedAt': '2026-03-01T00:00:00.000Z',
          'reminderEnabled': true,
          'updatedAt': '2026-03-01T00:00:00.000Z',
        }),
        'attempt_count': 0,
        'last_error': null,
        'last_attempt_at': null,
        'created_at': '2026-03-01T00:00:00.000Z',
      });

      final result = await service.syncNow(db);
      expect(result.ok, isTrue);
      expect(pushedPayloads, hasLength(1));
      expect(pushedPayloads.single['id'], _remoteId);
      expect(pushedPayloads.single['deletedAt'], '2026-03-01T00:00:00.000Z');
      expect(pushedPayloads.single.containsKey('secretKey'), isFalse);

      final rows = await db.query('encryptbox', where: 'id = ?', whereArgs: [1]);
      expect(rows, isEmpty, reason: 'local tombstone row should be purged only after ACK');

      final outbox = await db.query('sync_outbox');
      expect(outbox, isEmpty, reason: 'outbox entry must be cleared after ACK');
    });

    test('pull tombstone clears matching destroy outbox and purges local row', () async {
      final db = await _openTestDb();
      addTearDown(() async => db.close());
      await db.insert('encryptbox', _localRow(id: 1, secretKey: _localKey, updatedAt: '2026-03-01T00:00:00.000Z', deletedAt: '2026-03-01T00:00:00.000Z'));

      final storage = _signedInStorage();

      final client = MockClient((request) async {
        if (request.url.path == '/v1/sync/pull') {
          return http.Response(
            jsonEncode({
              'items': [
                {
                  'id': _remoteId,
                  'algorithm': 'xchacha20',
                  'codecrypt': 1,
                  'cipherText': [1, 2, 3],
                  'nonce': [9, 9],
                  'mac': [8, 8],
                  'deletedAt': '2026-03-02T00:00:00.000Z',
                  'reminderEnabled': true,
                  'updatedAt': '2026-03-02T00:00:01.000Z',
                }
              ],
              'nextSince': '2026-03-02T00:00:00.000Z',
              'hasMore': false,
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.url.path == '/v1/sync/push') {
          return http.Response(
            jsonEncode({'accepted': <Object>[], 'conflicts': <Object>[]}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('not found', 404);
      });

      final api = CottonApiClient(client: client, baseUrl: 'http://localhost:3000');
      final service = CottonSyncService(
        api,
        secureStorage: storage,
        vault: NoteKeyVault(secureStorage: storage),
      );
      await db.insert('sync_outbox', {
        'entity': 'encryptbox',
        'local_id': 1,
        'remote_id': _remoteId,
        'op': 'destroy',
        'updated_at': '2026-03-01T00:00:00.000Z',
        'deleted_at': '2026-03-01T00:00:00.000Z',
        'payload_json': jsonEncode({'id': _remoteId, 'updatedAt': '2026-03-01T00:00:00.000Z', 'deletedAt': '2026-03-01T00:00:00.000Z', 'algorithm': 'xchacha20', 'codecrypt': 1, 'cipherText': [1,2,3], 'nonce': [9,9], 'mac': [8,8], 'latestDecryptionAt': null, 'scheduleAt': null, 'reminderEnabled': true}),
        'attempt_count': 2,
        'last_error': 'push_not_accepted',
        'last_attempt_at': '2026-03-01T00:00:00.000Z',
        'created_at': '2026-03-01T00:00:00.000Z',
      });

      final result = await service.syncNow(db);
      expect(result.ok, isTrue);
      expect(result.pulled, 1);

      final rows = await db.query('encryptbox', where: 'id = ?', whereArgs: [1]);
      expect(rows, isEmpty, reason: 'pulled tombstone should clear local tombstoned row');
      final outbox = await db.query('sync_outbox');
      expect(outbox, isEmpty);
    });

    test('stale destroy outbox is not pushed when local row was restored', () async {
      final db = await _openTestDb();
      addTearDown(() async => db.close());
      // Restored local row: deletedAt null, newer updatedAt.
      await db.insert('encryptbox', _localRow(id: 1, secretKey: _localKey, updatedAt: '2026-03-05T00:00:00.000Z', deletedAt: null));

      final storage = _signedInStorage();

      final pushedPayloads = <Map<String, dynamic>>[];
      final client = MockClient((request) async {
        if (request.url.path == '/v1/sync/pull') {
          return http.Response(
            jsonEncode({'items': <Object>[], 'nextSince': '2026-03-05T00:00:00.000Z', 'hasMore': false}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.url.path == '/v1/sync/push') {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          final items = (body['items'] as List).cast<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
          pushedPayloads.addAll(items);
          return http.Response(
            jsonEncode({
              'accepted': items.map((e) => {'id': e['id'], 'updatedAt': e['updatedAt']}).toList(),
              'conflicts': <Object>[],
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('not found', 404);
      });

      final api = CottonApiClient(client: client, baseUrl: 'http://localhost:3000');
      final service = CottonSyncService(
        api,
        secureStorage: storage,
        vault: NoteKeyVault(secureStorage: storage),
      );

      // Stale destroy outbox (older than restore).
      await db.insert('sync_outbox', {
        'entity': 'encryptbox',
        'local_id': 1,
        'remote_id': _remoteId,
        'op': 'destroy',
        'updated_at': '2026-03-01T00:00:00.000Z',
        'deleted_at': '2026-03-01T00:00:00.000Z',
        'payload_json': jsonEncode({
          'id': _remoteId,
          'algorithm': 'xchacha20',
          'codecrypt': 1,
          'cipherText': [1, 2, 3],
          'nonce': [9, 9],
          'mac': [8, 8],
          'latestDecryptionAt': null,
          'scheduleAt': null,
          'deletedAt': '2026-03-01T00:00:00.000Z',
          'reminderEnabled': true,
          'updatedAt': '2026-03-01T00:00:00.000Z',
        }),
        'attempt_count': 0,
        'last_error': null,
        'last_attempt_at': null,
        'created_at': '2026-03-01T00:00:00.000Z',
      });

      final result = await service.syncNow(db);
      expect(result.ok, isTrue);
      // Should push the restored row (not the stale tombstone) and clear stale outbox.
      expect(pushedPayloads, hasLength(1));
      expect(pushedPayloads.single['deletedAt'], isNull);
      expect(pushedPayloads.single['updatedAt'], '2026-03-05T00:00:00.000Z');

      final outbox = await db.query('sync_outbox');
      expect(outbox, isEmpty, reason: 'stale destroy outbox must be canceled');
      final rows = await db.query('encryptbox', where: 'id = ?', whereArgs: [1]);
      expect(rows, hasLength(1));
      expect(rows.single['deletedAt'], isNull);
    });
  });

  group('a note the server already has', () {
    const at = '2026-03-01T00:00:00.000Z';
    late Database db;
    late FakeSecureStorage storage;
    late int pushes;

    setUp(() async {
      db = await _openTestDb();
      storage = _signedInStorage();
      pushes = 0;
    });
    tearDown(() => db.close());

    /// Syncs with a server that answers every push with its own record.
    Future<CottonSyncResult> sync({
      required String updatedAt,
      String? deletedAt,
      List<int> nonce = const [9, 9],
    }) {
      final client = MockClient((request) async {
        final Object body;
        if (request.url.path == '/v1/sync/pull') {
          body = {'items': <Object>[], 'hasMore': false};
        } else {
          pushes++;
          body = {
            'accepted': <Object>[],
            'conflicts': [
              {
                'id': _remoteId,
                'reason': 'conflict_lww_or_ownership',
                'server': {
                  'id': _remoteId,
                  'algorithm': 'xchacha20',
                  'codecrypt': 1,
                  'cipherText': [1, 2, 3],
                  'nonce': nonce,
                  'mac': [8, 8],
                  'deletedAt': deletedAt ?? updatedAt,
                  'reminderEnabled': true,
                  'updatedAt': updatedAt,
                },
              },
            ],
          };
        }
        return http.Response(
          jsonEncode(body),
          200,
          headers: {'content-type': 'application/json'},
        );
      });
      return CottonSyncService(
        CottonApiClient(client: client, baseUrl: 'http://localhost:3000'),
        secureStorage: storage,
        vault: NoteKeyVault(secureStorage: storage),
      ).syncNow(db);
    }

    Future<void> insertDeleted() => db.insert(
      'encryptbox',
      _localRow(id: 1, updatedAt: at, deletedAt: at),
    );

    test('stays in the recycle bin and is not pushed again', () async {
      await insertDeleted();

      final result = await sync(updatedAt: at);
      await sync(updatedAt: at);

      expect(result.ok, isTrue);
      expect(result.conflicts, 0);
      expect(await db.query('encryptbox'), hasLength(1));
      expect(storage.store[_scoped('cotton.sync.lastPushAt')], at);
      expect(pushes, 1);
    });

    test('is purged when it was to be deleted forever', () async {
      await insertDeleted();
      await db.insert('sync_outbox', {
        'entity': 'encryptbox',
        'local_id': 1,
        'remote_id': _remoteId,
        'op': 'destroy',
        'updated_at': at,
        'deleted_at': at,
        'payload_json': jsonEncode({
          'algorithm': 'xchacha20',
          'codecrypt': 1,
          'cipherText': [1, 2, 3],
          'nonce': [9, 9],
          'mac': [8, 8],
          'deletedAt': at,
          'reminderEnabled': true,
          'updatedAt': at,
        }),
        'created_at': at,
      });

      await sync(updatedAt: at);

      expect(await db.query('encryptbox'), isEmpty);
      expect(await db.query('sync_outbox'), isEmpty);
    });

    test('deleting it forever elsewhere still removes it', () async {
      await insertDeleted();
      final result = await sync(
        deletedAt: at,
        updatedAt: '2026-03-02T00:00:00.000Z',
      );
      expect(result.conflicts, 1);
      expect(await db.query('encryptbox'), isEmpty);
    });

    test('a newer move to the bin elsewhere keeps it there', () async {
      await insertDeleted();
      const newer = '2026-03-02T00:00:00.000Z';
      expect((await sync(updatedAt: newer)).conflicts, 1);
      expect((await db.query('encryptbox')).single['deletedAt'], newer);
    });

    test('other content with the same time is a real conflict', () async {
      await insertDeleted();
      final result = await sync(updatedAt: at, nonce: [5, 5]);
      expect(result.conflicts, 1);
      expect(storage.store, isNot(contains(_scoped('cotton.sync.lastPushAt'))));
    });
  });

  group('note keys', () {
    const noteKey = [
      1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, //
      17, 18, 19, 20, 21, 22, 23, 24, 25, 26, 27, 28, 29, 30, 31, 32,
    ];
    final amk = List.filled(32, 7);
    late Database db;
    late FakeSecureStorage storage;
    late NoteKeyVault vault;
    late List<Map<String, dynamic>> serverNotes;
    late List<Map<String, dynamic>> pushed;
    late List<Uri> pulls;

    /// A note on the server as any release uploads it.
    Future<Map<String, dynamic>> serverNote({
      String updatedAt = '2026-01-01T00:00:00.000Z',
      String? deletedAt,
      String? scheduleAt,
      String? latestDecryptionAt,
      List<int> key = noteKey,
    }) async {
      final wrapped = await KeyEnvelopeService().wrapDek(
        dekBytes: key,
        amkBytes: amk,
      );
      return {
        'id': _remoteId,
        'algorithm': 'Xchacha20',
        'codecrypt': 1,
        'cipherText': [7, 7, 7],
        'nonce': [1, 1],
        'mac': [2, 2],
        'deletedAt': deletedAt,
        'scheduleAt': scheduleAt,
        'latestDecryptionAt': latestDecryptionAt,
        'reminderEnabled': true,
        'updatedAt': updatedAt,
        'dekWrapNonce': wrapped.nonceB64,
        'dekWrapCipherText': wrapped.cipherTextB64,
        'dekWrapMac': wrapped.macB64,
      };
    }

    Future<CottonSyncResult> sync() {
      final client = MockClient((request) async {
        final Object body;
        if (request.url.path == '/v1/sync/pull') {
          pulls.add(request.url);
          final fromStart = !request.url.queryParameters.containsKey('since');
          body = {
            'items': fromStart ? serverNotes : <Object>[],
            'nextSince': '2026-06-01T00:00:00.000Z',
            'hasMore': false,
          };
        } else {
          final items = ((jsonDecode(request.body) as Map)['items'] as List)
              .cast<Map<String, dynamic>>();
          pushed.addAll(items);
          body = {
            'accepted': [
              for (final i in items) {'id': i['id']},
            ],
            'conflicts': <Object>[],
          };
        }
        return http.Response(
          jsonEncode(body),
          200,
          headers: {'content-type': 'application/json'},
        );
      });
      return CottonSyncService(
        CottonApiClient(client: client, baseUrl: 'http://localhost:3000'),
        secureStorage: storage,
        vault: vault,
      ).syncNow(db);
    }

    Future<Map<String, Object?>> row() async =>
        (await db.query('encryptbox')).single;

    /// A local note whose account key no longer exists.
    Future<void> insertUnreadable({
      String updatedAt = '2026-01-01T00:00:00.000Z',
      String? deletedAt,
    }) async {
      final gone = NoteKeyVault(secureStorage: FakeSecureStorage());
      await db.insert('encryptbox', {
        ..._localRow(
          id: 1,
          secretKey: '[]',
          updatedAt: updatedAt,
          deletedAt: deletedAt,
        ),
        'wrappedKey': await gone.wrap(db, 1, noteKey),
      });
      storage.store[_scoped('cotton.sync.cursorSince')] =
          '2026-05-01T00:00:00.000Z';
    }

    setUp(() async {
      db = await _openTestDb();
      storage = _signedInStorage();
      vault = NoteKeyVault(secureStorage: storage);
      serverNotes = [];
      pushed = [];
      pulls = [];
    });
    tearDown(() => db.close());

    test('a pulled note is stored without its readable key', () async {
      await db.delete('sync_remote_map');
      serverNotes = [await serverNote()];

      expect((await sync()).pulled, 1);

      final stored = await row();
      expect(stored['secretKey'], '[]');
      expect(await vault.openRow(stored), noteKey);
    });

    test('a pulled edit replaces the key together with the content', () async {
      await db.insert('encryptbox', _localRow(id: 1));
      serverNotes = [await serverNote(updatedAt: '2026-02-01T00:00:00.000Z')];

      expect((await sync()).pulled, 1);

      final stored = await row();
      expect(stored['cipherText'], '[7,7,7]');
      expect(stored['secretKey'], '[]');
      expect(await vault.openRow(stored), noteKey);
    });

    test('a pushed note carries the key in the form older releases read',
        () async {
      await db.insert('encryptbox', {
        ..._localRow(id: 1, secretKey: '[]'),
        'wrappedKey': await vault.wrap(db, 1, noteKey),
      });

      expect((await sync()).pushed, 1);

      final item = pushed.single;
      final key = await KeyEnvelopeService().unwrapDek(
        wrapped: WrappedBlob(
          nonceB64: item['dekWrapNonce'] as String,
          cipherTextB64: item['dekWrapCipherText'] as String,
          macB64: item['dekWrapMac'] as String,
        ),
        amkBytes: amk,
      );
      expect(key, noteKey);
      expect(item.keys, isNot(contains('wrappedKey')));
      expect(item.keys, isNot(contains('secretKey')));
    });

    test('a note without its key is not pushed over the server copy', () async {
      await insertUnreadable(updatedAt: '2026-07-01T00:00:00.000Z');

      final result = await sync();

      expect(result.ok, isTrue);
      expect(pushed, isEmpty);
    });

    test('a note without its key comes back from the server', () async {
      await insertUnreadable();
      serverNotes = [await serverNote()];

      expect((await sync()).pulled, 1);

      final stored = await row();
      expect(stored['cipherText'], '[7,7,7]');
      expect(await vault.openRow(stored), noteKey);
      expect(stored['updatedAt'], '2026-01-01T00:00:00.000Z');
    });

    test('a deletion made here survives getting the content back', () async {
      await insertUnreadable(
        updatedAt: '2026-03-01T00:00:00.000Z',
        deletedAt: '2026-03-01T00:00:00.000Z',
      );
      serverNotes = [await serverNote()];

      await sync();

      expect(await vault.openRow(await row()), noteKey);
      // Sent as a note in the bin: deleted after its last change.
      final [deletedAt, updatedAt] = [
        for (final key in ['deletedAt', 'updatedAt'])
          DateTime.parse(pushed.single[key] as String),
      ];
      expect(deletedAt.isAfter(updatedAt), isTrue);
    });

    group('deleted on another device', () {
      const at = '2026-02-01T00:00:00.000Z';
      const later = '2026-02-01T00:00:01.000Z';

      Future<List<Map<String, Object?>>> afterPull(
        Map<String, dynamic> note, {
        bool known = true,
      }) async {
        if (known) {
          await db.insert('encryptbox', _localRow(id: 1));
        } else {
          await db.delete('sync_remote_map');
        }
        serverNotes = [note];
        await sync();
        return db.query('encryptbox');
      }

      for (final known in [true, false]) {
        final where = known ? 'a note this device has' : 'an unknown note';
        test('$where goes to the recycle bin', () async {
          // By this release, and by an earlier one.
          final rows = await afterPull(
            await serverNote(updatedAt: at, deletedAt: known ? later : at),
            known: known,
          );
          expect(rows.single['deletedAt'], known ? later : at);
          expect(await vault.openRow(rows.single), noteKey);
        });

        test('$where is gone when deleted forever', () async {
          expect(
            await afterPull(
              await serverNote(updatedAt: later, deletedAt: at),
              known: known,
            ),
            isEmpty,
          );
        });

        test('$where does not come back after an earlier release erased it '
            'on schedule', () async {
          // Opened, or expired without being opened.
          expect(
            await afterPull(
              await serverNote(
                updatedAt: at,
                deletedAt: at,
                scheduleAt: known ? '2026-02-01T00:03:00.000Z' : at,
                latestDecryptionAt: known ? at : null,
              ),
              known: known,
            ),
            isEmpty,
          );
        });
      }

      test('a scheduled note moved to the bin after its time stays there',
          () async {
        final rows = await afterPull(
          await serverNote(updatedAt: at, deletedAt: later, scheduleAt: at),
        );
        expect(rows, hasLength(1));
      });

      test('notes that an earlier release removed here are fetched once',
          () async {
        storage.store
          ..remove(_scoped('cotton.sync.binPulled'))
          ..[_scoped('cotton.sync.cursorSince')] = '2026-05-01T00:00:00.000Z';
        await afterPull(
          await serverNote(updatedAt: at, deletedAt: at),
          known: false,
        );
        expect(await db.query('encryptbox'), hasLength(1));
        await sync();
        expect(pulls, hasLength(2));
        expect(pulls.last.queryParameters, contains('since'));
      });
    });

    test('a note the server cannot restore is asked for only once', () async {
      await insertUnreadable();

      await sync();
      await sync();

      expect(pulls, hasLength(2));
      expect(pulls[0].queryParameters, isNot(contains('since')));
      expect(pulls[1].queryParameters, contains('since'));
    });

    test('a storage that fails stops the sync instead of losing notes',
        () async {
      await db.insert('encryptbox', {
        ..._localRow(id: 1, secretKey: '[]'),
        'wrappedKey': await vault.wrap(db, 1, noteKey),
      });
      final failing = _FailingVaultStorage();
      vault = NoteKeyVault(secureStorage: failing);

      final result = await sync();

      expect(result.ok, isFalse);
      expect(pushed, isEmpty);
      expect(storage.store, isNot(contains(_scoped('cotton.sync.lastPushAt'))));
    });
  });
}

class _FailingVaultStorage extends FakeSecureStorage {
  @override
  Future<String?> read(String key) async => throw StateError('locked');
}
