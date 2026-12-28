import 'dart:async';

import 'package:cryptography/cryptography.dart';
import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/locator_service.dart';
import '../../authentication/providers/auth_controller.dart';
import '../domain/models/cipher_model.dart';

part 'current_cipher_controller.g.dart';
part 'current_cipher_controller.freezed.dart';

@freezed
sealed class CipherState with _$CipherState {
  const factory CipherState({
    Cipher? cipher,

    /// Identifies the account key without revealing it.
    String? keyFingerprint,
    bool? isLoading,
    String? error,
  }) = _CipherState;
}

@riverpod
class CurrentCipherController extends _$CurrentCipherController {
  final _cipherModel = locator<CipherModel>();

  int? _userId;

  @override
  CipherState build() {
    _userId = ref.watch(
      authStateControllerProvider.select((auth) => auth.user?.id),
    );
    unawaited(initialize());
    return const CipherState();
  }

  List<String> get ciphers => _cipherModel.names;

  Future<void> initialize() async {
    final session = ref;
    final userId = _userId;
    Cipher? cipher;
    try {
      cipher = await _cipherModel.currentAlgorithm();
      final fingerprint = userId == null
          ? null
          : await _cipherModel.keyFingerprint(userId);
      if (!session.mounted) return;
      state = state.copyWith(
        cipher: cipher,
        keyFingerprint: fingerprint,
        error: null,
      );
    } catch (e) {
      if (!session.mounted) return;
      state = state.copyWith(cipher: cipher, error: e.toString());
    }
  }

  Future<void> changeCipher(String cipher) async {
    try {
      final algorithm = await _cipherModel.changeAlgorithm(cipher);
      state = state.copyWith(cipher: algorithm, error: null);
    } catch (e) {
      state = state.copyWith(error: e.toString());
    }
  }

  Future<void> generateSecretKey() async {
    final userId = _userId;
    if (userId == null) return;
    state = state.copyWith(isLoading: true, error: null);
    try {
      final fingerprint = await _cipherModel.generateSecretKey(userId);
      state = state.copyWith(keyFingerprint: fingerprint, isLoading: false);
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
    }
  }
}

