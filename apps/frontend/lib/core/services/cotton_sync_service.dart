import 'dart:async';
import 'dart:convert';

import 'package:cotton/core/api/cotton_api_client.dart';
import 'package:cotton/core/entities/email_verification.dart';
import 'package:cotton/core/exceptions/cotton_exception.dart';
import 'package:cotton/core/locator_service.dart';
import 'package:cotton/core/services/account_settings_sync.dart';
import 'package:cotton/core/services/key_envelope_service.dart';
import 'package:cotton/core/utils/utc_date.dart';
import 'package:cotton/services/note_key_vault.dart';
import 'package:cotton/services/secure_storage.dart';
import 'package:cotton/services/sqflite_service.dart';
import 'package:cotton/services/tab_lock.dart';
import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

class CottonSyncResult {
  const CottonSyncResult({
    this.pulled = 0,
    this.pushed = 0,
    this.conflicts = 0,
    this.skipped = false,
    this.error,
  });

  final int pulled;
  final int pushed;
  final int conflicts;
  final bool skipped;
  final String? error;

  bool get ok => error == null;
}

/// Local-first ciphertext-only sync.
///
/// Invariants:
/// - Local SQLite is the source of truth for UI.
/// - NEVER syncs or logs a readable note key or `wrappedKey`, plaintext note, PIN, or password.
/// - Only ciphertext + metadata are sent/accepted. That includes the PIN, name
///   and avatar, which [AccountSettingsSync] encrypts with the account key.
/// - A note in the recycle bin and a note deleted forever both have a
///   `deletedAt`; `updatedAt` tells them apart, see [_isDestroyed].
/// - Remote IDs are random UUIDs kept in `sync_remote_map`; local int IDs are
///   never used to derive them (they repeat across devices and users).
/// - Cursors, the AMK and pushed rows are scoped to the signed-in account and
///   its local user, so users sharing a device never mix.
class CottonSyncService {
  CottonSyncService(this._api,
      {SecureStorage? secureStorage,
      KeyEnvelopeService? keyEnvelope,
      NoteKeyVault? vault,
      List<SyncedSetting> settings = const [],
      this._tabLock = const TabLock()})
    : _secureStorage = secureStorage ?? locator<SecureStorage>(),
      _vault = vault ?? locator<NoteKeyVault>(),
      _keyEnvelope = keyEnvelope ?? KeyEnvelopeService() {
    _api.refreshGuard = _refreshOnce;
    _settings = AccountSettingsSync(
      _api,
      _secureStorage,
      _keyEnvelope,
      settings,
    );
  }

  final CottonApiClient _api;
  final SecureStorage _secureStorage;
  final KeyEnvelopeService _keyEnvelope;
  final NoteKeyVault _vault;
  final TabLock _tabLock;
  late final AccountSettingsSync _settings;

  static const _kAccessToken = 'cotton.backend.accessToken';
  static const _kRefreshToken = 'cotton.backend.refreshToken';
  static const _kSessionId = 'cotton.backend.sessionId';
  static const _kAccount = 'cotton.backend.account';
  static const _kLocalUserId = 'cotton.backend.localUserId';

  static const _uuid = Uuid();

  String? _account;
  int? _localUserId;

  // Per-account keys. The account is hashed because some platforms use the key
  // as a file name.
  String _scoped(String key) =>
      '$key.${_uuid.v5(Namespace.url.value, 'cotton.account.$_account')}';
  String get _kCursorSince => _scoped('cotton.sync.cursorSince');
  String get _kCursorSinceId => _scoped('cotton.sync.cursorSinceId');
  String get _kCursorOpaque => _scoped('cotton.sync.cursor');
  String get _kLastPushAt => _scoped('cotton.sync.lastPushAt');
  String get _kRecoveryTried => _scoped('cotton.sync.recoveryTried');
  String get _kBinPulled => _scoped('cotton.sync.binPulled');
  String get _kAmkB64 => _scoped('cotton.key.amk.b64');
  String get _kAmkVersion => _scoped('cotton.key.amk.version');

  Future<void>? _inFlight;
  Timer? _debounce;
  final _pulledNotes = StreamController<void>.broadcast();
  final _pulledSettings = StreamController<void>.broadcast();
  final _removedNotes = StreamController<int>.broadcast();

  /// Fires when a sync changed notes on this device, so screens can reload.
  Stream<void> get pulledNotes => _pulledNotes.stream;

  /// Fires when a sync changed the PIN, name or avatar on this device.
  Stream<void> get pulledSettings => _pulledSettings.stream;

  /// The local IDs of notes that another device deleted.
  Stream<int> get removedNotes => _removedNotes.stream;

  /// Sends a setting the user changed here to their other devices. Call it once
  /// the new value is saved.
  Future<void> settingChanged(int userId, String name) async {
    await _settings.markChanged(userId, name);
    scheduleSync();
  }

  UnlockedAmk? _cachedAmk;

  /// IDs that releases before random remote IDs gave to a local row. They are
  /// not unique, so they only hint at a match; see [_adoptLegacyRow].
  static List<String> legacyRemoteIds(int localId) => [
        _uuid.v5(Namespace.url.value, 'cotton.encryptbox.local.$localId'),
        'local-$localId',
      ];

  Map<String, dynamic> _toCipherPayload(Map<String, dynamic> row, String remoteId) {
    final updatedAt = _parseDate(row['updatedAt']) ?? DateTime.now().toUtc();
    return <String, dynamic>{
      'id': remoteId,
      'algorithm': row['algorithm'],
      'codecrypt': row['codecrypt'],
      'cipherText': _decodeBytes(row['cipherText']),
      'nonce': _decodeBytes(row['nonce']),
      'mac': _decodeBytes(row['mac']),
      'latestDecryptionAt': utcDate(row['latestDecryptionAt']),
      'scheduleAt': utcDate(row['scheduleAt']),
      'deletedAt': utcDate(row['deletedAt']),
      'reminderEnabled': (row['reminderEnabled'] as int?) != 0,
      'updatedAt': updatedAt.toUtc().toIso8601String(),
      // secretKey and wrappedKey intentionally omitted.
    };
  }

  Future<void> persistSession() async {
    final access = _api.token;
    final refresh = _api.refreshToken;
    final sessionId = _api.sessionId;
    if (access != null && access.isNotEmpty) {
      await _secureStorage.save(_kAccessToken, access);
    } else {
      await _secureStorage.delete(_kAccessToken);
    }
    if (refresh != null && refresh.isNotEmpty) {
      await _secureStorage.save(_kRefreshToken, refresh);
    } else {
      await _secureStorage.delete(_kRefreshToken);
    }
    if (sessionId != null && sessionId.isNotEmpty) {
      await _secureStorage.save(_kSessionId, sessionId);
    } else {
      await _secureStorage.delete(_kSessionId);
    }
  }

