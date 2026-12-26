import 'dart:async';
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
  }) = _AuthState;
}

@riverpod
class AuthStateController extends _$AuthStateController {
  final AuthModel _auth = locator<AuthModel>();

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
      );
      if (ok) {
        await sync.syncNowAuto();
      }
    } catch (e) {
      debugPrint('[CottonSync] backend sign-in/sync skipped: $e');
    }
  }

  Future<void> register(Login login) async {
    try {
      state = state.copyWith(isLoading: true, error: null);

      // The backend goes first, so an email it refuses never becomes an account
      // that exists on this device only.
      final checked = await _auth.checkRegistration(login);
      final sync = ref.read(cottonSyncServiceProvider);
      final registered = await sync.registerBackend(
        username: checked.username,
        password: checked.password,
      );
      final user = await _auth.registration(checked);

      state = state.copyWith(user: user, isLoading: false);
      if (registered) unawaited(_finishBackendSignIn(sync, checked, user));
    } catch (e) {
      state = state.copyWith(error: e.toString(), isLoading: false, user: null);
    }
  }

  Future<void> logout() async {
    try {
      state = state.copyWith(isLoading: true);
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
