import 'dart:convert';

import 'package:cotton_backend/src/admin/admin_auth.dart';
import 'package:test/test.dart';

import 'support/test_app.dart';

void main() {
  group('Admin console P0', () {
    late TestApp app;

    setUp(() {
      app = TestApp.create(adminConsoleEnabled: true);
    });

    tearDown(() {
      app.close();
    });

    void seedAdmin({
      String id = 'admin-1',
      String username = 'owner',
      String password = 'owner-password-123',
      String role = 'owner',
    }) {
      app.db.createAdminUser(
        id: id,
        username: username,
        passwordHash: hashAdminPassword(password),
        role: role,
      );
    }

    Future<Map<String, dynamic>> adminLogin(
        {String username = 'owner', String password = 'owner-password-123'}) {
      return app.requestJson('POST', '/admin/v1/auth/login', body: {
        'username': username,
        'password': password,
      });
    }

    Future<String> tokenFor(String username, String password) async {
      final res = await adminLogin(username: username, password: password);
      expect(res['status'], 200);
      return (res['body'] as Map<String, dynamic>)['accessToken'] as String;
    }

    test('RBAC: auditor read-only can access audit/health/admin users but not mutations', () async {
      seedAdmin(id: 'owner-1', username: 'owner', role: 'owner');
      seedAdmin(id: 'aud-1', username: 'auditor1', password: 'auditor-password-123', role: 'auditor');

      final ownerToken = await tokenFor('owner', 'owner-password-123');
      final auditorToken = await tokenFor('auditor1', 'auditor-password-123');

      final audit = await app.requestJson('GET', '/admin/v1/audit', bearerToken: auditorToken);
      expect(audit['status'], 200);

      final health = await app.requestJson('GET', '/admin/v1/health', bearerToken: auditorToken);
      expect(health['status'], 200);

      final admins = await app.requestJson('GET', '/admin/v1/admin-users', bearerToken: auditorToken);
      expect(admins['status'], 200);

      // Auditor cannot create admin user
      final create = await app.requestJson('POST', '/admin/v1/admin-users',
          bearerToken: auditorToken,
          body: {
            'username': 'x',
            'password': 'password-123456',
            'role': 'ops',
            'reason': 'nope'
          });
      expect(create['status'], 403);
      expect((create['body'] as Map<String, dynamic>)['code'], 'forbidden');

      // Auditor cannot disable end user
      final reg = await app.requestJson('POST', '/api/auth/register', body: {
        'username': 'eve@example.com',
        'password': 'password123',
        'deviceId': 'dev-1',
        'deviceName': 'Pixel',
      });
      final userId = ((reg['body'] as Map<String, dynamic>)['user'] as Map<String, dynamic>)['id'] as String;
      final disable = await app.requestJson('POST', '/admin/v1/users/$userId/disable',
          bearerToken: auditorToken, body: {'reason': 'no'});
      expect(disable['status'], 403);

      // Owner can still mutate.
      final disable2 = await app.requestJson('POST', '/admin/v1/users/$userId/disable',
          bearerToken: ownerToken, body: {'reason': 'ok'});
      expect(disable2['status'], 200);
    });

    test('admin user lifecycle: create/disable/enable/role/reset-password with audit', () async {
      seedAdmin(id: 'owner-1', username: 'owner', role: 'owner');
      final ownerToken = await tokenFor('owner', 'owner-password-123');

      final create = await app.requestJson('POST', '/admin/v1/admin-users',
          bearerToken: ownerToken,
          body: {
            'username': 'ops1',
            'password': 'ops-password-123',
            'role': 'ops',
            'reason': 'onboard'
          });
      expect(create['status'], 201);
      final created = (create['body'] as Map<String, dynamic>)['admin'] as Map<String, dynamic>;
      expect(created['username'], 'ops1');
      expect(created['role'], 'ops');
      expect(created.containsKey('password_hash'), isFalse);
      expect(created.containsKey('passwordHash'), isFalse);
      final opsId = created['id'] as String;

      // login works
      final opsLogin = await adminLogin(username: 'ops1', password: 'ops-password-123');
      expect(opsLogin['status'], 200);
      final opsToken = (opsLogin['body'] as Map<String, dynamic>)['accessToken'] as String;

      // role change (revokes sessions)
      final role = await app.requestJson('POST', '/admin/v1/admin-users/$opsId/role',
          bearerToken: ownerToken, body: {'role': 'support_readonly', 'reason': 'scope change'});
      expect(role['status'], 200);
      expect(((role['body'] as Map<String, dynamic>)['admin'] as Map<String, dynamic>)['role'], 'support_readonly');
      final meAfterRole = await app.requestJson('GET', '/admin/v1/me', bearerToken: opsToken);
      expect(meAfterRole['status'], 401);

      // reset password (revokes sessions) and login with new password
      final relogin = await adminLogin(username: 'ops1', password: 'ops-password-123');
      final opsToken2 = (relogin['body'] as Map<String, dynamic>)['accessToken'] as String;
      final resetPw = await app.requestJson('POST', '/admin/v1/admin-users/$opsId/reset-password',
          bearerToken: ownerToken, body: {'password': 'new-password-123', 'reason': 'reset'});
      expect(resetPw['status'], 200);
      final meAfterPw = await app.requestJson('GET', '/admin/v1/me', bearerToken: opsToken2);
      expect(meAfterPw['status'], 401);
      final oldPwLogin = await adminLogin(username: 'ops1', password: 'ops-password-123');
      expect(oldPwLogin['status'], 401);
      final newPwLogin = await adminLogin(username: 'ops1', password: 'new-password-123');
      expect(newPwLogin['status'], 200);

      // disable
      final disable = await app.requestJson('POST', '/admin/v1/admin-users/$opsId/disable',
          bearerToken: ownerToken, body: {'reason': 'offboard'});
      expect(disable['status'], 200);
      final disabledLogin = await adminLogin(username: 'ops1', password: 'new-password-123');
      expect(disabledLogin['status'], 401);

      // enable
      final enable = await app.requestJson('POST', '/admin/v1/admin-users/$opsId/enable',
          bearerToken: ownerToken, body: {'reason': 'return'});
      expect(enable['status'], 200);
      final enabledLogin = await adminLogin(username: 'ops1', password: 'new-password-123');
      expect(enabledLogin['status'], 200);

      // audit has lifecycle events
      final audit = await app.requestJson('GET', '/admin/v1/audit', bearerToken: ownerToken);
      expect(audit['status'], 200);
      final items = ((audit['body'] as Map<String, dynamic>)['items'] as List).cast<Map<String, dynamic>>();
      expect(items.any((e) => e['action'] == 'admin.admin_user.create' && e['targetId'] == opsId), isTrue);
      expect(items.any((e) => e['action'] == 'admin.admin_user.role_change' && e['targetId'] == opsId), isTrue);
      expect(items.any((e) => e['action'] == 'admin.admin_user.password_reset' && e['targetId'] == opsId), isTrue);
      expect(items.any((e) => e['action'] == 'admin.admin_user.disable' && e['targetId'] == opsId), isTrue);
      expect(items.any((e) => e['action'] == 'admin.admin_user.enable' && e['targetId'] == opsId), isTrue);

      // no secrets in audit
      final auditJson = jsonEncode(audit['body']);
      expect(auditJson.contains('new-password-123'), isFalse);
      expect(auditJson.contains('ops-password-123'), isFalse);
      expect(auditJson.contains('password_hash'), isFalse);
    });

    test('last-owner protection: cannot disable or demote last active owner', () async {
      seedAdmin(id: 'owner-1', username: 'owner', role: 'owner');
      seedAdmin(id: 'ops-1', username: 'ops1', password: 'ops-password-123', role: 'ops');
      final ownerToken = await tokenFor('owner', 'owner-password-123');

      final demote = await app.requestJson('POST', '/admin/v1/admin-users/owner-1/role',
          bearerToken: ownerToken, body: {'role': 'ops', 'reason': 'oops'});
      expect(demote['status'], 409);
      expect((demote['body'] as Map<String, dynamic>)['code'], 'last_owner');

      final disable = await app.requestJson('POST', '/admin/v1/admin-users/owner-1/disable',
          bearerToken: ownerToken, body: {'reason': 'oops'});
      expect(disable['status'], 409);
      expect((disable['body'] as Map<String, dynamic>)['code'], 'last_owner');

      // Adding another owner makes demotion possible
      final create = await app.requestJson('POST', '/admin/v1/admin-users',
          bearerToken: ownerToken,
          body: {
            'username': 'owner2',
            'password': 'owner2-password-123',
            'role': 'owner',
            'reason': 'backup'
          });
      expect(create['status'], 201);

      final demote2 = await app.requestJson('POST', '/admin/v1/admin-users/owner-1/role',
          bearerToken: ownerToken, body: {'role': 'ops', 'reason': 'handover'});
      expect(demote2['status'], 200);
    });

    test('admin session management: me sessions list/revoke and owner can revoke target sessions', () async {
      seedAdmin(id: 'owner-1', username: 'owner', role: 'owner');
      seedAdmin(id: 'ops-1', username: 'ops1', password: 'ops-password-123', role: 'ops');

      final ownerToken = await tokenFor('owner', 'owner-password-123');
      final opsToken1 = await tokenFor('ops1', 'ops-password-123');
      final opsLogin2 = await adminLogin(username: 'ops1', password: 'ops-password-123');
      expect(opsLogin2['status'], 200);

      // me sessions
      final meSessions = await app.requestJson('GET', '/admin/v1/me/sessions', bearerToken: opsToken1);
      expect(meSessions['status'], 200);
      final myItems = ((meSessions['body'] as Map<String, dynamic>)['items'] as List).cast<Map<String, dynamic>>();
      expect(myItems.length, greaterThanOrEqualTo(2));
      expect(jsonEncode(meSessions['body']).contains('token_hash'), isFalse);
      expect(jsonEncode(meSessions['body']).contains('tokenHash'), isFalse);

      // revoke one own session (the other one)
      // find a session not current
      final notCurrent = myItems.firstWhere((s) => s['isCurrent'] != true);
      final revokeOne = await app.requestJson('POST', '/admin/v1/me/sessions/revoke',
          bearerToken: opsToken1,
          body: {'reason': 'cleanup', 'sessionId': notCurrent['id']});
      expect(revokeOne['status'], 200);

      // owner lists target sessions
      final targetSessions = await app.requestJson('GET', '/admin/v1/admin-users/ops-1/sessions',
          bearerToken: ownerToken);
      expect(targetSessions['status'], 200);
      final targetItems = ((targetSessions['body'] as Map<String, dynamic>)['items'] as List).cast<Map<String, dynamic>>();
      expect(targetItems.any((s) => s['id'] == notCurrent['id'] && s['isActive'] == false), isTrue);

      // owner revokes all target sessions
      final revokeAll = await app.requestJson('POST', '/admin/v1/admin-users/ops-1/revoke-sessions',
          bearerToken: ownerToken, body: {'reason': 'incident'});
      expect(revokeAll['status'], 200);

      final meAfter = await app.requestJson('GET', '/admin/v1/me', bearerToken: opsToken1);
      expect(meAfter['status'], 401);
    });

    test('end-user selective session revoke endpoint works', () async {
      seedAdmin(id: 'owner-1', username: 'owner', role: 'owner');
      final ownerToken = await tokenFor('owner', 'owner-password-123');

      final reg = await app.requestJson('POST', '/api/auth/register', body: {
        'username': 'carol@example.com',
        'password': 'password123',
        'deviceId': 'dev-1',
        'deviceName': 'Pixel',
      });
      final regBody = reg['body'] as Map<String, dynamic>;
      final userId = (regBody['user'] as Map<String, dynamic>)['id'] as String;
      final access1 = regBody['accessToken'] as String;

      final login2 = await app.requestJson('POST', '/api/auth/login', body: {
        'username': 'carol@example.com',
        'password': 'password123',
      });
      final access2 = ((login2['body'] as Map<String, dynamic>)['accessToken'] as String);

      // list sessions to get an id
      final detail = await app.requestJson('GET', '/admin/v1/users/$userId', bearerToken: ownerToken);
      expect(detail['status'], 200);
      final sessions = ((detail['body'] as Map<String, dynamic>)['sessions'] as List).cast<Map<String, dynamic>>();
      expect(sessions.length, greaterThanOrEqualTo(2));
      final toRevoke = sessions.first['id'] as String;

      final revoke = await app.requestJson('POST', '/admin/v1/users/$userId/sessions/revoke',
          bearerToken: ownerToken, body: {'reason': 'lost device', 'sessionId': toRevoke});
      expect(revoke['status'], 200);
      expect((revoke['body'] as Map<String, dynamic>)['sessionId'], toRevoke);

      // one of the tokens should be invalid; at least the revoked session's token can't be mapped easily, but endpoint behavior is audited.
      final audit = await app.requestJson('GET', '/admin/v1/audit', bearerToken: ownerToken);
      final items = ((audit['body'] as Map<String, dynamic>)['items'] as List).cast<Map<String, dynamic>>();
      expect(items.any((e) => e['action'] == 'admin.user.revoke_session' && e['targetId'] == toRevoke), isTrue);

      // It belongs to what was done to this user, and to nobody else.
      Future<Map<String, dynamic>> aboutUser(String id) async =>
          (await app.requestJson('GET', '/admin/v1/audit?targetType=user&targetId=$id',
              bearerToken: ownerToken))['body'] as Map<String, dynamic>;
      final about = await aboutUser(userId);
      expect((about['items'] as List).single['action'], 'admin.user.revoke_session');
      expect(about['total'], 1);
      expect((await aboutUser('someone-else'))['total'], 0);

      // both tokens may or may not be the revoked one depending on mapping; revoke-all still works endpoint-wise
      final revokeAll = await app.requestJson('POST', '/admin/v1/users/$userId/sessions/revoke',
          bearerToken: ownerToken, body: {'reason': 'cleanup'});
      expect(revokeAll['status'], 200);
      final after1 = await app.requestJson('GET', '/api/sync/pull', bearerToken: access1);
      final after2 = await app.requestJson('GET', '/api/sync/pull', bearerToken: access2);
      expect(after1['status'], 401);
      expect(after2['status'], 401);
    });

    test('audit log is append-only (update/delete blocked by trigger)', () async {
      seedAdmin(id: 'owner-1', username: 'owner', role: 'owner');
      final ownerToken = await tokenFor('owner', 'owner-password-123');
      // generate an audit row
      await app.requestJson('GET', '/admin/v1/admin-users', bearerToken: ownerToken);

      final row = app.db.db.select('SELECT id FROM admin_audit_log LIMIT 1').first;
      final id = row['id'] as String;

      expect(
        () => app.db.db.execute("UPDATE admin_audit_log SET action = 'x' WHERE id = ?", [id]),
        throwsA(anything),
      );
      expect(
        () => app.db.db.execute("DELETE FROM admin_audit_log WHERE id = ?", [id]),
        throwsA(anything),
      );
    });
  });
}
