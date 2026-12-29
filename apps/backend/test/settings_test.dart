import 'dart:convert';

import 'package:cotton_backend/src/db.dart';
import 'package:cotton_backend/src/models/encryptbox.dart';
import 'package:test/test.dart';

import 'support/test_app.dart';

void main() {
  late TestApp app;
  late String alice;
  late String bob;

  Future<String> register(String name) async {
    final res = await app.requestJson('POST', '/api/auth/register',
        body: {'username': name, 'password': 'password123'});
    return (res['body'] as Map<String, dynamic>)['accessToken'] as String;
  }

  setUp(() async {
    app = TestApp.create();
    alice = await register('alice@example.com');
    bob = await register('bob@example.com');
  });
  tearDown(() => app.close());

  String b64(int length, [int fill = 1]) =>
      base64Encode(List.filled(length, fill));
  Map<String, Object?> sealed(String updatedAt, {int fill = 1}) => {
        'nonce': b64(12),
        'cipherText': b64(30, fill),
        'mac': b64(16),
        'updatedAt': updatedAt,
      };
  Future<Map<String, dynamic>> put(
    String token,
    String name,
    Map<String, Object?> body,
  ) =>
      app.requestJson('PUT', '/api/settings/$name',
          bearerToken: token, body: body);
  Future<Map<String, dynamic>> get(String token, [int after = 0]) async =>
      (await app.requestJson('GET', '/api/settings?after=$after',
          bearerToken: token))['body'] as Map<String, dynamic>;

  test('returns what changed after a revision, per user', () async {
    expect(await get(alice), {'items': <Object>[], 'revision': 0});

    expect((await put(alice, 'pin', sealed('2026-01-01T00:00:00Z')))['status'],
        200);
    await put(alice, 'avatar', sealed('2026-01-01T00:00:00Z'));
    final all = await get(alice);
    expect([for (final i in all['items'] as List) (i as Map)['name']],
        ['pin', 'avatar']);
    expect(all['revision'], 2);
    expect(await get(alice, 2), {'items': <Object>[], 'revision': 2});

    // A change moves the setting past the revisions already seen.
    await put(alice, 'pin', sealed('2026-01-02T00:00:00Z', fill: 2));
    final changed = await get(alice, 2);
    expect((changed['items'] as List).single, containsPair('name', 'pin'));
    expect(changed['revision'], 3);

    expect((await get(bob))['items'], isEmpty);
  });

  test('the last write wins', () async {
    await put(alice, 'pin', sealed('2026-01-02T00:00:00Z', fill: 2));
    final older = await put(alice, 'pin', sealed('2026-01-01T00:00:00Z'));
    expect(older['status'], 409);
    expect(older['body'], containsPair('cipherText', b64(30, 2)));
    expect((await get(alice))['revision'], 1);
  });

  test('a time far ahead does not block later changes', () async {
    await put(alice, 'pin', sealed('2099-01-01T00:00:00Z'));
    final next = DateTime.now().toUtc().add(const Duration(minutes: 1));
    expect((await put(alice, 'pin', sealed(next.toIso8601String())))['status'],
        200);
  });

  test('a note from a clock far ahead stays deleted the way it was', () {
    final db = AppDb.open(':memory:');
    addTearDown(db.close);
    final ahead = DateTime.now().toUtc().add(const Duration(hours: 2));
    const step = Duration(milliseconds: 1);
    EncryptBoxDto push(String id, DateTime updatedAt, DateTime deletedAt) => db
        .upsertLww(EncryptBoxDto.fromJson({
          'id': id,
          'userId': 'u',
          'algorithm': 'AesGcm',
          'cipherText': [1],
          'nonce': [2],
          'mac': [3],
          'updatedAt': updatedAt.toIso8601String(),
          'deletedAt': deletedAt.toIso8601String(),
        }))
        .record;

    final inBin = push('bin', ahead, ahead.add(step));
    expect(inBin.deletedAt!.difference(inBin.updatedAt!), step);
    final gone = push('gone', ahead.add(step), ahead);
    expect(gone.updatedAt!.difference(gone.deletedAt!), step);
    expect(gone.updatedAt!.isBefore(ahead), isTrue);
  });

  test('accepts encrypted fields only', () async {
    const at = '2026-01-01T00:00:00Z';
    expect((await put(alice, 'theme', sealed(at)))['status'], 404);
    for (final bad in [
      {...sealed(at), 'pin': '1234567'},
      {...sealed(at), 'value': '1234567'},
      {...sealed(at), 'nonce': '1234567'},
      {...sealed(at), 'cipherText': ''},
      {...sealed(at), 'cipherText': 'not base64!'},
      {...sealed(at), 'updatedAt': 'yesterday'},
    ]) {
      expect((await put(alice, 'pin', bad))['status'], 400, reason: '$bad');
    }
    expect((await get(alice))['items'], isEmpty);
  });

  test('needs a session', () async {
    final res = await app.requestJson('GET', '/api/settings');
    expect(res['status'], 401);
  });
}