  /// Refreshes the session for all browser tabs together.
  ///
  /// A refresh token works once: the server ends the whole session when it sees
  /// one again. So one tab at a time may refresh, the new tokens are saved right
  /// away, and a tab that comes second takes over what the first one got.
  Future<bool> _refreshOnce(Future<bool> Function() refresh) =>
      _tabLock.run('cotton.session', () async {
        await _tabLock.settle();
        // Another tab may have switched accounts meanwhile.
        if (await _secureStorage.read(_kAccount) != _account) return false;
        final saved = await _secureStorage.read(_kRefreshToken);
        if (saved != null && saved.isNotEmpty && saved != _api.refreshToken) {
          await _loadTokens();
          return true;
        }
        final refreshed = await refresh();
        if (refreshed) await persistSession();
        return refreshed;
      });

  Future<void> clearSession() async {
    await _secureStorage.delete(_kAccessToken);
    await _secureStorage.delete(_kRefreshToken);
    await _secureStorage.delete(_kSessionId);
    await _secureStorage.delete(_kAccount);
    await _secureStorage.delete(_kLocalUserId);
    _account = null;
    _localUserId = null;
    _cachedAmk = null;
  }

  Future<void> _bindAccount(String username, int localUserId) async {
    final account = username.trim().toLowerCase();
    if (account != _account) _cachedAmk = null;
    _account = account;
    _localUserId = localUserId;
    await _secureStorage.save(_kAccount, account);
    await _secureStorage.save(_kLocalUserId, '$localUserId');
  }

  Future<bool> restoreSession() async {
    final account = await _secureStorage.read(_kAccount);
    final localUserId =
        int.tryParse(await _secureStorage.read(_kLocalUserId) ?? '');
    if (account == null || account.isEmpty || localUserId == null) {
      // Signed out, or a session saved before state was scoped per account:
      // the next login binds it.
      return false;
    }
    if (account != _account) _cachedAmk = null;
    _account = account;
    _localUserId = localUserId;
    await _loadTokens();
    await _loadCachedAmk();
    return _api.hasSession;
  }

  Future<void> _loadTokens() async {
    final access = await _secureStorage.read(_kAccessToken);
    final refresh = await _secureStorage.read(_kRefreshToken);
    final sessionId = await _secureStorage.read(_kSessionId);
    _api.setToken((access != null && access.isNotEmpty) ? access : null);
    _api.setRefreshToken((refresh != null && refresh.isNotEmpty) ? refresh : null);
    _api.setSessionId((sessionId != null && sessionId.isNotEmpty) ? sessionId : null);
  }

  /// Best-effort backend sign-in; creates the account when it does not exist.
  /// Never throws; local-first flow must continue.
  ///
  /// The backend may want the email verified before it creates the account. It
  /// then calls [onVerificationNeeded] and returns false. Without that callback
  /// such an account is not created, and no code is sent.
  Future<bool> signInOrRegisterBackend({
    required String username,
    required String password,
    required int localUserId,
    void Function(EmailVerification)? onVerificationNeeded,
  }) async {
    await _inFlight; // never switch accounts in the middle of a sync
    if (!await _authenticate(username, password, onVerificationNeeded)) {
      return false;
    }
    return finishBackendSignIn(
      username: username,
      password: password,
      localUserId: localUserId,
    );
  }

  /// Registers a new backend account. Returns false when the backend cannot be
  /// reached, so the account can start offline and register at a later login.
  ///
  /// Also returns false after calling [onVerificationNeeded]: the account does
  /// not exist until [verifyRegistration] succeeds.
  Future<bool> registerBackend({
    required String username,
    required String password,
    required void Function(EmailVerification) onVerificationNeeded,
  }) async {
    await _inFlight; // never switch accounts in the middle of a sync
    try {
      return await _register(username, password, onVerificationNeeded);
    } on CottonApiException catch (e) {
      if (e.isServerError && e.errorCode != 'email_unavailable') return false;
      throw _registrationError(e);
    } catch (_) {
      return false;
    }
  }

  Future<bool> _register(
    String username,
    String password,
    void Function(EmailVerification)? onVerificationNeeded,
  ) async {
    final data = await _api.register(
      username: username,
      password: password,
      emailVerification: onVerificationNeeded != null,
    );
    final verification = EmailVerification.fromResponse(data);
    if (verification == null) return true;
    onVerificationNeeded?.call(verification);
    return false;
  }

  /// Confirms the emailed [code]; the backend then creates the account and
  /// signs it in. Follow it with [finishBackendSignIn].
  Future<void> verifyRegistration(
    EmailVerification verification,
    String code,
  ) async {
    await _inFlight; // never switch accounts in the middle of a sync
    await _verificationCall(
      () => _api.verifyRegistration(
        verificationId: verification.id,
        code: code,
      ),
    );
  }

  /// Asks for a new code; the previous one stops working.
  Future<EmailVerification> resendRegistrationCode(
    EmailVerification verification,
  ) async {
    final data = await _verificationCall(
      () => _api.resendRegistrationCode(verification.id),
    );
    return EmailVerification.fromResponse(data)!;
  }

  Future<T> _verificationCall<T>(Future<T> Function() call) async {
    try {
      return await call();
    } on CottonApiException catch (e) {
      throw _registrationError(e);
    } catch (_) {
      throw AuthException('Backend unreachable', null, 'auth.backend_unreachable');
    }
  }

  static AuthException _registrationError(CottonApiException e) =>
      switch (e.errorCode) {
        _ when e.isConflict => AuthException(
          'Email is already registered',
          null,
          'auth.email_taken',
        ),
        'invalid_email' => AuthException(
          'Email is not valid',
          null,
          'auth.email_invalid',
        ),
        'invalid_code' => AuthException('Wrong code', null, 'auth.code_invalid'),
        'code_expired' => AuthException(
          'Code no longer works',
          null,
          'auth.code_expired',
        ),
        'registration_expired' => AuthException(
          'Registration expired',
          null,
          'auth.registration_expired',
        ),
        'code_recently_sent' => AuthException(
          'Code sent recently',
          null,
          'auth.code_recently_sent',
        ),
        'email_unavailable' => AuthException(
          'Email could not be sent',
          null,
          'auth.email_unavailable',
        ),
        _ when e.isServerError => AuthException(
          'Backend unavailable',
          null,
          'auth.backend_unreachable',
        ),
        _ => AuthException('Registration refused', null, 'auth.register_refused'),
      };

  /// Signs in to an account that must already exist on the backend, for a device
  /// that does not know it yet. Never registers. Follow it with
  /// [finishBackendSignIn] once the local user exists.
  Future<void> signInExistingBackend({
    required String username,
    required String password,
  }) async {
    await _inFlight; // never switch accounts in the middle of a sync
    try {
      await _api.login(username: username, password: password);
    } on CottonApiException catch (e) {
      if (e.statusCode == 401) {
        throw AuthException(
          'Invalid username or password',
          null,
          'auth.invalid_credentials',
        );
      }
      if (e.errorCode == 'account_disabled') {
        throw AuthException(
          'Account disabled',
          null,
          'auth.account_disabled',
        );
      }
      throw AuthException('Backend sign-in failed', null, 'auth.backend_failed');
    } catch (_) {
      throw AuthException('Backend unreachable', null, 'auth.backend_unreachable');
    }
  }

  /// Ties the signed-in backend session to a local user and loads its keys.
  Future<bool> finishBackendSignIn({
    required String username,
    required String password,
    required int localUserId,
  }) async {
    try {
      await _bindAccount(username, localUserId);
      await persistSession();
    } catch (_) {
      return false;
    }
    // Awaited: a sync without the AMK could not open notes from other devices.
    await ensureKeyEnvelope(password: password);
    return true;
  }

