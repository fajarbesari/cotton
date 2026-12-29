import 'dart:async';
import 'package:cotton/core/entities/email_verification.dart';
import 'package:cotton/core/providers/cotton_sync_service_provider.dart';
import 'package:cotton/core/services/cotton_sync_service.dart';
import 'package:cotton/features/authentication/domain/entities/user.dart';
import 'package:flutter/foundation.dart';
import 'package:freezed_annotation/freezed_annotation.dart';
import '../domain/entities/login.dart';
import '../../../core/locator_service.dart';
import '../domain/models/auth_model.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'auth_controller.g.dart';
part 'auth_controller.freezed.dart';

@freezed
sealed class AuthState with _$AuthState {
  const factory AuthState({
    bool? isAuthenticated,
    User? user,
    @Default(false) bool isLoading,
    String? error,

    /// Set while a new account waits for the code sent to its email.
    EmailVerification? verification,
  }) = _AuthState;
}

@riverpod
class AuthStateController extends _$AuthStateController {
  final AuthModel _auth = locator<AuthModel>();

  /// The registration being verified. Kept when the screen is left, so going
  /// back and submitting the same details does not need another email.
  ({Login login, EmailVerification verification})? _pending;

  @override
  AuthState build() {
    unawaited(initialize());
    return AuthState();
  }

  void relog() => state = state.copyWith(isAuthenticated: false);

  void clearError() => state = state.copyWith(error: null);

  Future<void> initialize() async {
    try {
      final user = await _auth.get();

      state = switch (user) {
        User() => state.copyWith(isAuthenticated: true, user: user),
        null => state.copyWith(isAuthenticated: false, user: null),
      };
      if (user != null) {
        unawaited(_restoreBackendAndSync());
      }
    } catch (e) {
      state = state.copyWith(error: e.toString());
    }
  }

  Future<void> _restoreBackendAndSync() async {
    try {
      await ref.read(cottonSyncServiceProvider).restoreAndSync();
    } catch (e) {
      debugPrint('[CottonSync] restore/sync skipped: $e');
    }
  }

  Future<void> _backendSignInAndSync(Login login, User user) async {
    final localUserId = user.id;
    if (localUserId == null) return;
    try {
      final sync = ref.read(cottonSyncServiceProvider);
      final ok = await sync.signInOrRegisterBackend(
        username: login.username.trim(),
        password: login.password,
        localUserId: localUserId,
        // The account started offline, so its email was never verified.
        onVerificationNeeded: (v) => _askForCode(login, v),
      );
      if (ok) {
        await sync.syncNowAuto();
      }
    } catch (e) {
      debugPrint('[CottonSync] backend sign-in/sync skipped: $e');
    }
  }

  void _askForCode(Login login, EmailVerification verification) {
    _pending = (login: login, verification: verification);
    state = state.copyWith(
      verification: verification,
      isLoading: false,
      // Without a session this can only be left over from an earlier
      // registration.
      user: state.isAuthenticated == true ? state.user : null,
    );
  }

  Future<void> register(Login login) async {
    try {
      state = state.copyWith(isLoading: true, error: null);

      // The backend goes first, so an email it refuses never becomes an account
      // that exists on this device only.
      final checked = await _auth.checkRegistration(login);
      if (_pending case final p?
          when p.login == checked &&
              p.verification.expiresAt.isAfter(DateTime.now())) {
        _askForCode(checked, p.verification);
        return;
      }
      final sync = ref.read(cottonSyncServiceProvider);
      var codeSent = false;
      final registered = await sync.registerBackend(
        username: checked.username,
        password: checked.password,
        onVerificationNeeded: (v) {
          codeSent = true;
          _askForCode(checked, v);
        },
      );
      if (codeSent) return;
      final user = await _auth.registration(checked);

      state = state.copyWith(user: user, isLoading: false);
      if (registered) unawaited(_finishBackendSignIn(sync, checked, user));
    } catch (e) {
      state = state.copyWith(error: e.toString(), isLoading: false, user: null);
    }
  }

