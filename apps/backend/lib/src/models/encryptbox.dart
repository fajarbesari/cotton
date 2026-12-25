/// Ciphertext-only DTO for an encrypted note ("encrypt box").
///
/// SECURITY (must preserve E2E encryption):
/// - Server stores ciphertext + metadata only.
/// - Server MUST NOT require or store: plaintext note body, PIN, or raw
///   decryption secret key.
/// - `secretKey` is intentionally omitted pending a sync-safe key design
///   (the mobile app currently stores it locally; do NOT sync it as-is).
class EncryptBoxDto {
  final String? id;
  final String? userId;
  final String algorithm;
  final int? codecrypt;
  final List<int> cipherText;
  final List<int> nonce;
  final List<int> mac;
  final DateTime? latestDecryptionAt;
  final DateTime? scheduleAt;
  final DateTime? deletedAt;
  final bool reminderEnabled;
  final DateTime? updatedAt;
  // E2E key envelope (ciphertext-only). Wraps the per-note DEK with the AMK.
  // Server stores these as opaque encrypted metadata; never raw keys.
  final int? keyVersion;
  final String? dekWrapAlg;
  final String? dekWrapNonce;
  final String? dekWrapCipherText;
  final String? dekWrapMac;

  const EncryptBoxDto({
    this.id,
    this.userId,
    required this.algorithm,
    this.codecrypt,
    required this.cipherText,
    required this.nonce,
    required this.mac,
    this.latestDecryptionAt,
    this.scheduleAt,
    this.deletedAt,
    this.reminderEnabled = false,
    this.updatedAt,
    this.keyVersion,
    this.dekWrapAlg,
    this.dekWrapNonce,
    this.dekWrapCipherText,
    this.dekWrapMac,
  });

  /// Validates and parses a ciphertext-only payload. Throws [FormatException]
  /// on invalid/missing fields. Unknown fields are ignored; forbidden secret/
  /// plaintext fields are explicitly rejected to prevent accidental storage.
  factory EncryptBoxDto.fromJson(Map<String, dynamic> json) {
    if (json.containsKey('secretKey') || json.containsKey('secret_key')) {
      throw const FormatException(
        'secretKey must not be sent to the server (E2E encryption constraint)',
      );
    }
    // Defensive: also reject obvious plaintext/secret fields if a client sends them.
    for (final forbidden in const [
      'plaintext',
      'plainText',
      'note',
      'pin',
      'message',
      'password',
      'key',
      'amk',
      'amk_raw',
      'masterKey',
      'master_key',
      'dek',
      'dek_raw',
      'privateKey',
      'private_key',
    ]) {
      if (json.containsKey(forbidden)) {
        throw FormatException(
          '$forbidden must not be sent to the server (E2E encryption constraint)',
        );
      }
    }

    final algorithm = json['algorithm'];
    if (algorithm is! String || algorithm.trim().isEmpty) {
      throw const FormatException('algorithm is required');
    }

    List<int> requireBytes(String name) {
      final value = json[name];
      if (value is! List || value.isEmpty) {
        throw FormatException(
            '$name is required and must be a non-empty array');
      }
      final bytes = <int>[];
      for (final item in value) {
        if (item is! int || item < 0 || item > 255) {
          throw FormatException('$name must contain byte values (0-255)');
        }
        bytes.add(item);
      }
      return bytes;
    }

    DateTime? parseDate(String name) {
      final value = json[name];
      if (value == null) return null;
      if (value is! String) {
        throw FormatException('$name must be an ISO-8601 string or null');
      }
      return DateTime.parse(value);
    }

    final codecrypt = json['codecrypt'];
    if (codecrypt != null && codecrypt is! int) {
      throw const FormatException('codecrypt must be an integer');
    }

    final reminderEnabled = json['reminderEnabled'];
    if (reminderEnabled != null && reminderEnabled is! bool) {
      throw const FormatException('reminderEnabled must be a boolean');
    }

    final id = json['id'];
    if (id != null && id is! String) {
      throw const FormatException('id must be a string');
    }
    final userId = json['userId'];
    if (userId != null && userId is! String) {
      throw const FormatException('userId must be a string');
    }

    final keyVersion = json['keyVersion'];
    if (keyVersion != null && keyVersion is! int) {
      throw const FormatException('keyVersion must be an integer');
    }
    String? optStr(String name) {
      final v = json[name];
      if (v == null) return null;
      if (v is! String || v.isEmpty) {
        throw FormatException('$name must be a non-empty string when present');
      }
      return v;
    }

    final dekWrapAlg = optStr('dekWrapAlg');
    final dekWrapNonce = optStr('dekWrapNonce');
    final dekWrapCipherText = optStr('dekWrapCipherText');
    final dekWrapMac = optStr('dekWrapMac');

    // Envelope fields must be all-present or all-absent to avoid partial state.
    final wrapFields = [dekWrapNonce, dekWrapCipherText, dekWrapMac];
    final anyWrap = wrapFields.any((e) => e != null);
    final allWrap = wrapFields.every((e) => e != null);
    if (anyWrap && !allWrap) {
      throw const FormatException(
        'dekWrapNonce/dekWrapCipherText/dekWrapMac must all be provided together',
      );
    }

    return EncryptBoxDto(
      id: id,
      userId: userId,
      algorithm: algorithm,
      codecrypt: codecrypt,
      cipherText: requireBytes('cipherText'),
      nonce: requireBytes('nonce'),
      mac: requireBytes('mac'),
      latestDecryptionAt: parseDate('latestDecryptionAt'),
      scheduleAt: parseDate('scheduleAt'),
      deletedAt: parseDate('deletedAt'),
      reminderEnabled: reminderEnabled ?? false,
      updatedAt: parseDate('updatedAt'),
      keyVersion: keyVersion,
      dekWrapAlg: dekWrapAlg,
      dekWrapNonce: dekWrapNonce,
      dekWrapCipherText: dekWrapCipherText,
      dekWrapMac: dekWrapMac,
    );
  }