  Future<bool> _authenticate(
    String username,
    String password,
    void Function(EmailVerification)? onVerificationNeeded,
  ) async {
    final bool notFound;
    try {
      await _api.login(username: username, password: password);
      return true;
    } on CottonApiException catch (e) {
      notFound = _isUserNotFound(e);
      // The server answers 401 for both an unknown user and a wrong password,
      // so it does not reveal which. Registering tells them apart safely: an
      // existing username is rejected with 409 and nothing changes.
      if (!notFound && e.statusCode != 401) return false;
    } catch (_) {
      return false; // Network/transient: skip.
    }

    try {
      return await _register(username, password, onVerificationNeeded);
    } on CottonApiException catch (e) {
      // 409 after a 401 means the password was wrong.
      if (!e.isConflict || !notFound) return false;
    } catch (_) {
      return false;
    }

    // Explicit "not found" then 409: the account was created meanwhile.
    try {
      await _api.login(username: username, password: password);
      return true;
    } catch (_) {
      return false;
    }
  }

  bool _isUserNotFound(CottonApiException e) {
    if (e.statusCode == 401 || e.statusCode == 403) return false;
    if (e.statusCode == 404) return true;
    final code = (e.errorCode ?? '').toLowerCase();
    final msg = (e.errorText ?? '').toLowerCase();
    const markers = <String>[
      'user_not_found',
      'user-not-found',
      'account_not_found',
      'account-not-found',
      'no_user',
      'not_found',
    ];
    if (markers.any((m) => code == m || code.contains(m))) return true;
    if (msg.contains('user not found') ||
        msg.contains('account not found') ||
        msg.contains('no such user')) {
      return true;
    }
    return false;
  }

  Future<void> signOutBackend() async {
    try {
      await _api.logout();
    } catch (_) {
      // Best-effort.
    } finally {
      await clearSession();
    }
  }

  /// Best-effort: ensure we have an unlocked AMK for this account.
  /// - Loads cached local AMK if present.
  /// - If backend bundle exists: derive KEK from password and unwrap AMK.
  /// - If no bundle exists: generate AMK, wrap with KEK, upload bundle.
  ///
  /// Never throws; never logs secrets. Safe to call when password is known.
  Future<void> ensureKeyEnvelope({required String password}) async {
    try {
      if (password.isEmpty) return;
      if (_api.token == null || _api.token!.isEmpty) {
        await _api.refreshSession().catchError((_) => false);
      }
      if (_api.token == null || _api.token!.isEmpty) {
        await _loadCachedAmk();
        return;
      }

      // If we already have a cached AMK, keep it (no-op fast path).
      final cached = _cachedAmk ?? await _loadCachedAmk();
      if (cached != null) return;

      final bundle = await _api.getKeyBundle();
      if (bundle == null) {
        await _createAndUploadBundle(password: password);
        return;
      }
      await _unwrapAndCacheBundle(bundle: bundle, password: password);
    } catch (e) {
      // Best-effort; sync remains safe-skip when AMK unavailable.
      debugPrint('[CottonSync] key envelope unavailable: ${e.runtimeType}');
    }
  }

  Future<UnlockedAmk?> _loadCachedAmk() async {
    if (_cachedAmk != null) return _cachedAmk;
    try {
      final b64 = await _secureStorage.read(_kAmkB64);
      final vStr = await _secureStorage.read(_kAmkVersion);
      final version = int.tryParse(vStr ?? '') ?? 1;
      final amk = UnlockedAmk.fromB64(b64, version: version);
      _cachedAmk = amk;
      return amk;
    } catch (_) {
      return null;
    }
  }

  Future<void> _cacheAmk(UnlockedAmk amk) async {
    _cachedAmk = amk;
    try {
      await _secureStorage.save(_kAmkB64, amk.toB64());
      await _secureStorage.save(_kAmkVersion, '${amk.version}');
    } catch (_) {
      // In-memory still usable for this session.
    }
  }

  Future<void> _createAndUploadBundle({required String password}) async {
    final amk = _keyEnvelope.generateAmk();
    final saltB64 = _keyEnvelope.generateSaltB64();
    final kdfParams = _keyEnvelope.defaultKdfParams();
    final kek = await _keyEnvelope.deriveKek(
      password: password,
      saltB64: saltB64,
      kdfParams: kdfParams,
    );
    final wrapped = await _keyEnvelope.wrapAmk(amkBytes: amk, kek: kek);
    await _api.putKeyBundle({
      'version': 1,
      'kdf_name': KeyEnvelopeService.kdfName,
      'kdf_salt': saltB64,
      'kdf_params': kdfParams,
      'wrap_alg': KeyEnvelopeService.wrapAlg,
      'amk_nonce': wrapped.nonceB64,
      'amk_cipher_text': wrapped.cipherTextB64,
      'amk_mac': wrapped.macB64,
    });
    await _cacheAmk(UnlockedAmk(amkBytes: amk, version: 1));
  }

  Future<void> _unwrapAndCacheBundle({
    required Map<String, dynamic> bundle,
    required String password,
  }) async {
    final kdfName = bundle['kdf_name'] as String?;
    final wrapAlg = bundle['wrap_alg'] as String?;
    final kdfSalt = bundle['kdf_salt'] as String?;
    final kdfParamsRaw = bundle['kdf_params'];
    final nonce = bundle['amk_nonce'] as String?;
    final cipher = bundle['amk_cipher_text'] as String?;
    final mac = bundle['amk_mac'] as String?;
    final version = (bundle['version'] as num?)?.toInt() ?? 1;
    if (kdfName != KeyEnvelopeService.kdfName ||
        wrapAlg != KeyEnvelopeService.wrapAlg ||
        kdfSalt == null ||
        kdfParamsRaw is! Map ||
        nonce == null ||
        cipher == null ||
        mac == null) {
      return; // Unsupported/incomplete bundle; safe skip.
    }
    final kdfParams = Map<String, dynamic>.from(kdfParamsRaw);
    final kek = await _keyEnvelope.deriveKek(
      password: password,
      saltB64: kdfSalt,
      kdfParams: kdfParams,
    );
    final amk = await _keyEnvelope.unwrapAmk(
      wrapped: WrappedBlob(nonceB64: nonce, cipherTextB64: cipher, macB64: mac),
      kek: kek,
    );
    await _cacheAmk(UnlockedAmk(amkBytes: amk, version: version));
  }

  /// Best-effort sync using the app's local SQLite DB.
  Future<CottonSyncResult> syncNowAuto() async {
    final db = await locator<SqfliteService>().initialize();
    return syncNow(db);
  }

  /// A sync that surely includes the latest changes, here and on the server. One
  /// that is already running may have missed them, so wait for it first.
  Future<CottonSyncResult> syncLatest() async {
    while (_inFlight != null) {
      await _inFlight;
    }
    return syncNowAuto();
  }

  /// Debounced background sync after local mutations.
  void scheduleSync({Duration delay = const Duration(seconds: 2)}) {
    _debounce?.cancel();
    _debounce = Timer(delay, () {
      unawaited(syncLatest());
    });
  }

