import 'dart:async';

import 'package:cryptography/cryptography.dart';
import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/locator_service.dart';
import '../../../services/encryptor_service.dart';
import '../domain/models/cipher_model.dart';

part 'current_cipher_controller.g.dart';
part 'current_cipher_controller.freezed.dart';

@freezed
sealed class CipherState with _$CipherState {
  const factory CipherState({
    Cipher? cipher,
    SecretKey? secretKey,
    bool? isLoading,
    String? error,
  }) = _CipherState;
}

@riverpod
class CurrentCipherController extends _$CurrentCipherController {
  final _cipherModel = locator<CipherModel>();
  final _encryptor = locator<EncryptorService>();

  @override
  CipherState build() {
    unawaited(initialize());
    return const CipherState();
  }

  List<String> get ciphers => _cipherModel.names;

  Future<void> initialize() async {
    try {
      final values = await _encryptor.get();
      final cipher = values.isNotEmpty ? values[0] as Cipher : null;
      final secretKey = values.length > 1 ? values[1] as SecretKey : null;
      state = state.copyWith(cipher: cipher, secretKey: secretKey, error: null);
    } catch (e) {
      state = state.copyWith(error: e.toString());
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
    state = state.copyWith(isLoading: true, error: null);
    try {
      final sk = await _cipherModel.genererateSecretKey();
      state = state.copyWith(secretKey: sk, isLoading: false);
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
    }
  }
}
