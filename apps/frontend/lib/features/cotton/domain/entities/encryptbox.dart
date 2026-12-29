import 'dart:convert';
import 'package:freezed_annotation/freezed_annotation.dart';

import '../../../../services/note_cipher.dart';
import '../../../../services/note_key_vault.dart';

part 'encryptbox.freezed.dart';
part 'encryptbox.g.dart';

@freezed
abstract class EncryptBox with _$EncryptBox {
  const factory EncryptBox({
    int? id,
    required String algorithm,
    required int userId,
    required int codecrypt,
    required List<int> cipherText,
    required List<int> nonce,
    required List<int> mac,

    /// The note key as releases before [wrappedKey] stored it. Empty since.
    @Default(<int>[]) List<int> secretKey,

    /// The note key, wrapped by NoteKeyVault.
    String? wrappedKey,
    DateTime? latestDecryptionAt,
    DateTime? scheduleAt,
    DateTime? deletedAt,
    @Default(true) bool reminderEnabled,
  }) = _EncryptBox;

  factory EncryptBox.fromJson(Map<String, dynamic> json) =>
      _$EncryptBoxFromJson(json);
}

extension EncryptBoxDbX on EncryptBox {
  /// Dates are stored in UTC. A time without a zone would mean another moment to
  /// the server and to devices in other time zones.
  Map<String, dynamic> toDbMap() => {
    "id": id,
    "algorithm": algorithm,
    "userId": userId,
    "codecrypt": codecrypt,
    "cipherText": jsonEncode(cipherText),
    "nonce": jsonEncode(nonce),
    "mac": jsonEncode(mac),
    "secretKey": jsonEncode(secretKey),
    "wrappedKey": wrappedKey,
    "latestDecryptionAt": latestDecryptionAt?.toUtc().toIso8601String(),
    "scheduleAt": scheduleAt?.toUtc().toIso8601String(),
    "deletedAt": deletedAt?.toUtc().toIso8601String(),
    "reminderEnabled": reminderEnabled ? 1 : 0,
  };

  static EncryptBox fromDbMap(Map<String, dynamic> map) {
    final nonce = List<int>.from(jsonDecode(map["nonce"] as String));
    final secretKey = List<int>.from(jsonDecode(map["secretKey"] as String));
    final wrappedKey = map["wrappedKey"] as String?;
    return EncryptBox(
      id: map["id"] as int?,
      algorithm: CipherX.repairName(
        map['algorithm'] as String,
        keyLength: wrappedKey == null
            ? secretKey.length
            : NoteKeyVault.keyLengthOf(wrappedKey),
        nonceLength: nonce.length,
      ),
      userId: map["userId"] as int,
      codecrypt: map["codecrypt"],
      cipherText: List<int>.from(jsonDecode(map["cipherText"] as String)),
      nonce: nonce,
      mac: List<int>.from(jsonDecode(map["mac"] as String)),
      secretKey: secretKey,
      wrappedKey: wrappedKey,
      latestDecryptionAt: map["latestDecryptionAt"] != null
          ? DateTime.parse(map["latestDecryptionAt"] as String).toLocal()
          : null,
      scheduleAt: map["scheduleAt"] != null
          ? DateTime.parse(map["scheduleAt"] as String).toLocal()
          : null,
      deletedAt: map["deletedAt"] != null
          ? DateTime.parse(map["deletedAt"] as String).toLocal()
          : null,
      reminderEnabled: (map["reminderEnabled"] as int?) != 0,
    );
  }
}