  /// Restore backend session (if any) and sync. Safe to call on app/login restore.
  Future<CottonSyncResult> restoreAndSync() async {
    final restored = await restoreSession();
    if (!restored) return const CottonSyncResult(skipped: true);
    if (_api.token == null || _api.token!.isEmpty) {
      final bool refreshed;
      try {
        refreshed = await _api.refreshSession();
      } catch (_) {
        return const CottonSyncResult(skipped: true);
      }
      if (!refreshed) {
        if (!_api.hasSession) {
          await clearSession();
        }
        return const CottonSyncResult(skipped: true);
      }
    }
    return syncNowAuto();
  }

  void dispose() {
    _debounce?.cancel();
    unawaited(_pulledNotes.close());
    unawaited(_pulledSettings.close());
    unawaited(_removedNotes.close());
  }

  /// Best-effort sync. Never throws to callers that want fire-and-forget.
  Future<CottonSyncResult> syncNow(Database db) async {
    if (_inFlight != null) {
      await _inFlight;
      return const CottonSyncResult(skipped: true);
    }
    final completer = Completer<void>();
    _inFlight = completer.future;
    try {
      // Two tabs would both add the same new note, here and on the server.
      return await _tabLock.run('cotton.sync', () => _sync(db));
    } finally {
      completer.complete();
      _inFlight = null;
    }
  }

  Future<CottonSyncResult> _sync(Database db) async {
    try {
      final hasSession = await restoreSession();
      if (!hasSession) {
        return const CottonSyncResult(skipped: true, error: 'Not signed in');
      }
      // Ensure access token is fresh when only refresh token is present.
      if (_api.token == null || _api.token!.isEmpty) {
        final refreshed = await _api.refreshSession();
        if (!refreshed) {
          if (!_api.hasSession) {
            await clearSession();
          }
          return const CottonSyncResult(skipped: true, error: 'No backend session');
        }
      }

      if (await _loadCachedAmk() == null) {
        // Without the AMK, pulled notes would be skipped for good and pushed
        // notes would be unreadable elsewhere. The next login unlocks it.
        return const CottonSyncResult(
          skipped: true,
          error: 'Encryption key unavailable; sign in again to sync',
        );
      }
      final userId = _localUserId!;
      final pulled = await _pullAndApply(db);
      if (!pulled.complete) {
        // Push only once every remote note is known, so legacy rows are matched
        // to their server copy before they could get a new remote ID.
        return CottonSyncResult(pulled: pulled.pulled);
      }
      final pushed = await _pushChanged(db, userId);
      if (await _settings.sync(
            userId: userId,
            amk: _cachedAmk!.amkBytes,
            scoped: _scoped,
          ) &&
          !_pulledSettings.isClosed) {
        _pulledSettings.add(null);
      }
      return CottonSyncResult(
        pulled: pulled.pulled,
        pushed: pushed.pushed,
        conflicts: pushed.conflicts,
      );
    } catch (e) {
      // If refresh failed definitively inside API calls, keep storage consistent.
      if (!_api.hasSession) {
        try {
          await clearSession();
        } catch (_) {}
      }
      debugPrint('[CottonSync] sync failed: $e');
      return CottonSyncResult(error: e.toString());
    }
  }

