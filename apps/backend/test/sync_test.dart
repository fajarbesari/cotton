import 'package:test/test.dart';

import 'support/test_app.dart';

void main() {
  group('Sync', () {
    late TestApp app;
    late String tokenA;
    late String tokenB;

    setUp(() async {
      app = TestApp.create();
      final a = await app.requestJson('POST', '/api/auth/register', body: {
        'username': 'user_a@example.com',
        'password': 'password123',
      });
      final b = await app.requestJson('POST', '/api/auth/register', body: {
        'username': 'user_b@example.com',
        'password': 'password123',
      });
      tokenA = (a['body'] as Map<String, dynamic>)['accessToken'] as String;
      tokenB = (b['body'] as Map<String, dynamic>)['accessToken'] as String;
    });

    tearDown(() {
      app.close();
    });

    Map<String, Object?> box({
      required String id,
      String algorithm = 'xchacha20poly1305',
      List<int> cipherText = const [1, 2, 3],
      List<int> nonce = const [4, 5, 6],
      List<int> mac = const [7, 8, 9],
      String? updatedAt,
      String? deletedAt,
      bool? reminderEnabled,
    }) {
      return {
        'id': id,
        'algorithm': algorithm,
        'cipherText': cipherText,
        'nonce': nonce,
        'mac': mac,
        if (updatedAt != null) 'updatedAt': updatedAt,
        if (deletedAt != null) 'deletedAt': deletedAt,
        if (reminderEnabled != null) 'reminderEnabled': reminderEnabled,
      };
    }

    test('push accepts valid ciphertext-only payload', () async {
      final res = await app.requestJson(
        'POST',
        '/api/sync/push',
        bearerToken: tokenA,
        body: {
          'items': [
            box(
              id: 'n1',
              updatedAt: '2026-01-01T00:00:00.000Z',
              reminderEnabled: true,
            ),
          ],
        },
      );

      expect(res['status'], 200);
      final body = res['body'] as Map<String, dynamic>;
      expect(body['ok'], isTrue);
      expect((body['accepted'] as List), hasLength(1));
      expect((body['conflicts'] as List), isEmpty);
      expect((body['errors'] as List), isEmpty);
      expect(body['counts'], {
        'received': 1,
        'accepted': 1,
        'conflicts': 0,
        'errors': 0,
      });

      final accepted = (body['accepted'] as List).first as Map<String, dynamic>;
      expect(accepted['id'], 'n1');
      expect(accepted['algorithm'], 'xchacha20poly1305');
      expect(accepted['cipherText'], [1, 2, 3]);
      expect(accepted['nonce'], [4, 5, 6]);
      expect(accepted['mac'], [7, 8, 9]);
      expect(accepted['reminderEnabled'], isTrue);
      expect(accepted['updatedAt'], '2026-01-01T00:00:00.000Z');
      expect(
          accepted['userId'], isA<String>()); // ownership stamped server-side
      expect(accepted.containsKey('secretKey'), isFalse);
      expect(accepted.containsKey('plaintext'), isFalse);
    });

    test('push rejects forbidden fields as per-item errors (ciphertext-only)',
        () async {
      final forbiddenCases = <String, Object?>{
        'secretKey': [1, 2, 3],
        'plaintext': 'hello',
        'note': 'hello',
        'pin': '1234',
        'plainText': 'hello',
        'message': 'hello',
        'key': 'k',
      };

      for (final entry in forbiddenCases.entries) {
        final payload =
            box(id: 'bad-${entry.key}', updatedAt: '2026-01-01T00:00:00.000Z');
        payload[entry.key] = entry.value;

        final res = await app.requestJson(
          'POST',
          '/api/sync/push',
          bearerToken: tokenA,
          body: {
            'items': [payload],
          },
        );

        expect(res['status'], 200, reason: 'forbidden field ${entry.key}');
        final body = res['body'] as Map<String, dynamic>;
        expect(body['ok'], isFalse, reason: 'forbidden field ${entry.key}');
        expect((body['accepted'] as List), isEmpty,
            reason: 'forbidden field ${entry.key}');
        final errors = (body['errors'] as List);
        expect(errors, hasLength(1), reason: 'forbidden field ${entry.key}');
        final err = errors.first as Map<String, dynamic>;
        expect(err['index'], 0);
        expect(err['id'], 'bad-${entry.key}');
        expect(
          err['error'],
          contains('Forbidden fields present'),
          reason: 'forbidden field ${entry.key}',
        );
      }
    });

    test(
        'LWW: newer accepted, older/equal timestamp returns conflict with server record',
        () async {
      // Initial version.
      final first = await app.requestJson(
        'POST',
        '/api/sync/push',
        bearerToken: tokenA,
        body: {
          'items': [
            box(
                id: 'lww1',
                cipherText: [1],
                updatedAt: '2026-01-01T00:00:00.000Z'),
          ],
        },
      );
      expect((first['body'] as Map<String, dynamic>)['ok'], isTrue);

      // Newer update accepted.
      final newer = await app.requestJson(
        'POST',
        '/api/sync/push',
        bearerToken: tokenA,
        body: {
          'items': [
            box(
                id: 'lww1',
                cipherText: [2],
                updatedAt: '2026-01-01T00:00:01.000Z'),
          ],
        },
      );
      final newerBody = newer['body'] as Map<String, dynamic>;
      expect(newerBody['ok'], isTrue);
      expect((newerBody['accepted'] as List), hasLength(1));
      final accepted =
          (newerBody['accepted'] as List).first as Map<String, dynamic>;
      expect(accepted['cipherText'], [2]);
      expect(accepted['updatedAt'], '2026-01-01T00:00:01.000Z');

      // Older timestamp => conflict, server record returned.
      final older = await app.requestJson(
        'POST',
        '/api/sync/push',
        bearerToken: tokenA,
        body: {
          'items': [
            box(
                id: 'lww1',
                cipherText: [9],
                updatedAt: '2026-01-01T00:00:00.500Z'),
          ],
        },
      );
      final olderBody = older['body'] as Map<String, dynamic>;
      expect(olderBody['ok'], isTrue); // no hard errors, but conflict reported
      expect((olderBody['accepted'] as List), isEmpty);
      expect((olderBody['conflicts'] as List), hasLength(1));
      final conflict =
          (olderBody['conflicts'] as List).first as Map<String, dynamic>;
      expect(conflict['id'], 'lww1');
      expect(conflict['reason'], 'conflict_lww_or_ownership');
      final server = conflict['server'] as Map<String, dynamic>;
      expect(server['cipherText'], [2]);
      expect(server['updatedAt'], '2026-01-01T00:00:01.000Z');

      // Equal timestamp => conflict (server wins).
      final equal = await app.requestJson(
        'POST',
        '/api/sync/push',
        bearerToken: tokenA,
        body: {
          'items': [
            box(
                id: 'lww1',
                cipherText: [8],
                updatedAt: '2026-01-01T00:00:01.000Z'),
          ],
        },
      );
      final equalBody = equal['body'] as Map<String, dynamic>;
      expect((equalBody['accepted'] as List), isEmpty);
      expect((equalBody['conflicts'] as List), hasLength(1));
      final eqServer = ((equalBody['conflicts'] as List).first
          as Map<String, dynamic>)['server'] as Map<String, dynamic>;
      expect(eqServer['cipherText'], [2]);
    });

    test(
        'idempotent replay: re-pushing an identical record is accepted (no conflict)',
        () async {
      final payload = box(
        id: 'idem1',
        cipherText: [1, 2, 3],
        updatedAt: '2026-01-01T00:00:00.000Z',
      );

      final first = await app.requestJson(
        'POST',
        '/api/sync/push',
        bearerToken: tokenA,
        body: {
          'items': [payload],
        },
      );
      expect((first['body'] as Map<String, dynamic>)['ok'], isTrue);
      expect(
          ((first['body'] as Map<String, dynamic>)['accepted'] as List).length,
          1);

      // Same record pushed again (e.g. client re-syncs / pushes after pull).
      final replay = await app.requestJson(
        'POST',
        '/api/sync/push',
        bearerToken: tokenA,
        body: {
          'items': [payload],
        },
      );
      final replayBody = replay['body'] as Map<String, dynamic>;
      expect(replayBody['ok'], isTrue);
      expect((replayBody['conflicts'] as List), isEmpty);
      expect((replayBody['errors'] as List), isEmpty);
      expect((replayBody['accepted'] as List), hasLength(1));
      final accepted =
          (replayBody['accepted'] as List).first as Map<String, dynamic>;
      expect(accepted['id'], 'idem1');
      expect(accepted['cipherText'], [1, 2, 3]);
      expect(accepted['updatedAt'], '2026-01-01T00:00:00.000Z');

      // Pull still returns the single record and it was not duplicated/changed.
      final pull =
          await app.requestJson('GET', '/api/sync/pull', bearerToken: tokenA);
      final items = ((pull['body'] as Map<String, dynamic>)['items'] as List)
          .cast<Map<String, dynamic>>();
      expect(items.where((e) => e['id'] == 'idem1'), hasLength(1));
      final pulled = items.firstWhere((e) => e['id'] == 'idem1');
      expect(pulled['cipherText'], [1, 2, 3]);
    });

    test('a record whose key was wrapped again is still the same record',
        () async {
      Map<String, Object?> wrapped(String wrap, {int keyVersion = 1}) => {
            ...box(
              id: 'wrap1',
              updatedAt: '2026-01-01T00:00:00.000Z',
              deletedAt: '2026-01-01T00:00:00.000Z',
            ),
            'keyVersion': keyVersion,
            'dekWrapAlg': 'aes-256-gcm',
            'dekWrapNonce': wrap,
            'dekWrapCipherText': wrap,
            'dekWrapMac': wrap,
          };
      Future<Map<String, dynamic>> push(Map<String, Object?> item) async {
        final res = await app.requestJson(
          'POST',
          '/api/sync/push',
          bearerToken: tokenA,
          body: {
            'items': [item],
          },
        );
        return res['body'] as Map<String, dynamic>;
      }

      await push(wrapped('Zmlyc3Q='));

      final again = await push(wrapped('c2Vjb25k'));
      expect(again['conflicts'], isEmpty);
      final accepted = (again['accepted'] as List).single as Map;
      expect(accepted['dekWrapCipherText'], 'Zmlyc3Q=', reason: 'unchanged');

      // Another account key, or no key at all, is a real difference.
      final rotated = await push(wrapped('c2Vjb25k', keyVersion: 2));
      expect(rotated['conflicts'], hasLength(1));
      final keyless = await push(box(
        id: 'wrap1',
        updatedAt: '2026-01-01T00:00:00.000Z',
        deletedAt: '2026-01-01T00:00:00.000Z',
      ));
      expect(keyless['conflicts'], hasLength(1));
    });

    test('pull then push back same records does not produce conflicts', () async {
      await app.requestJson('POST', '/api/sync/push', bearerToken: tokenA, body: {
        'items': [
          box(id: 'p1', cipherText: [1], updatedAt: '2026-01-01T00:00:00.000Z'),
          box(
            id: 'p2',
            cipherText: [2],
            updatedAt: '2026-01-02T00:00:00.000Z',
            deletedAt: '2026-01-02T00:00:00.000Z',
          ),
        ],
      });

      final pull =
          await app.requestJson('GET', '/api/sync/pull', bearerToken: tokenA);
      final items = ((pull['body'] as Map<String, dynamic>)['items'] as List)
          .cast<Map<String, dynamic>>();

      // Simulate a client that pushes back what it just pulled.
      final pushBack = await app.requestJson(
        'POST',
        '/api/sync/push',
        bearerToken: tokenA,
        body: {'items': items},
      );
      final body = pushBack['body'] as Map<String, dynamic>;
      expect(body['ok'], isTrue);
      expect((body['conflicts'] as List), isEmpty);
      expect((body['errors'] as List), isEmpty);
      expect((body['accepted'] as List), hasLength(2));
    });

    test('ownership: cannot overwrite or read other user\'s records', () async {
      // User A creates record.
      final aPush = await app.requestJson(
        'POST',
        '/api/sync/push',
        bearerToken: tokenA,
        body: {
          'items': [
            box(
                id: 'owned1',
                cipherText: [10],
                updatedAt: '2026-01-01T00:00:00.000Z'),
          ],
        },
      );
      expect((aPush['body'] as Map<String, dynamic>)['ok'], isTrue);

      // User B attempts to overwrite same id with newer timestamp.
      final bPush = await app.requestJson(
        'POST',
        '/api/sync/push',
        bearerToken: tokenB,
        body: {
          'items': [
            box(
                id: 'owned1',
                cipherText: [99],
                updatedAt: '2026-01-02T00:00:00.000Z'),
          ],
        },
      );
      final bBody = bPush['body'] as Map<String, dynamic>;
      expect((bBody['accepted'] as List), isEmpty);
      expect((bBody['conflicts'] as List), hasLength(1));
      final conflict =
          (bBody['conflicts'] as List).first as Map<String, dynamic>;
      expect(conflict['reason'], 'ownership_conflict');
      expect(conflict.containsKey('server'), isFalse,
          reason: "A's record must not be returned to B");

      // User B cannot read A's record.
      final bPull =
          await app.requestJson('GET', '/api/sync/pull', bearerToken: tokenB);
      expect(bPull['status'], 200);
      final bPullBody = bPull['body'] as Map<String, dynamic>;
      expect((bPullBody['items'] as List), isEmpty);

      // User A still sees original.
      final aPull =
          await app.requestJson('GET', '/api/sync/pull', bearerToken: tokenA);
      final aItems = ((aPull['body'] as Map<String, dynamic>)['items'] as List);
      expect(aItems, hasLength(1));
      expect((aItems.first as Map<String, dynamic>)['cipherText'], [10]);
    });

    test('pull returns only caller records and respects since', () async {
      // A has two records at different times.
      await app
          .requestJson('POST', '/api/sync/push', bearerToken: tokenA, body: {
        'items': [
          box(id: 'a1', cipherText: [1], updatedAt: '2026-01-01T00:00:00.000Z'),
          box(id: 'a2', cipherText: [2], updatedAt: '2026-01-02T00:00:00.000Z'),
        ],
      });
      // B has one record.
      await app
          .requestJson('POST', '/api/sync/push', bearerToken: tokenB, body: {
        'items': [
          box(id: 'b1', cipherText: [3], updatedAt: '2026-01-01T12:00:00.000Z'),
        ],
      });

      // Pull without since returns only caller's records.
      final aAll =
          await app.requestJson('GET', '/api/sync/pull', bearerToken: tokenA);
      final aBody = aAll['body'] as Map<String, dynamic>;
      final aItems = (aBody['items'] as List).cast<Map<String, dynamic>>();
      expect(aItems.map((e) => e['id']).toList(), ['a1', 'a2']);
      final latest = aBody['nextSince'] as String;
      expect(aBody['hasMore'], isFalse);
      expect(aBody['limit'], 100);

      final bAll =
          await app.requestJson('GET', '/api/sync/pull', bearerToken: tokenB);
      final bItems = ((bAll['body'] as Map<String, dynamic>)['items'] as List)
          .cast<Map<String, dynamic>>();
      expect(bItems.map((e) => e['id']).toList(), ['b1']);

      // `since` is strict: a page resumes after its own last record.
      final firstPage = await app.requestJson('GET', '/api/sync/pull?limit=1',
          bearerToken: tokenA);
      final first =
          (firstPage['body'] as Map<String, dynamic>)['nextSince'] as String;
      final aSince = await app.requestJson(
        'GET',
        '/api/sync/pull?since=$first',
        bearerToken: tokenA,
      );
      final aSinceItems =
          (((aSince['body'] as Map<String, dynamic>)['items'] as List)
              .cast<Map<String, dynamic>>());
      expect(aSinceItems.map((e) => e['id']).toList(), ['a2']);

      // since equal to latest => nothing.
      final aSinceLatest = await app.requestJson(
        'GET',
        '/api/sync/pull?since=$latest',
        bearerToken: tokenA,
      );
      final aSinceLatestBody = aSinceLatest['body'] as Map<String, dynamic>;
      expect((aSinceLatestBody['items'] as List), isEmpty);
      expect(aSinceLatestBody['hasMore'], isFalse);

      // Invalid since is rejected.
      final badSince = await app.requestJson(
        'GET',
        '/api/sync/pull?since=not-a-date',
        bearerToken: tokenA,
      );
      expect(badSince['status'], 400);
    });

    test('tombstone (deletedAt) syncs via LWW', () async {
      // Create live record.
      await app
          .requestJson('POST', '/api/sync/push', bearerToken: tokenA, body: {
        'items': [
          box(id: 't1', cipherText: [1], updatedAt: '2026-01-01T00:00:00.000Z'),
        ],
      });

      // Tombstone with newer updatedAt is accepted.
      final tombstone = await app.requestJson(
        'POST',
        '/api/sync/push',
        bearerToken: tokenA,
        body: {
          'items': [
            box(
              id: 't1',
              cipherText: [1],
              updatedAt: '2026-01-02T00:00:00.000Z',
              deletedAt: '2026-01-02T00:00:00.000Z',
            ),
          ],
        },
      );
      final tombBody = tombstone['body'] as Map<String, dynamic>;
      expect(tombBody['ok'], isTrue);
      expect((tombBody['accepted'] as List), hasLength(1));
      final accepted =
          (tombBody['accepted'] as List).first as Map<String, dynamic>;
      expect(accepted['deletedAt'], '2026-01-02T00:00:00.000Z');
      expect(accepted['updatedAt'], '2026-01-02T00:00:00.000Z');

      // Pull returns tombstone (current behavior: pull returns changed records incl. deleted).
      final pull =
          await app.requestJson('GET', '/api/sync/pull', bearerToken: tokenA);
      final items = ((pull['body'] as Map<String, dynamic>)['items'] as List)
          .cast<Map<String, dynamic>>();
      expect(items, hasLength(1));
      expect(items.first['id'], 't1');
      expect(items.first['deletedAt'], '2026-01-02T00:00:00.000Z');

      // Older live update must NOT resurrect tombstone.
      final stale = await app.requestJson(
        'POST',
        '/api/sync/push',
        bearerToken: tokenA,
        body: {
          'items': [
            box(
                id: 't1',
                cipherText: [2],
                updatedAt: '2026-01-01T12:00:00.000Z'),
          ],
        },
      );
      final staleBody = stale['body'] as Map<String, dynamic>;
      expect((staleBody['accepted'] as List), isEmpty);
      expect((staleBody['conflicts'] as List), hasLength(1));
      final server = ((staleBody['conflicts'] as List).first
          as Map<String, dynamic>)['server'] as Map<String, dynamic>;
      expect(server['deletedAt'], '2026-01-02T00:00:00.000Z');
      expect(server['cipherText'], [1]);
    });

    test(
        'pull pages deterministically when updatedAt is identical (composite cursor)',
        () async {
      const ts = '2026-01-01T00:00:00.000Z';
      await app
          .requestJson('POST', '/api/sync/push', bearerToken: tokenA, body: {
        'items': [
          box(id: 'a', cipherText: [1], updatedAt: ts),
          box(id: 'b', cipherText: [2], updatedAt: ts),
          box(id: 'c', cipherText: [3], updatedAt: ts),
        ],
      });

      final seenIds = <String>[];
      String? since;
      String? sinceId;
      String? cursor;
      for (var i = 0; i < 5; i++) {
        final params = <String, String>{
          'limit': '1',
          if (cursor != null) 'cursor': cursor,
          // Mix in explicit params on some iterations to ensure both work.
          if (cursor == null && since != null) 'since': since,
          if (cursor == null && sinceId != null) 'sinceId': sinceId,
        };
        final qp = params.entries
            .map((e) => '${e.key}=${Uri.encodeQueryComponent(e.value)}')
            .join('&');
        final res = await app.requestJson('GET', '/api/sync/pull?$qp',
            bearerToken: tokenA);
        expect(res['status'], 200);
        final body = res['body'] as Map<String, dynamic>;
        final items = (body['items'] as List).cast<Map<String, dynamic>>();
        if (items.isEmpty) {
          expect(body['hasMore'], isFalse);
          break;
        }
        expect(items, hasLength(1));
        final item = items.single;
        seenIds.add(item['id'] as String);

        // Response includes composite cursor fields.
        expect(body['nextSince'], isNot(since));
        expect(body['nextId'], item['id']);
        expect(body['nextCursor'], isA<String>());

        since = body['nextSince'] as String?;
        sinceId = body['nextId'] as String?;
        cursor = body['nextCursor'] as String?;
        if (body['hasMore'] != true) break;
      }

      expect(seenIds, ['a', 'b', 'c']);
    });

    test('a change uploaded late is delivered after newer ones', () async {
      Future<Map<String, dynamic>> pull([String query = '']) async =>
          (await app.requestJson('GET', '/api/sync/pull$query',
              bearerToken: tokenA))['body'] as Map<String, dynamic>;
      Future<void> push(Map<String, Object?> item) =>
          app.requestJson('POST', '/api/sync/push', bearerToken: tokenA, body: {
            'items': [item]
          });

      await push(box(id: 'new', updatedAt: '2026-01-02T00:00:00.000Z'));
      final since = (await pull())['nextSince'] as String;
      await push(box(id: 'late', updatedAt: '2026-01-01T00:00:00.000Z'));

      final items = (await pull('?since=$since'))['items'] as List;
      expect(items.map((e) => (e as Map)['id']), ['late']);
      expect((items.single as Map)['updatedAt'], '2026-01-01T00:00:00.000Z',
          reason: 'the edit time still decides conflicts');
    });

    test('composite cursor resumes with explicit sinceId and opaque cursor',
        () async {
      await app
          .requestJson('POST', '/api/sync/push', bearerToken: tokenA, body: {
        'items': [
          box(id: 'a', cipherText: [1], updatedAt: '2026-01-01T00:00:00.000Z'),
          box(id: 'b', cipherText: [2], updatedAt: '2026-01-01T00:00:00.000Z'),
          box(id: 'c', cipherText: [3], updatedAt: '2026-01-01T00:00:01.000Z'),
        ],
      });

      // Resume with explicit since + sinceId, as older clients send them.
      final start = (await app.requestJson('GET', '/api/sync/pull?limit=1',
          bearerToken: tokenA))['body'] as Map<String, dynamic>;
      final explicitRes = await app.requestJson(
        'GET',
        '/api/sync/pull?since=${start['nextSince']}&sinceId=a&limit=10',
        bearerToken: tokenA,
      );
      expect(explicitRes['status'], 200);
      final explicitBody = explicitRes['body'] as Map<String, dynamic>;
      final explicitItems =
          (explicitBody['items'] as List).cast<Map<String, dynamic>>();
      expect(explicitItems.map((e) => e['id']).toList(), ['b', 'c']);
      expect(explicitBody['nextId'], 'c');

      // Resume with opaque cursor returned by a prior pull.
      final firstPage = await app.requestJson(
        'GET',
        '/api/sync/pull?limit=1',
        bearerToken: tokenA,
      );
      final firstBody = firstPage['body'] as Map<String, dynamic>;
      expect(((firstBody['items'] as List).first as Map)['id'], 'a');
      final cursor = firstBody['nextCursor'] as String;

      final secondPage = await app.requestJson(
        'GET',
        '/api/sync/pull?limit=10&cursor=${Uri.encodeQueryComponent(cursor)}',
        bearerToken: tokenA,
      );
      final secondBody = secondPage['body'] as Map<String, dynamic>;
      final secondItems =
          (secondBody['items'] as List).cast<Map<String, dynamic>>();
      expect(secondItems.map((e) => e['id']).toList(), ['b', 'c']);

      // sinceId without since is rejected.
      final bad = await app.requestJson(
        'GET',
        '/api/sync/pull?sinceId=a',
        bearerToken: tokenA,
      );
      expect(bad['status'], 400);
    });
  });
}
