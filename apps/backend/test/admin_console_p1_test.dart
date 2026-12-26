import 'dart:convert';

import 'package:cotton_backend/src/admin/admin_auth.dart';
import 'package:test/test.dart';

import 'support/test_app.dart';

void main() {
  group('Admin console P1 hardening', () {
    late TestApp app;

    setUp(() {
      app = TestApp.create(
        adminConsoleEnabled: true,
        adminAuditRetentionDays: 30,
      );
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

    Future<String> tokenFor(String username, String password) async {
      final res = await app.requestJson('POST', '/admin/v1/auth/login', body: {
        'username': username,
        'password': password,
      });
      expect(res['status'], 200, reason: jsonEncode(res['body']));
      return (res['body'] as Map<String, dynamic>)['accessToken'] as String;
    }

    test('feature flags require config read permission and expose safe flags only', () async {
      seedAdmin(id: 'owner-1', username: 'owner', role: 'owner');
      seedAdmin(id: 'ops-1', username: 'ops1', password: 'ops-password-123', role: 'ops');
      seedAdmin(id: 'sup-1', username: 'sup1', password: 'sup-password-123', role: 'support_readonly');
      seedAdmin(id: 'aud-1', username: 'aud1', password: 'aud-password-123', role: 'auditor');

      final ownerToken = await tokenFor('owner', 'owner-password-123');
      final opsToken = await tokenFor('ops1', 'ops-password-123');
      final supToken = await tokenFor('sup1', 'sup-password-123');
      final audToken = await tokenFor('aud1', 'aud-password-123');

      final ownerRes = await app.requestJson('GET', '/admin/v1/feature-flags', bearerToken: ownerToken);
      expect(ownerRes['status'], 200);
      final body = ownerRes['body'] as Map<String, dynamic>;
      final flags = body['flags'] as Map<String, dynamic>;
      expect(flags['adminConsoleEnabled'], true);
      expect(flags['adminPasskeyPasswordlessEnabled'], false);
      expect(flags['adminAuditRetentionDays'], 30);
      expect(flags['adminAuditRetentionEnabled'], true);
      final raw = jsonEncode(body);
      expect(raw.contains('password_hash'), isFalse);
      expect(raw.contains('secretKey'), isFalse);
      expect(raw.contains('ADMIN_MFA_ENCRYPTION_KEY'), isFalse);

      expect((await app.requestJson('GET', '/admin/v1/feature-flags', bearerToken: opsToken))['status'], 200);
      expect((await app.requestJson('GET', '/admin/v1/feature-flags', bearerToken: audToken))['status'], 200);
      expect((await app.requestJson('GET', '/admin/v1/feature-flags', bearerToken: supToken))['status'], 403);
    });

    test('abuse summary requires metrics permission and returns metadata-only aggregates', () async {
      seedAdmin(id: 'owner-1', username: 'owner', role: 'owner');
      seedAdmin(id: 'ops-1', username: 'ops1', password: 'ops-password-123', role: 'ops');
      seedAdmin(id: 'sup-1', username: 'sup1', password: 'sup-password-123', role: 'support_readonly');
      seedAdmin(id: 'aud-1', username: 'aud1', password: 'aud-password-123', role: 'auditor');

      final ownerToken = await tokenFor('owner', 'owner-password-123');
      final opsToken = await tokenFor('ops1', 'ops-password-123');
      final supToken = await tokenFor('sup1', 'sup-password-123');
      final audToken = await tokenFor('aud1', 'aud-password-123');

      // generate a failure to show up in aggregates
      await app.requestJson('POST', '/admin/v1/auth/login', body: {
        'username': 'owner',
        'password': 'wrong-password',
      });

      final res = await app.requestJson('GET', '/admin/v1/abuse/summary', bearerToken: ownerToken);
      expect(res['status'], 200);
      final body = res['body'] as Map<String, dynamic>;
      expect(body['window'], isA<Map>());
      expect(body['metrics'], isA<Map>());
      expect(body['auditFailures24h'], isA<Map>());
      final failures = (body['auditFailures24h'] as Map<String, dynamic>)['items'] as List;
      expect(failures, isA<List>());
      final raw = jsonEncode(body);
      expect(raw.contains('password'), isFalse);
      expect(raw.contains('tokenHash'), isFalse);
      expect(raw.contains('cipherText'), isFalse);

      expect((await app.requestJson('GET', '/admin/v1/abuse/summary', bearerToken: opsToken))['status'], 200);
      expect((await app.requestJson('GET', '/admin/v1/abuse/summary', bearerToken: audToken))['status'], 200);
      expect((await app.requestJson('GET', '/admin/v1/abuse/summary', bearerToken: supToken))['status'], 403);
    });

    test('audit prune requires owner, reason, retention enabled, and audits result', () async {
      seedAdmin(id: 'owner-1', username: 'owner', role: 'owner');
      seedAdmin(id: 'ops-1', username: 'ops1', password: 'ops-password-123', role: 'ops');
      final ownerToken = await tokenFor('owner', 'owner-password-123');
      final opsToken = await tokenFor('ops1', 'ops-password-123');

      // Insert an old audit row directly (insert is allowed; triggers block delete/update).
      final old = DateTime.now().toUtc().subtract(const Duration(days: 60)).toIso8601String();
      app.db.db.execute(
        '''INSERT INTO admin_audit_log
           (id, actor_admin_id, actor_role, action, target_type, target_id, reason, request_id, ip, outcome, metadata_json, created_at)
           VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)''',
        ['old-1', 'owner-1', 'owner', 'admin.test.old', 'test', 't1', 'old', 'r1', null, 'success', null, old],
      );

      final denied = await app.requestJson('POST', '/admin/v1/audit/prune',
          bearerToken: opsToken, body: {'reason': 'cleanup'});
      expect(denied['status'], 403);

      final missingReason = await app.requestJson('POST', '/admin/v1/audit/prune',
          bearerToken: ownerToken, body: {});
      expect(missingReason['status'], 400);

      final ok = await app.requestJson('POST', '/admin/v1/audit/prune',
          bearerToken: ownerToken, body: {'reason': 'retention cleanup'});
      expect(ok['status'], 200);
      final body = ok['body'] as Map<String, dynamic>;
      expect(body['ok'], true);
      expect(body['deletedCount'], greaterThanOrEqualTo(1));
      expect(body['retentionDays'], 30);

      // Old row is gone.
      final rows = app.db.db.select("SELECT id FROM admin_audit_log WHERE id = 'old-1'");
      expect(rows, isEmpty);

      // Prune action was audited.
      final audit = await app.requestJson('GET', '/admin/v1/audit?action=admin.audit.prune', bearerToken: ownerToken);
      expect(audit['status'], 200);
      final items = ((audit['body'] as Map<String, dynamic>)['items'] as List).cast<Map<String, dynamic>>();
      expect(items.any((e) => e['action'] == 'admin.audit.prune' && e['outcome'] == 'success'), isTrue);
      final meta = items.firstWhere((e) => e['action'] == 'admin.audit.prune')['metadataJson']?.toString() ?? '';
      expect(meta.contains('deletedCount'), isTrue);
      expect(meta.contains('retentionDays'), isTrue);
    });

    test('audit prune returns conflict when retention disabled', () async {
      final disabled = TestApp.create(adminConsoleEnabled: true, adminAuditRetentionDays: 0);
      addTearDown(disabled.close);
      disabled.db.createAdminUser(
        id: 'owner-1',
        username: 'owner',
        passwordHash: hashAdminPassword('owner-password-123'),
        role: 'owner',
      );
      final login = await disabled.requestJson('POST', '/admin/v1/auth/login', body: {
        'username': 'owner',
        'password': 'owner-password-123',
      });
      final token = (login['body'] as Map<String, dynamic>)['accessToken'] as String;
      final res = await disabled.requestJson('POST', '/admin/v1/audit/prune',
          bearerToken: token, body: {'reason': 'cleanup'});
      expect(res['status'], 409);
      expect((res['body'] as Map<String, dynamic>)['code'], 'audit_prune_disabled');
    });
  });

  group('Passkey passwordless minimal', () {
    test('passwordless mode rejected when disabled', () async {
      final app = TestApp.create(
        adminConsoleEnabled: true,
        adminPasskeysEnabled: true,
        adminPasskeyPasswordlessEnabled: false,
        adminPasskeyRpId: 'localhost',
        adminPasskeyOrigins: const ['http://localhost:5174'],
      );
      addTearDown(app.close);
      app.db.createAdminUser(
        id: 'owner-1',
        username: 'owner',
        passwordHash: hashAdminPassword('owner-password-123'),
        role: 'owner',
      );

      final res = await app.requestJson('POST', '/admin/v1/auth/passkey/login/options', body: {
        'username': 'owner',
        'mode': 'passwordless',
      });
      expect(res['status'], 400);
      expect((res['body'] as Map<String, dynamic>)['code'], 'passkey_passwordless_disabled');
    });

    test('passwordless mode requires no password and returns options when credential exists', () async {
      final app = TestApp.create(
        adminConsoleEnabled: true,
        adminPasskeysEnabled: true,
        adminPasskeyPasswordlessEnabled: true,
        adminPasskeyRpId: 'localhost',
        adminPasskeyOrigins: const ['http://localhost:5174'],
      );
      addTearDown(app.close);
      app.db.createAdminUser(
        id: 'owner-1',
        username: 'owner',
        passwordHash: hashAdminPassword('owner-password-123'),
        role: 'owner',
      );
      // Insert a fake active credential row (metadata only) so options can be issued.
      app.db.insertAdminWebAuthnCredential(
        id: 'cred-1',
        adminUserId: 'owner-1',
        credentialIdB64: 'ZmFrZS1jcmVkLWlk',
        publicKeyCborB64: 'ZmFrZS1wdWJrZXk',
        publicKeyAlg: -7,
        signCount: 0,
        transportsJson: '["internal"]',
        aaguid: '00000000-0000-0000-0000-000000000000',
        name: 'test',
      );

      final res = await app.requestJson('POST', '/admin/v1/auth/passkey/login/options', body: {
        'username': 'owner',
        'mode': 'passwordless',
      });
      expect(res['status'], 200, reason: jsonEncode(res['body']));
      final body = res['body'] as Map<String, dynamic>;
      expect(body['ok'], true);
      expect(body['pendingLoginId'], isA<String>());
      expect(body['challengeId'], isA<String>());
      final options = body['options'] as Map<String, dynamic>;
      final publicKey = options['publicKey'] as Map<String, dynamic>;
      expect(publicKey['userVerification'], 'required');
      expect(publicKey['rpId'], 'localhost');
      final allow = publicKey['allowCredentials'] as List;
      expect(allow.length, 1);
      final raw = jsonEncode(body);
      expect(raw.contains('publicKeyCbor'), isFalse);
      expect(raw.contains('password_hash'), isFalse);
    });

    test('default mode still requires password', () async {
      final app = TestApp.create(
        adminConsoleEnabled: true,
        adminPasskeysEnabled: true,
        adminPasskeyPasswordlessEnabled: true,
        adminPasskeyRpId: 'localhost',
        adminPasskeyOrigins: const ['http://localhost:5174'],
      );
      addTearDown(app.close);
      app.db.createAdminUser(
        id: 'owner-1',
        username: 'owner',
        passwordHash: hashAdminPassword('owner-password-123'),
        role: 'owner',
      );
      final res = await app.requestJson('POST', '/admin/v1/auth/passkey/login/options', body: {
        'username': 'owner',
      });
      expect(res['status'], 400);
    });
  });
}