  Map<String, dynamic> toJson() => {
        if (id != null) 'id': id,
        if (userId != null) 'userId': userId,
        'algorithm': algorithm,
        'codecrypt': codecrypt,
        'cipherText': cipherText,
        'nonce': nonce,
        'mac': mac,
        'latestDecryptionAt': latestDecryptionAt?.toUtc().toIso8601String(),
        'scheduleAt': scheduleAt?.toUtc().toIso8601String(),
        'deletedAt': deletedAt?.toUtc().toIso8601String(),
        'reminderEnabled': reminderEnabled,
        if (updatedAt != null)
          'updatedAt': updatedAt!.toUtc().toIso8601String(),
        if (keyVersion != null) 'keyVersion': keyVersion,
        if (dekWrapAlg != null) 'dekWrapAlg': dekWrapAlg,
        if (dekWrapNonce != null) 'dekWrapNonce': dekWrapNonce,
        if (dekWrapCipherText != null) 'dekWrapCipherText': dekWrapCipherText,
        if (dekWrapMac != null) 'dekWrapMac': dekWrapMac,
      };

  EncryptBoxDto copyWith({
    String? id,
    String? userId,
    String? algorithm,
    int? codecrypt,
    List<int>? cipherText,
    List<int>? nonce,
    List<int>? mac,
    DateTime? latestDecryptionAt,
    DateTime? scheduleAt,
    DateTime? deletedAt,
    bool? reminderEnabled,
    DateTime? updatedAt,
    int? keyVersion,
    String? dekWrapAlg,
    String? dekWrapNonce,
    String? dekWrapCipherText,
    String? dekWrapMac,
  }) {
    return EncryptBoxDto(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      algorithm: algorithm ?? this.algorithm,
      codecrypt: codecrypt ?? this.codecrypt,
      cipherText: cipherText ?? this.cipherText,
      nonce: nonce ?? this.nonce,
      mac: mac ?? this.mac,
      latestDecryptionAt: latestDecryptionAt ?? this.latestDecryptionAt,
      scheduleAt: scheduleAt ?? this.scheduleAt,
      deletedAt: deletedAt ?? this.deletedAt,
      reminderEnabled: reminderEnabled ?? this.reminderEnabled,
      updatedAt: updatedAt ?? this.updatedAt,
      keyVersion: keyVersion ?? this.keyVersion,
      dekWrapAlg: dekWrapAlg ?? this.dekWrapAlg,
      dekWrapNonce: dekWrapNonce ?? this.dekWrapNonce,
      dekWrapCipherText: dekWrapCipherText ?? this.dekWrapCipherText,
      dekWrapMac: dekWrapMac ?? this.dekWrapMac,
    );
  }
}