  /// Finishes a registration with the code from the email. Returns whether the
  /// account now exists.
  Future<bool> verifyEmail(String code) async {
    final pending = _pending;
    if (pending == null || state.isLoading) return false;
    try {
      state = state.copyWith(isLoading: true, error: null);
      final sync = ref.read(cottonSyncServiceProvider);
      await sync.verifyRegistration(pending.verification, code);
      _pending = null;
      // An account that started offline is already on this device.
      final user = state.isAuthenticated == true
          ? state.user!
          : await _auth.registration(pending.login);
      state = state.copyWith(user: user, verification: null, isLoading: false);
      unawaited(_finishBackendSignIn(sync, pending.login, user));
      return true;
    } catch (e) {
      state = state.copyWith(error: e.toString(), isLoading: false);
      return false;
    }
  }

  Future<void> resendCode() async {
    final pending = _pending;
    if (pending == null || state.isLoading) return;
    try {
      state = state.copyWith(isLoading: true, error: null);
      final verification = await ref
          .read(cottonSyncServiceProvider)
          .resendRegistrationCode(pending.verification);
      _askForCode(pending.login, verification);
    } catch (e) {
      state = state.copyWith(error: e.toString(), isLoading: false);
    }
  }

  void leaveVerification() =>
      state = state.copyWith(verification: null, error: null);

  /// Leaves the vault when another browser tab signed out. What that tab stored
  /// since, such as the session of another account, stays.
  Future<void> followOtherTabs() async {
    if (state.isAuthenticated != true || state.isLoading) return;
    if (!await _auth.endedInAnotherTab() || !ref.mounted) return;
    _pending = null;
    state = state.copyWith(
      isAuthenticated: false,
      user: null,
      verification: null,
    );
  }

  Future<void> logout() async {
    try {
      _pending = null;
      state = state.copyWith(isLoading: true, verification: null);
      _auth.deletation();
      unawaited(ref.read(cottonSyncServiceProvider).signOutBackend());
      state = state.copyWith(
        isLoading: false,
        isAuthenticated: false,
        user: null,
      );
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        isAuthenticated: true,
        error: e.toString(),
      );
    }
  }

  /// The account is not on this device, for example a new browser: the backend
  /// decides whether the credentials are valid.
  Future<void> _loginOnNewDevice(Login login) async {
    final username = login.username.trim();
    final sync = ref.read(cottonSyncServiceProvider);
    await sync.signInExistingBackend(
      username: username,
      password: login.password,
    );
    final user = await _auth.adoptVerified(login);
    state = state.copyWith(isAuthenticated: true, user: user, isLoading: false);
    unawaited(_finishBackendSignIn(sync, login, user));
  }

  Future<void> _finishBackendSignIn(
    CottonSyncService sync,
    Login login,
    User user,
  ) async {
    final localUserId = user.id;
    if (localUserId == null) return;
    try {
      final ok = await sync.finishBackendSignIn(
        username: login.username.trim(),
        password: login.password,
        localUserId: localUserId,
      );
      if (ok) await sync.syncNowAuto();
    } catch (e) {
      debugPrint('[CottonSync] first sync skipped: $e');
    }
  }

  Future<void> login(Login login) async {
    try {
      state = state.copyWith(isLoading: true);

      if (!await _auth.existsLocally(login.username)) {
        await _loginOnNewDevice(login);
        return;
      }

      final user = await _auth.authentication(login);

      state = switch (user) {
        User() => state.copyWith(
          isAuthenticated: true,
          user: user,
          isLoading: false,
        ),
        null => state.copyWith(
          isAuthenticated: false,
          user: null,
          isLoading: false,
        ),
      };
      if (user != null) {
        unawaited(_backendSignInAndSync(login, user));
      }
    } catch (e) {
      state = state.copyWith(
        error: e.toString(),
        isLoading: false,
        isAuthenticated: false,
      );
    }
  }
}