  Future<_PullStats> _pullAndApply(Database db) async {
    await _restartForRecycleBin();
    await _restartForUnreadableNotes(db);
    var since = await _secureStorage.read(_kCursorSince);
    var sinceId = await _secureStorage.read(_kCursorSinceId);
    var cursor = await _secureStorage.read(_kCursorOpaque);
    // Legacy fallback: if we only have `since`, keep using it without sinceId.
    var pulled = 0;
    var guard = 0;
    var complete = false;
    while (true) {
      guard++;
      if (guard > 20) break; // safety cap
      final data = await _api.pullSync(
        since: since,
        sinceId: sinceId,
        cursor: cursor,
        limit: 100,
      );
      final items = ((data['items'] as List?) ?? const [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
      final before = pulled;
      try {
        for (final item in items) {
          final applied = await _applyRemoteItem(db, item);
          if (applied) pulled++;
        }
      } finally {
        // Also when a later note fails: the earlier ones are stored.
        if (pulled > before && !_pulledNotes.isClosed) _pulledNotes.add(null);
      }

      // Advance cursor only after the whole page was applied successfully.
      final nextSince = data['nextSince'];
      final nextId = data['nextId'];
      final nextCursor = data['nextCursor'];

      if (nextSince is String && nextSince.isNotEmpty) {
        since = nextSince;
        await _secureStorage.save(_kCursorSince, nextSince);
      } else {
        // No timestamp cursor returned; keep legacy key as-is.
      }
      if (nextId is String && nextId.isNotEmpty) {
        sinceId = nextId;
        await _secureStorage.save(_kCursorSinceId, nextId);
      } else if (nextSince is String && nextSince.isNotEmpty) {
        // Server returned a since but no id (legacy server) - drop stale sinceId.
        sinceId = null;
        await _secureStorage.delete(_kCursorSinceId);
      }
      if (nextCursor is String && nextCursor.isNotEmpty) {
        cursor = nextCursor;
        await _secureStorage.save(_kCursorOpaque, nextCursor);
      } else if (nextSince is String && nextSince.isNotEmpty) {
        cursor = null;
        await _secureStorage.delete(_kCursorOpaque);
      }

      final hasMore = data['hasMore'] == true;
      if (!hasMore || items.isEmpty) {
        complete = true;
        break;
      }
    }
    return _PullStats(pulled, complete: complete);
  }

  /// Earlier releases erased a note here when another device moved it to the
  /// recycle bin. Pulls from the start once, to get those notes into the bin.
  Future<void> _restartForRecycleBin() async {
    if (await _secureStorage.read(_kBinPulled) != null) return;
    await _clearCursors();
    await _secureStorage.save(_kBinPulled, '1');
  }

  Future<void> _clearCursors() async {
    await _secureStorage.delete(_kCursorSince);
    await _secureStorage.delete(_kCursorSinceId);
    await _secureStorage.delete(_kCursorOpaque);
  }

  /// The server still has synced notes whose key no longer opens here. Pulls
  /// from the start to get them back, once for each lost key.
  Future<void> _restartForUnreadableNotes(Database db) async {
    final rows = await db.rawQuery(
      'SELECT e.userId, e.wrappedKey '
      'FROM ${SqfliteService.databasecottonTableName} e '
      'JOIN ${SqfliteService.databaseSyncRemoteMapTableName} m '
      "ON m.local_id = e.id AND m.entity = 'encryptbox' "
      'WHERE e.userId = ? AND e.wrappedKey IS NOT NULL',
      [_localUserId],
    );
    final lost = <String>{};
    for (final row in rows) {
      if (await _openNoteKey(row) == null) {
        lost.add((row['wrappedKey'] as String).split('.').last);
      }
    }
    if (lost.isEmpty) return;

    final stored = await _secureStorage.read(_kRecoveryTried);
    final tried = stored == null
        ? const <String>{}
        : Set<String>.from(jsonDecode(stored) as List);
    if (tried.containsAll(lost)) return;

    await _clearCursors();
    await _secureStorage.save(_kRecoveryTried, jsonEncode(lost.toList()));
  }

  /// The key of a local note, or null if it is gone. Throws when the storage
  /// fails, so that a sync stops instead of treating the note as lost.
  Future<List<int>?> _openNoteKey(Map<String, Object?> row) async {
    try {
      return await _vault.openRow(row);
    } on NoteKeyUnavailableException {
      return null;
    }
  }

  Future<_PushStats> _pushChanged(Database db, int userId) async {
    final rows = await db.query(
      SqfliteService.databasecottonTableName,
      where: 'userId = ?',
      whereArgs: [userId],
    );
    final outboxRows = await db.rawQuery(
      'SELECT o.* FROM ${SqfliteService.databaseSyncOutboxTableName} o '
      'JOIN ${SqfliteService.databasecottonTableName} e ON e.id = o.local_id '
      'WHERE o.entity = ? AND o.op = ? AND e.userId = ?',
      ['encryptbox', 'destroy', userId],
    );

    if (rows.isEmpty && outboxRows.isEmpty) return const _PushStats(0, 0);

    final lastPushAt = _parseDate(await _secureStorage.read(_kLastPushAt));
    final pendingByRemoteId = <String, Map<String, dynamic>>{};
    final outboxByRemoteId = <String, Map<String, dynamic>>{};

    for (final o in outboxRows) {
      // The outbox `remote_id` is only a local dedupe key; the map is the truth.
      final remoteId = await _ensureRemoteId(db, o['local_id'] as int);
      outboxByRemoteId[remoteId] = Map<String, dynamic>.from(o);
    }

    // 1) Changed local rows (ciphertext-only). Never includes secretKey.
    for (final row in rows) {
      final updatedAt = _parseDate(row['updatedAt']);
      final shouldPush = lastPushAt == null ||
          updatedAt == null ||
          updatedAt.toUtc().isAfter(lastPushAt.toUtc());
      if (!shouldPush) continue;
      final noteKey = await _openNoteKey(row);
      // Without its key the note would replace a readable copy on the server.
      if (noteKey == null) continue;
      final remoteId = await _ensureRemoteId(db, row['id'] as int);
      pendingByRemoteId[remoteId] =
          await _toCipherPayloadWithEnvelope(row, remoteId, noteKey);
    }

    // 2) Durable outbox tombstones. Merge/dedupe by remoteId preferring newest updatedAt.
    for (final entry in outboxByRemoteId.entries) {
      final remoteId = entry.key;
      final outbox = entry.value;
      final payload = _decodeOutboxPayload(outbox['payload_json']);
      if (payload == null) continue;
      payload['id'] = remoteId;
      _assertCiphertextOnly(payload);

      final existing = pendingByRemoteId[remoteId];
      if (existing == null) {
        // If local row was restored (not deleted) after outbox was created but
        // outbox wasn't canceled (defensive), skip stale tombstone.
        final localRow = await _findLocalRowByRemoteId(db, remoteId);
        if (localRow != null && localRow['deletedAt'] == null) {
          await _deleteDestroyOutbox(db, remoteId);
          continue;
        }
        pendingByRemoteId[remoteId] = payload;
        continue;
      }

      final existingUpdatedAt = _parseDate(existing['updatedAt']);
      final outboxUpdatedAt = _parseDate(payload['updatedAt']);
      final bool outboxWins;
      if (outboxUpdatedAt == null) {
        outboxWins = false;
      } else if (existingUpdatedAt == null) {
        outboxWins = true;
      } else if (outboxUpdatedAt.toUtc().isAfter(existingUpdatedAt.toUtc())) {
        outboxWins = true;
      } else if (outboxUpdatedAt.toUtc().isAtSameMomentAs(existingUpdatedAt.toUtc())) {
        // Tie: prefer tombstone so a destroy is not dropped.
        outboxWins = payload['deletedAt'] != null;
      } else {
        outboxWins = false;
      }
      if (outboxWins) {
        pendingByRemoteId[remoteId] = payload;
      }
    }

    if (pendingByRemoteId.isEmpty) {
      // Opportunistic cleanup: if an outbox remains but row is restored, cancel it.
      await _cleanupStaleDestroyOutbox(db, outboxByRemoteId);
      return const _PushStats(0, 0);
    }

    final pending = pendingByRemoteId.values.toList();

    var pushed = 0;
    var conflicts = 0;
    final acceptedIds = <String>{};
    final conflictIds = <String>{};

    // Batch in chunks of 100.
    for (var i = 0; i < pending.length; i += 100) {
      final chunk = pending.sublist(i, i + 100 > pending.length ? pending.length : i + 100);
      final res = await _api.pushSync(chunk);
      final acceptedItems = ((res['accepted'] as List?) ?? const [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
      final sent = {for (final item in chunk) item['id']: item};
      final conflictItems = <Map<String, dynamic>>[];
      for (final raw in ((res['conflicts'] as List?) ?? const []).whereType<Map>()) {
        final conflict = Map<String, dynamic>.from(raw);
        final id = conflict['id'];
        if (id is String && _isSameVersion(sent[id], conflict['server'])) {
          // The server already has exactly this.
          acceptedIds.add(id);
        } else {
          conflictItems.add(conflict);
        }
      }

      for (final a in acceptedItems) {
        final id = a['id'];
        if (id is String) acceptedIds.add(id);
      }
      // If server omits IDs but reports full-chunk acceptance, trust count only
      // when there are no conflicts and counts match exactly.
      if (acceptedIds.isEmpty &&
          acceptedItems.length == chunk.length &&
          conflictItems.isEmpty) {
        for (final p in chunk) {
          final id = p['id'];
          if (id is String) acceptedIds.add(id);
        }
      }

      pushed += acceptedItems.length;
      conflicts += conflictItems.length;
      for (final conflict in conflictItems) {
        final cid = conflict['id'];
        if (cid is String) conflictIds.add(cid);
        final server = conflict['server'];
        if (server is Map) {
          final serverMap = Map<String, dynamic>.from(server);
          await _applyRemoteItem(
            db,
            serverMap,
            serverAuthoritative: true,
          );
          if (cid is String) {
            if (_isDestroyed(serverMap)) {
              // Deleted forever on the server: safe to clear outbox + purge.
              await _clearDestroyOutboxAndPurge(db, remoteId: cid);
            } else {
              // Server won with a note that still exists; drop stale destroy outbox.
              await _deleteDestroyOutbox(db, cid);
            }
          }
        } else if (cid is String && conflict['reason'] == 'ownership_conflict') {
          // The ID belongs to another account (e.g. this note was first synced
          // under a different username). Forget it; the next sync assigns a new
          // one. The local note is left untouched.
          await _forgetMapping(db, cid);
        }
      }
    }

    // Clear outbox + purge local rows only for accepted destroy outbox entries.
    for (final remoteId in acceptedIds) {
      if (conflictIds.contains(remoteId)) continue;
      if (outboxByRemoteId.containsKey(remoteId)) {
        await _clearDestroyOutboxAndPurge(db, remoteId: remoteId);
      }
    }

    // Advance watermark only based on accepted results, and never past failed/unaccepted items.
    final watermark = _computePushWatermark(
      pending: pending,
      acceptedIds: acceptedIds,
      conflictIds: conflictIds,
    );
    if (watermark != null) {
      await _secureStorage.save(_kLastPushAt, watermark.toUtc().toIso8601String());
    }

    // Bump attempt/error metadata for outbox entries that were not accepted.
    await _markOutboxAttempts(db, outboxByRemoteId, acceptedIds: acceptedIds, conflictIds: conflictIds);

    return _PushStats(pushed, conflicts);
  }

  /// Whether the server's record is the one just sent. A new encryption always
  /// has a new nonce, so the content itself need not be compared.
  static bool _isSameVersion(Map<String, dynamic>? sent, Object? server) {
    if (sent == null || server is! Map) return false;
    bool sameMoment(String key) =>
        _parseDate(sent[key]) == _parseDate(server[key]);
    bool sameBytes(String key) =>
        server[key] is List &&
        listEquals(_decodeBytes(sent[key]), _decodeBytes(server[key]));
    return sent['updatedAt'] != null &&
        sameMoment('updatedAt') &&
        sameMoment('deletedAt') &&
        sameBytes('nonce') &&
        sameBytes('mac');
  }

  static DateTime? _computePushWatermark({
    required List<Map<String, dynamic>> pending,
    required Set<String> acceptedIds,
    required Set<String> conflictIds,
  }) {
    if (acceptedIds.isEmpty) return null;

    DateTime? maxAcceptedAt;
    DateTime? minUnacceptedAt;

    for (final item in pending) {
      final id = item['id'];
      final updatedAt = _parseDate(item['updatedAt']);
      final bool isAccepted = id is String && acceptedIds.contains(id) && !conflictIds.contains(id);
      if (isAccepted) {
        if (updatedAt != null && (maxAcceptedAt == null || updatedAt.isAfter(maxAcceptedAt))) {
          maxAcceptedAt = updatedAt;
        }
        continue;
      }

      // Unaccepted/failed/conflicted/unknown item: do not advance past it.
      minUnacceptedAt = _minDate(
        minUnacceptedAt,
        updatedAt ?? DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      );
    }

    if (maxAcceptedAt == null) return null;
    if (minUnacceptedAt != null && !maxAcceptedAt.isBefore(minUnacceptedAt)) {
      // Would advance past (or to) an unaccepted item; keep watermark unchanged.
      return null;
    }
    return maxAcceptedAt;
  }

  static DateTime? _minDate(DateTime? a, DateTime b) {
    if (a == null || b.isBefore(a)) return b;
    return a;
  }

  Future<bool> _applyRemoteItem(
    Database db,
    Map<String, dynamic> item, {
    bool serverAuthoritative = false,
  }) async {
    _assertCiphertextOnly(item);
    final remoteId = item['id'];
    if (remoteId is! String || remoteId.isEmpty) return false;

    final localId = await _resolveLocalId(db, remoteId);
    if (localId == null) {
      final adopted = await _adoptLegacyRow(db, remoteId, item);
      if (adopted == _Adoption.duplicate) return false;
      if (adopted == _Adoption.adopted) {
        return _applyRemoteItem(db, item,
            serverAuthoritative: serverAuthoritative);
      }
      // No local row. Try to materialize from envelope+AMK (E2E key envelope).
      return await _materializeRemoteItem(db, remoteId, item);
    }

    final existingRows = await db.query(
      SqfliteService.databasecottonTableName,
      where: 'id = ?',
      whereArgs: [localId],
      limit: 1,
    );
    if (existingRows.isEmpty) {
      // Mapping existed but row was purged; try re-materialize from envelope.
      return await _materializeRemoteItem(db, remoteId, item);
    }
    final existing = existingRows.first;

    final remoteUpdatedAt = _parseDate(item['updatedAt']);
    final localUpdatedAt = _parseDate(existing['updatedAt']);
    if (!serverAuthoritative && remoteUpdatedAt != null && localUpdatedAt != null) {
      if (!remoteUpdatedAt.toUtc().isAfter(localUpdatedAt.toUtc())) {
        if (!_isDestroyed(item) && await _openNoteKey(existing) == null) {
          return _restoreContent(
            db,
            existing,
            item,
            localIsNewer: localUpdatedAt.isAfter(remoteUpdatedAt),
          );
        }
        return false; // local is same/newer; keep local (LWW)
      }
    }

    // An edit on another device re-encrypts with that device's key, so the key
    // must follow the ciphertext. Without an envelope the local key is kept.
    var keyColumns = <String, Object?>{};
    if (_hasEnvelope(item)) {
      final dek = await _unwrapItemDek(item);
      if (dek == null) return false; // keep the readable local copy
      keyColumns = await _keyColumns(db, existing['userId'] as int, dek);
    }

    await db.update(
      SqfliteService.databasecottonTableName,
      {
        'algorithm': item['algorithm'] ?? existing['algorithm'],
        'codecrypt': item['codecrypt'] ?? existing['codecrypt'],
        'cipherText': jsonEncode(_asBytes(item['cipherText'], fallback: existing['cipherText'])),
        'nonce': jsonEncode(_asBytes(item['nonce'], fallback: existing['nonce'])),
        'mac': jsonEncode(_asBytes(item['mac'], fallback: existing['mac'])),
        'latestDecryptionAt': item['latestDecryptionAt'] ?? existing['latestDecryptionAt'],
        'scheduleAt': item.containsKey('scheduleAt') ? item['scheduleAt'] : existing['scheduleAt'],
        'deletedAt': item.containsKey('deletedAt') ? item['deletedAt'] : existing['deletedAt'],
        'reminderEnabled': item.containsKey('reminderEnabled')
            ? ((item['reminderEnabled'] == true) ? 1 : 0)
            : existing['reminderEnabled'],
        'updatedAt': (remoteUpdatedAt ?? DateTime.now().toUtc()).toUtc().toIso8601String(),
        ...keyColumns,
      },
      where: 'id = ?',
      whereArgs: [localId],
    );

    if (_isDeleted(item) && !_removedNotes.isClosed) _removedNotes.add(localId);

    // Deleted forever elsewhere: clear a matching destroy outbox and purge the
    // local row (safe: server is authoritative for this).
    if (_isDestroyed(item)) {
      await _clearDestroyOutboxAndPurge(db, remoteId: remoteId);
    } else {
      // The note still exists, maybe in the recycle bin. That cancels any stale
      // destroy outbox.
      await _deleteDestroyOutbox(db, remoteId);
    }

    return true;
  }

  /// Deleted in either way: moved to the recycle bin, or forever.
  static bool _isDeleted(Map<String, dynamic> item) =>
      _parseDate(item['deletedAt']) != null;

  /// Whether a note was deleted forever, rather than moved to the recycle bin.
  ///
  /// Nothing can be done to a note in the bin except restoring it or deleting it
  /// forever, so a change after `deletedAt` means the latter. Moving to the bin
  /// makes `deletedAt` the later one; see EncryptBoxRepository.
  static bool _isDestroyed(Map<String, dynamic> item) {
    final deletedAt = _parseDate(item['deletedAt']);
    if (deletedAt == null) return false;
    final updatedAt = _parseDate(item['updatedAt']);
    if (updatedAt == null) return false;
    if (updatedAt != deletedAt) return updatedAt.isAfter(deletedAt);

    // Earlier releases gave both the same date, also when they erased a
    // scheduled note after it was opened or had expired. Such a note must not
    // come back.
    final scheduleAt = _parseDate(item['scheduleAt']);
    if (scheduleAt == null) return false;
    return _parseDate(item['latestDecryptionAt']) != null ||
        !deletedAt.isBefore(scheduleAt.subtract(const Duration(minutes: 5)));
  }

  /// How a note key from the server is stored on this device.
  Future<Map<String, Object?>> _keyColumns(
    Database db,
    int userId,
    List<int> noteKey,
  ) async => {
    'secretKey': '[]',
    'wrappedKey': await _vault.wrap(db, userId, noteKey),
  };

  /// Takes the content of a note from the server because the local copy can no
  /// longer be opened. Dates and a deletion made here are kept.
  Future<bool> _restoreContent(
    Database db,
    Map<String, Object?> local,
    Map<String, dynamic> item, {
    required bool localIsNewer,
  }) async {
    final noteKey = await _unwrapItemDek(item);
    if (noteKey == null) return false;
    final now = DateTime.now().toUtc();
    // A note in the recycle bin has to stay one that is in the bin.
    final inBin = _isDeleted(local) && !_isDestroyed(local);
    await db.update(
      SqfliteService.databasecottonTableName,
      {
        'algorithm': item['algorithm'],
        'codecrypt': item['codecrypt'],
        'cipherText': jsonEncode(_decodeBytes(item['cipherText'])),
        'nonce': jsonEncode(_decodeBytes(item['nonce'])),
        'mac': jsonEncode(_decodeBytes(item['mac'])),
        ...await _keyColumns(db, local['userId'] as int, noteKey),
        // Skipped by earlier pushes, so make sure the next one takes it along.
        if (localIsNewer) ...{
          'updatedAt': now.toIso8601String(),
          if (inBin)
            'deletedAt': now
                .add(const Duration(milliseconds: 1))
                .toIso8601String(),
        },
      },
      where: 'id = ?',
      whereArgs: [local['id']],
    );
    return true;
  }

  Future<bool> _materializeRemoteItem(
    Database db,
    String remoteId,
    Map<String, dynamic> item,
  ) async {
    // Deleted forever, so do not bring it back.
    if (_isDestroyed(item)) return false;

    // Missing/corrupted envelope or wrong key: safe skip.
    final dekBytes = await _unwrapItemDek(item);
    if (dekBytes == null) return false;

    final userId = _localUserId;
    if (userId == null) return false;

    final remoteUpdatedAt = _parseDate(item['updatedAt']) ?? DateTime.now().toUtc();
    final row = <String, dynamic>{
      'algorithm': item['algorithm'],
      'userId': userId,
      'codecrypt': item['codecrypt'],
      'cipherText': jsonEncode(_asBytes(item['cipherText'], fallback: '[]')),
      'nonce': jsonEncode(_asBytes(item['nonce'], fallback: '[]')),
      'mac': jsonEncode(_asBytes(item['mac'], fallback: '[]')),
      ...await _keyColumns(db, userId, dekBytes),
      'latestDecryptionAt': item['latestDecryptionAt'],
      'scheduleAt': item['scheduleAt'],
      'deletedAt': item['deletedAt'],
      'reminderEnabled': (item['reminderEnabled'] == true) ? 1 : 0,
      'updatedAt': remoteUpdatedAt.toUtc().toIso8601String(),
    };

    try {
      await db.transaction((txn) async {
        final localId =
            await txn.insert(SqfliteService.databasecottonTableName, row);
        await _saveMapping(txn, remoteId: remoteId, localId: localId);
      });
      return true;
    } catch (e) {
      debugPrint('[CottonSync] materialize failed: ${e.runtimeType}');
      return false;
    }
  }

  static bool _hasEnvelope(Map<String, dynamic> item) =>
      ['dekWrapNonce', 'dekWrapCipherText', 'dekWrapMac'].every((k) {
        final v = item[k];
        return v is String && v.isNotEmpty;
      });

  /// The note key from the item's envelope, or null if it cannot be opened.
  Future<List<int>?> _unwrapItemDek(Map<String, dynamic> item) async {
    if (!_hasEnvelope(item)) return null;
    final amk = _cachedAmk ?? await _loadCachedAmk();
    if (amk == null) return null;
    try {
      return await _keyEnvelope.unwrapDek(
        wrapped: WrappedBlob(
          nonceB64: item['dekWrapNonce'] as String,
          cipherTextB64: item['dekWrapCipherText'] as String,
          macB64: item['dekWrapMac'] as String,
        ),
        amkBytes: amk.amkBytes,
      );
    } catch (_) {
      return null;
    }
  }

  /// Links a server record that still has a pre-UUID remote ID to the local row
  /// it came from. The ID alone proves nothing (every device had the same ones),
  /// so the note key must match too, or the ciphertext if there is no envelope.
  Future<_Adoption> _adoptLegacyRow(
    Database db,
    String remoteId,
    Map<String, dynamic> item,
  ) async {
    // Current IDs are v4; only v5 and `local-` ones can be legacy.
    if (!remoteId.startsWith('local-') &&
        (remoteId.length != 36 || remoteId[14] != '5')) {
      return _Adoption.none;
    }
    final rows = await db.query(
      SqfliteService.databasecottonTableName,
      where: 'userId = ?',
      whereArgs: [_localUserId],
    );
    for (final row in rows) {
      final localId = row['id'] as int;
      if (!legacyRemoteIds(localId).contains(remoteId)) continue;
      final bool same;
      if (_hasEnvelope(item)) {
        final dek = await _unwrapItemDek(item);
        same = dek != null && listEquals(dek, await _openNoteKey(row));
      } else {
        same = ['cipherText', 'nonce', 'mac'].every((k) =>
            jsonEncode(_asBytes(item[k], fallback: '[]')) ==
            jsonEncode(_decodeBytes(row[k])));
      }
      if (!same) return _Adoption.none;
      // Already linked elsewhere: an old duplicate of a note we have.
      if (await _mappedRemoteId(db, localId) != null) return _Adoption.duplicate;
      await _saveMapping(db, remoteId: remoteId, localId: localId);
      return _Adoption.adopted;
    }
    return _Adoption.none;
  }

  Future<Map<String, dynamic>?> _findLocalRowByRemoteId(Database db, String remoteId) async {
    final localId = await _resolveLocalId(db, remoteId);
    if (localId == null) return null;
    final rows = await db.query(
      SqfliteService.databasecottonTableName,
      where: 'id = ?',
      whereArgs: [localId],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return rows.first;
  }

  Map<String, dynamic>? _decodeOutboxPayload(dynamic payloadJson) {
    if (payloadJson is! String || payloadJson.isEmpty) return null;
    try {
      final decoded = jsonDecode(payloadJson);
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
    } catch (_) {}
    return null;
  }

  Future<void> _deleteDestroyOutbox(Database db, String remoteId) async {
    final localId = await _resolveLocalId(db, remoteId);
    if (localId == null) return;
    await db.delete(
      SqfliteService.databaseSyncOutboxTableName,
      where: 'entity = ? AND op = ? AND local_id = ?',
      whereArgs: ['encryptbox', 'destroy', localId],
    );
  }

  Future<void> _clearDestroyOutboxAndPurge(Database db, {required String remoteId}) async {
    final localId = await _resolveLocalId(db, remoteId);
    if (localId == null) return;
    await db.transaction((txn) async {
      await txn.delete(
        SqfliteService.databaseSyncOutboxTableName,
        where: 'entity = ? AND op = ? AND local_id = ?',
        whereArgs: ['encryptbox', 'destroy', localId],
      );
      // Purge only if the local row is a tombstone (or already deleted-marked).
      final rows = await txn.query(
        SqfliteService.databasecottonTableName,
        columns: ['id', 'deletedAt'],
        where: 'id = ?',
        whereArgs: [localId],
        limit: 1,
      );
      if (rows.isEmpty) return;
      final deletedAt = rows.first['deletedAt'];
      if (deletedAt == null || (deletedAt is String && deletedAt.isEmpty)) {
        // Local row was restored; do not purge.
        return;
      }
      await txn.delete(
        SqfliteService.databasecottonTableName,
        where: 'id = ?',
        whereArgs: [localId],
      );
    });
  }

  Future<void> _cleanupStaleDestroyOutbox(
    Database db,
    Map<String, Map<String, dynamic>> outboxByRemoteId,
  ) async {
    for (final remoteId in outboxByRemoteId.keys) {
      final row = await _findLocalRowByRemoteId(db, remoteId);
      if (row == null) {
        await _deleteDestroyOutbox(db, remoteId);
        continue;
      }
      final deletedAt = row['deletedAt'];
      if (deletedAt == null || (deletedAt is String && deletedAt.isEmpty)) {
        // Restored locally; stale destroy outbox.
        await _deleteDestroyOutbox(db, remoteId);
      }
    }
  }

  Future<void> _markOutboxAttempts(
    Database db,
    Map<String, Map<String, dynamic>> outboxByRemoteId, {
    required Set<String> acceptedIds,
    required Set<String> conflictIds,
  }) async {
    if (outboxByRemoteId.isEmpty) return;
    final nowIso = DateTime.now().toUtc().toIso8601String();
    for (final remoteId in outboxByRemoteId.keys) {
      if (acceptedIds.contains(remoteId) && !conflictIds.contains(remoteId)) {
        continue; // already cleared
      }
      // Increment attempt count / record error marker.
      await db.rawUpdate(
        'UPDATE ${SqfliteService.databaseSyncOutboxTableName} '
        'SET attempt_count = attempt_count + 1, last_error = ?, last_attempt_at = ? '
        'WHERE entity = ? AND op = ? AND local_id = ?',
        ['push_not_accepted', nowIso, 'encryptbox', 'destroy', outboxByRemoteId[remoteId]!['local_id']],
      );
    }
  }

  Future<int?> _resolveLocalId(Database db, String remoteId) async {
    final rows = await db.query(
      SqfliteService.databaseSyncRemoteMapTableName,
      columns: ['local_id'],
      where: 'remote_id = ? AND entity = ?',
      whereArgs: [remoteId, 'encryptbox'],
      limit: 1,
    );
    return rows.isEmpty ? null : rows.first['local_id'] as int;
  }

  Future<String?> _mappedRemoteId(Database db, int localId) async {
    final rows = await db.query(
      SqfliteService.databaseSyncRemoteMapTableName,
      columns: ['remote_id'],
      where: 'local_id = ? AND entity = ?',
      whereArgs: [localId, 'encryptbox'],
      limit: 1,
    );
    return rows.isEmpty ? null : rows.first['remote_id'] as String;
  }

  Future<String> _ensureRemoteId(Database db, int localId) async {
    final existing = await _mappedRemoteId(db, localId);
    if (existing != null) return existing;
    final remoteId = _uuid.v4();
    await _saveMapping(db, remoteId: remoteId, localId: localId);
    return remoteId;
  }

  // Must not fail silently: an unsaved mapping would duplicate the note on
  // every sync.
  Future<void> _saveMapping(DatabaseExecutor db,
      {required String remoteId, required int localId}) async {
    await db.insert(
      SqfliteService.databaseSyncRemoteMapTableName,
      {
        'remote_id': remoteId,
        'local_id': localId,
        'entity': 'encryptbox',
        'created_at': DateTime.now().toUtc().toIso8601String(),
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> _forgetMapping(Database db, String remoteId) => db.delete(
        SqfliteService.databaseSyncRemoteMapTableName,
        where: 'remote_id = ? AND entity = ?',
        whereArgs: [remoteId, 'encryptbox'],
      );

  Future<Map<String, dynamic>> _toCipherPayloadWithEnvelope(
    Map<String, dynamic> row,
    String remoteId,
    List<int> noteKey,
  ) async {
    // syncNow does not get here without the AMK. A note must never be sent
    // without its key: other devices could not open it.
    final amk = _cachedAmk!;
    final wrapped = await _keyEnvelope.wrapDek(
      dekBytes: noteKey,
      amkBytes: amk.amkBytes,
    );
    return {
      ..._toCipherPayload(row, remoteId),
      'keyVersion': amk.version,
      'dekWrapAlg': KeyEnvelopeService.wrapAlg,
      'dekWrapNonce': wrapped.nonceB64,
      'dekWrapCipherText': wrapped.cipherTextB64,
      'dekWrapMac': wrapped.macB64,
    };
  }

  void _assertCiphertextOnly(Map<String, dynamic> payload) {
    const forbidden = {
      'plaintext',
      'plainText',
      'note',
      'message',
      'pin',
      'password',
      'secretKey',
      'secret_key',
      'wrappedKey',
      'wrapped_key',
      'key',
      'amk',
      'amk_raw',
      'masterKey',
      'master_key',
      'dek',
      'dek_raw',
      'privateKey',
      'private_key',
    };
    final hit = payload.keys.where(forbidden.contains).toList();
    if (hit.isNotEmpty) {
      throw StateError('Refusing to apply forbidden sync fields: $hit');
    }
  }

  static List<int> _decodeBytes(dynamic value) {
    if (value is List) {
      return value.cast<num>().map((e) => e.toInt()).toList();
    }
    if (value is String) {
      final decoded = jsonDecode(value);
      if (decoded is List) {
        return decoded.cast<num>().map((e) => e.toInt()).toList();
      }
    }
    throw StateError('Invalid byte field in local encryptbox row');
  }

  static List<int> _asBytes(dynamic value, {required dynamic fallback}) {
    if (value is List) {
      return value.cast<num>().map((e) => e.toInt()).toList();
    }
    return _decodeBytes(fallback);
  }

  static DateTime? _parseDate(dynamic value) {
    if (value is! String || value.isEmpty) return null;
    return DateTime.tryParse(value)?.toUtc();
  }
}

enum _Adoption { none, adopted, duplicate }

class _PullStats {
  const _PullStats(this.pulled, {required this.complete});
  final int pulled;
  final bool complete;
}

class _PushStats {
  const _PushStats(this.pushed, this.conflicts);
  final int pushed;
  final int conflicts;
}
