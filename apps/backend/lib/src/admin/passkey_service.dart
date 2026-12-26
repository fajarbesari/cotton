import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as crypto;
import 'package:pointycastle/export.dart' as pc;

import '../db.dart';

/// Narrow WebAuthn/passkey service for Cotton admin console (Phase 1).
///
/// Limitations (intentional, documented):
/// - Supports ES256 (COSE alg -7 / P-256) only.
/// - Supports attestation format "none" only (no attestation trust chain).
/// - No passwordless discoverable-credential flow; login is username+password
///   step-up to passkey assertion.
/// - Sign-count regression is audited/rejected only when both counters are
///   non-zero (synced passkeys may report 0).
/// - This is admin-auth only. Never used for note encryption/key recovery.
class AdminPasskeyService {
  AdminPasskeyService(this.db);

  final AppDb db;

  static const int _challengeBytes = 32;
  static const String _typeCreate = 'webauthn.create';
  static const String _typeGet = 'webauthn.get';

  String generateChallengeB64Url() => _b64url(_secureBytes(_challengeBytes));

  String hashChallenge(String challengeB64Url) {
    final bytes = utf8.encode(challengeB64Url);
    return crypto.sha256.convert(bytes).toString();
  }

  Map<String, dynamic> buildRegistrationOptions({
    required String challengeB64Url,
    required String rpId,
    required String rpName,
    required AdminUserRecord admin,
    required List<AdminWebAuthnCredentialRecord> existingCredentials,
    int timeoutMs = 300000,
  }) {
    return {
      'publicKey': {
        'rp': {'id': rpId, 'name': rpName},
        'user': {
          // Stable opaque user handle (admin id bytes base64url). Not a secret.
          'id': _b64url(utf8.encode(admin.id)),
          'name': admin.username,
          'displayName': admin.username,
        },
        'challenge': challengeB64Url,
        'pubKeyCredParams': [
          {'type': 'public-key', 'alg': -7},
        ],
        'timeout': timeoutMs,
        'attestation': 'none',
        'excludeCredentials': [
          for (final c in existingCredentials.where((c) => !c.isRevoked))
            {
              'type': 'public-key',
              'id': c.credentialIdB64,
              if (_parseTransports(c.transportsJson).isNotEmpty)
                'transports': _parseTransports(c.transportsJson),
            }
        ],
        'authenticatorSelection': {
          'residentKey': 'preferred',
          'userVerification': 'required',
        },
      }
    };
  }

  Map<String, dynamic> buildAuthenticationOptions({
    required String challengeB64Url,
    required String rpId,
    required List<AdminWebAuthnCredentialRecord> credentials,
    int timeoutMs = 300000,
  }) {
    return {
      'publicKey': {
        'challenge': challengeB64Url,
        'timeout': timeoutMs,
        'rpId': rpId,
        'allowCredentials': [
          for (final c in credentials.where((c) => !c.isRevoked))
            {
              'type': 'public-key',
              'id': c.credentialIdB64,
              if (_parseTransports(c.transportsJson).isNotEmpty)
                'transports': _parseTransports(c.transportsJson),
            }
        ],
        'userVerification': 'required',
      }
    };
  }

  /// Verifies a WebAuthn registration response (attestation "none", ES256).
  Future<VerifiedRegistration> verifyRegistration({
    required Map<String, dynamic> credential,
    required String expectedChallengeB64Url,
    required String expectedRpId,
    required Set<String> allowedOrigins,
  }) async {
    final response = _asMap(credential['response'], 'credential.response');
    final clientDataJsonB64 = _asString(response['clientDataJSON'], 'clientDataJSON');
    final attestationObjectB64 = _asString(response['attestationObject'], 'attestationObject');
    final rawIdB64 = _asString(credential['rawId'] ?? credential['id'], 'rawId');

    final clientDataBytes = _b64urlDecode(clientDataJsonB64);
    final clientData = _decodeClientData(clientDataBytes);
    _verifyClientData(
      clientData,
      expectedType: _typeCreate,
      expectedChallengeB64Url: expectedChallengeB64Url,
      allowedOrigins: allowedOrigins,
    );

    final attestationObject = _cborDecode(_b64urlDecode(attestationObjectB64));
    if (attestationObject is! Map) {
      throw const FormatException('Invalid attestationObject');
    }
    final fmt = attestationObject['fmt'];
    if (fmt != 'none') {
      throw const FormatException('Unsupported attestation format');
    }
    final authData = attestationObject['authData'];
    if (authData is! List<int> && authData is! Uint8List) {
      throw const FormatException('Invalid authData');
    }
    final authDataBytes = Uint8List.fromList(List<int>.from(authData as List));

    final parsed = _parseAuthData(authDataBytes, requireAttestedCredential: true);
    _verifyRpId(parsed.rpIdHash, expectedRpId);
    if (!parsed.userPresent) {
      throw const FormatException('User presence required');
    }
    if (!parsed.userVerified) {
      throw const FormatException('User verification required');
    }

    final attested = parsed.attestedCredential!;
    if (attested.credentialId.isEmpty || attested.credentialId.length > 1023) {
      throw const FormatException('Invalid credential id');
    }
    final credentialIdB64 = _b64url(attested.credentialId);
    final rawIdBytes = _b64urlDecode(rawIdB64);
    if (!_bytesEqual(rawIdBytes, attested.credentialId)) {
      throw const FormatException('Credential id mismatch');
    }

    final coseKey = _decodeCoseEc2PublicKey(attested.credentialPublicKeyBytes);
    if (coseKey.alg != -7) {
      throw const FormatException('Unsupported credential algorithm');
    }

    final transports = <String>[];
    final rawTransports = response['transports'];
    if (rawTransports is List) {
      for (final t in rawTransports) {
        if (t is String && t.isNotEmpty && t.length <= 32) transports.add(t);
      }
    }

    return VerifiedRegistration(
      credentialIdB64: credentialIdB64,
      publicKeyCborB64: base64Encode(attested.credentialPublicKeyBytes),
      publicKeyAlg: coseKey.alg,
      signCount: parsed.signCount,
      aaguid: attested.aaguidHex,
      transports: transports,
    );
  }

  /// Verifies a WebAuthn authentication assertion (ES256).
  Future<VerifiedAssertion> verifyAuthentication({
    required Map<String, dynamic> credential,
    required String expectedChallengeB64Url,
    required String expectedRpId,
    required Set<String> allowedOrigins,
    required AdminWebAuthnCredentialRecord storedCredential,
  }) async {
    if (storedCredential.isRevoked) {
      throw const FormatException('Credential revoked');
    }
    final response = _asMap(credential['response'], 'credential.response');
    final clientDataJsonB64 = _asString(response['clientDataJSON'], 'clientDataJSON');
    final authenticatorDataB64 = _asString(response['authenticatorData'], 'authenticatorData');
    final signatureB64 = _asString(response['signature'], 'signature');
    final rawIdB64 = _asString(credential['rawId'] ?? credential['id'], 'rawId');

    final rawIdBytes = _b64urlDecode(rawIdB64);
    final expectedCredId = _b64urlDecode(storedCredential.credentialIdB64);
    if (!_bytesEqual(rawIdBytes, expectedCredId)) {
      throw const FormatException('Credential mismatch');
    }

    final clientDataBytes = _b64urlDecode(clientDataJsonB64);
    final clientData = _decodeClientData(clientDataBytes);
    _verifyClientData(
      clientData,
      expectedType: _typeGet,
      expectedChallengeB64Url: expectedChallengeB64Url,
      allowedOrigins: allowedOrigins,
    );

    final authDataBytes = _b64urlDecode(authenticatorDataB64);
    final parsed = _parseAuthData(authDataBytes, requireAttestedCredential: false);
    _verifyRpId(parsed.rpIdHash, expectedRpId);
    if (!parsed.userPresent) {
      throw const FormatException('User presence required');
    }
    if (!parsed.userVerified) {
      throw const FormatException('User verification required');
    }

    final coseKey = _decodeCoseEc2PublicKey(base64Decode(storedCredential.publicKeyCborB64));
    if (coseKey.alg != -7 || storedCredential.publicKeyAlg != -7) {
      throw const FormatException('Unsupported credential algorithm');
    }

    final clientDataHash = crypto.sha256.convert(clientDataBytes).bytes;
    final signedPayload = Uint8List(authDataBytes.length + clientDataHash.length);
    signedPayload.setRange(0, authDataBytes.length, authDataBytes);
    signedPayload.setRange(authDataBytes.length, signedPayload.length, clientDataHash);

    final signatureBytes = _b64urlDecode(signatureB64);
    final verified = await _verifyEs256(
      publicKey: coseKey,
      message: signedPayload,
      signature: signatureBytes,
    );
    if (!verified) {
      throw const FormatException('Invalid signature');
    }

    final storedCount = storedCredential.signCount;
    final newCount = parsed.signCount;
    if (storedCount != 0 && newCount != 0 && newCount <= storedCount) {
      // Possible cloned authenticator / sign-count regression.
      throw const FormatException('Sign count regression');
    }

    return VerifiedAssertion(
      credentialIdB64: storedCredential.credentialIdB64,
      newSignCount: newCount,
    );
  }

  // ---------- client data / authData ----------

  Map<String, dynamic> _decodeClientData(Uint8List bytes) {
    final decoded = jsonDecode(utf8.decode(bytes));
    if (decoded is! Map) throw const FormatException('Invalid clientDataJSON');
    return Map<String, dynamic>.from(decoded);
  }

  void _verifyClientData(
    Map<String, dynamic> clientData, {
    required String expectedType,
    required String expectedChallengeB64Url,
    required Set<String> allowedOrigins,
  }) {
    final type = clientData['type'];
    final challenge = clientData['challenge'];
    final origin = clientData['origin'];
    if (type != expectedType) {
      throw const FormatException('Invalid clientData type');
    }
    if (challenge is! String || challenge != expectedChallengeB64Url) {
      throw const FormatException('Challenge mismatch');
    }
    if (origin is! String || !allowedOrigins.contains(origin)) {
      throw const FormatException('Origin not allowed');
    }
    final crossOrigin = clientData['crossOrigin'];
    if (crossOrigin == true) {
      throw const FormatException('Cross-origin not allowed');
    }
  }

  void _verifyRpId(Uint8List actualRpIdHash, String expectedRpId) {
    final expected = Uint8List.fromList(crypto.sha256.convert(utf8.encode(expectedRpId)).bytes);
    if (!_bytesEqual(actualRpIdHash, expected)) {
      throw const FormatException('RP ID hash mismatch');
    }
  }

  _ParsedAuthData _parseAuthData(Uint8List bytes, {required bool requireAttestedCredential}) {
    if (bytes.length < 37) {
      throw const FormatException('Invalid authenticatorData');
    }
    final rpIdHash = Uint8List.sublistView(bytes, 0, 32);
    final flags = bytes[32];
    final signCount = ByteData.sublistView(bytes, 33, 37).getUint32(0, Endian.big);
    final userPresent = (flags & 0x01) != 0;
    final userVerified = (flags & 0x04) != 0;
    final attestedCredentialDataIncluded = (flags & 0x40) != 0;

    _AttestedCredential? attested;
    var offset = 37;
    if (attestedCredentialDataIncluded) {
      if (bytes.length < offset + 18) {
        throw const FormatException('Invalid attested credential data');
      }
      final aaguid = Uint8List.sublistView(bytes, offset, offset + 16);
      offset += 16;
      final credIdLen = ByteData.sublistView(bytes, offset, offset + 2).getUint16(0, Endian.big);
      offset += 2;
      if (bytes.length < offset + credIdLen) {
        throw const FormatException('Invalid credential id length');
      }
      final credId = Uint8List.sublistView(bytes, offset, offset + credIdLen);
      offset += credIdLen;
      // credentialPublicKey is CBOR-encoded; decode to know its byte length.
      final decoded = _cborDecodeWithLength(Uint8List.sublistView(bytes, offset));
      final pkBytes = Uint8List.sublistView(bytes, offset, offset + decoded.length);
      attested = _AttestedCredential(
        aaguidHex: _hex(aaguid),
        credentialId: credId,
        credentialPublicKeyBytes: pkBytes,
      );
    } else if (requireAttestedCredential) {
      throw const FormatException('Missing attested credential data');
    }

    return _ParsedAuthData(
      rpIdHash: rpIdHash,
      userPresent: userPresent,
      userVerified: userVerified,
      signCount: signCount,
      attestedCredential: attested,
    );
  }

  // ---------- COSE / crypto ----------

  _CoseEc2PublicKey _decodeCoseEc2PublicKey(Uint8List bytes) {
    final decoded = _cborDecode(bytes);
    if (decoded is! Map) throw const FormatException('Invalid COSE key');
    int? asInt(dynamic v) => v is int ? v : (v is BigInt ? v.toInt() : null);
    Uint8List? asBytes(dynamic v) {
      if (v is Uint8List) return v;
      if (v is List<int>) return Uint8List.fromList(v);
      return null;
    }
    final kty = asInt(decoded[1]);
    final alg = asInt(decoded[3]);
    final crv = asInt(decoded[-1]);
    final x = asBytes(decoded[-2]);
    final y = asBytes(decoded[-3]);
    if (kty != 2 || crv != 1 || x == null || y == null || alg == null) {
      throw const FormatException('Unsupported COSE key');
    }
    if (x.length != 32 || y.length != 32) {
      throw const FormatException('Invalid P-256 key');
    }
    return _CoseEc2PublicKey(alg: alg, x: x, y: y);
  }

  Future<bool> _verifyEs256({
    required _CoseEc2PublicKey publicKey,
    required Uint8List message,
    required Uint8List signature,
  }) async {
    // WebAuthn ES256 signature is over SHA-256(authenticatorData || sha256(clientDataJSON)).
    final digest = Uint8List.fromList(crypto.sha256.convert(message).bytes);
    final rawSig = _derToRawSignature(signature, 32) ?? signature;
    if (rawSig.length != 64) return false;
    final r = _bytesToBigInt(Uint8List.sublistView(rawSig, 0, 32));
    final s = _bytesToBigInt(Uint8List.sublistView(rawSig, 32, 64));

    final domain = pc.ECDomainParameters('secp256r1');
    final q = domain.curve.createPoint(
      _bytesToBigInt(publicKey.x),
      _bytesToBigInt(publicKey.y),
    );
    final pubKey = pc.ECPublicKey(q, domain);
    // null digest => message argument is already the hash (we pass SHA-256 digest).
    final verifier = pc.ECDSASigner(null);
    verifier.init(false, pc.PublicKeyParameter<pc.ECPublicKey>(pubKey));
    try {
      return verifier.verifySignature(digest, pc.ECSignature(r, s));
    } catch (_) {
      return false;
    }
  }

  BigInt _bytesToBigInt(Uint8List bytes) {
    var result = BigInt.zero;
    for (final b in bytes) {
      result = (result << 8) | BigInt.from(b);
    }
    return result;
  }

  Uint8List? _derToRawSignature(Uint8List der, int coordLen) {
    // Accept already-raw signatures.
    if (der.length == coordLen * 2) return der;
    if (der.length < 8 || der[0] != 0x30) return null;
    try {
      var offset = 2; // 0x30, len (assume short form)
      if ((der[1] & 0x80) != 0) {
        final lenLen = der[1] & 0x7f;
        if (der.length < 2 + lenLen) return null;
        offset = 2 + lenLen;
      }
      if (offset >= der.length || der[offset] != 0x02) return null;
      offset++;
      final rLen = der[offset++];
      final r = _readDerInt(der, offset, rLen, coordLen);
      offset += rLen;
      if (offset >= der.length || der[offset] != 0x02) return null;
      offset++;
      final sLen = der[offset++];
      final s = _readDerInt(der, offset, sLen, coordLen);
      final out = Uint8List(coordLen * 2);
      out.setRange(0, coordLen, r);
      out.setRange(coordLen, coordLen * 2, s);
      return out;
    } catch (_) {
      return null;
    }
  }

  Uint8List _readDerInt(Uint8List der, int offset, int len, int coordLen) {
    var bytes = Uint8List.sublistView(der, offset, offset + len);
    // DER integers are signed; leading 0x00 may be present.
    if (bytes.isNotEmpty && bytes[0] == 0x00) {
      bytes = Uint8List.sublistView(bytes, 1);
    }
    if (bytes.length > coordLen) {
      bytes = Uint8List.sublistView(bytes, bytes.length - coordLen);
    }
    if (bytes.length == coordLen) return Uint8List.fromList(bytes);
    final out = Uint8List(coordLen);
    out.setRange(coordLen - bytes.length, coordLen, bytes);
    return out;
  }

  // ---------- helpers ----------

  static List<String> _parseTransports(String? jsonStr) {
    if (jsonStr == null || jsonStr.isEmpty) return const [];
    try {
      final decoded = jsonDecode(jsonStr);
      if (decoded is! List) return const [];
      return decoded.whereType<String>().where((s) => s.isNotEmpty).toList();
    } catch (_) {
      return const [];
    }
  }

  static String encodeTransports(List<String> transports) => jsonEncode(transports);

  static Map<String, dynamic> _asMap(dynamic v, String name) {
    if (v is Map<String, dynamic>) return v;
    if (v is Map) return Map<String, dynamic>.from(v);
    throw FormatException('Invalid $name');
  }

  static String _asString(dynamic v, String name) {
    if (v is String && v.isNotEmpty) return v;
    throw FormatException('$name is required');
  }

  static bool _bytesEqual(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= (a[i] ^ b[i]);
    }
    return diff == 0;
  }

  static String _hex(Uint8List bytes) =>
      bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();

  static String _b64url(Uint8List bytes) =>
      base64UrlEncode(bytes).replaceAll('=', '');

  static Uint8List _b64urlDecode(String input) {
    final normalized = base64Url.normalize(input.trim());
    return Uint8List.fromList(base64Url.decode(normalized));
  }
}

Uint8List _secureBytes(int length) {
  final rng = Random.secure();
  return Uint8List.fromList(List<int>.generate(length, (_) => rng.nextInt(256)));
}

class VerifiedRegistration {
  VerifiedRegistration({
    required this.credentialIdB64,
    required this.publicKeyCborB64,
    required this.publicKeyAlg,
    required this.signCount,
    required this.aaguid,
    required this.transports,
  });
  final String credentialIdB64;
  final String publicKeyCborB64;
  final int publicKeyAlg;
  final int signCount;
  final String aaguid;
  final List<String> transports;
}

class VerifiedAssertion {
  VerifiedAssertion({required this.credentialIdB64, required this.newSignCount});
  final String credentialIdB64;
  final int newSignCount;
}

class _ParsedAuthData {
  _ParsedAuthData({
    required this.rpIdHash,
    required this.userPresent,
    required this.userVerified,
    required this.signCount,
    required this.attestedCredential,
  });
  final Uint8List rpIdHash;
  final bool userPresent;
  final bool userVerified;
  final int signCount;
  final _AttestedCredential? attestedCredential;
}

class _AttestedCredential {
  _AttestedCredential({
    required this.aaguidHex,
    required this.credentialId,
    required this.credentialPublicKeyBytes,
  });
  final String aaguidHex;
  final Uint8List credentialId;
  final Uint8List credentialPublicKeyBytes;
}

class _CoseEc2PublicKey {
  _CoseEc2PublicKey({required this.alg, required this.x, required this.y});
  final int alg;
  final Uint8List x;
  final Uint8List y;
}

// ---------- Minimal CBOR decoder (subset) ----------
// Supports the structures used by WebAuthn attestationObject / COSE keys:
// maps, arrays, byte strings, text strings, unsigned/negative ints, simple
// values (bool/null), and definite lengths. Not a general-purpose CBOR lib.
class _CborDecoded {
  _CborDecoded(this.value, this.length);
  final dynamic value;
  final int length;
}

_CborDecoded _cborDecodeWithLength(Uint8List bytes) {
  final r = _CborReader(bytes);
  final v = r.read();
  return _CborDecoded(v, r.offset);
}

dynamic _cborDecode(Uint8List bytes) => _cborDecodeWithLength(bytes).value;

class _CborReader {
  _CborReader(this.bytes);
  final Uint8List bytes;
  int offset = 0;

  dynamic read() {
    if (offset >= bytes.length) throw const FormatException('Unexpected end of CBOR');
    final initial = bytes[offset++];
    final majorType = initial >> 5;
    final ai = initial & 0x1f;
    final n = _readArg(ai);
    switch (majorType) {
      case 0: // unsigned int
        return n;
      case 1: // negative int
        return -(n + 1);
      case 2: // byte string
        final len = _toInt(n);
        _ensure(len);
        final v = Uint8List.sublistView(bytes, offset, offset + len);
        offset += len;
        return v;
      case 3: // text string
        final len = _toInt(n);
        _ensure(len);
        final v = utf8.decode(bytes.sublist(offset, offset + len));
        offset += len;
        return v;
      case 4: // array
        final len = _toInt(n);
        final list = <dynamic>[];
        for (var i = 0; i < len; i++) {
          list.add(read());
        }
        return list;
      case 5: // map
        final len = _toInt(n);
        final map = <dynamic, dynamic>{};
        for (var i = 0; i < len; i++) {
          final k = read();
          final v = read();
          map[k] = v;
        }
        return map;
      case 7: // simple / float
        if (ai == 20) return false;
        if (ai == 21) return true;
        if (ai == 22) return null;
        if (ai == 23) return null; // undefined
        if (ai == 24) {
          // simple value in next byte (skip)
          _ensure(1);
          offset += 1;
          return null;
        }
        if (ai == 25) {
          _ensure(2);
          offset += 2;
          return null; // half-float not needed
        }
        if (ai == 26) {
          _ensure(4);
          offset += 4;
          return null; // float not needed
        }
        if (ai == 27) {
          _ensure(8);
          offset += 8;
          return null; // double not needed
        }
        throw const FormatException('Unsupported CBOR simple value');
      default:
        throw const FormatException('Unsupported CBOR major type');
    }
  }

  int _readArg(int ai) {
    if (ai < 24) return ai;
    if (ai == 24) {
      _ensure(1);
      return bytes[offset++];
    }
    if (ai == 25) {
      _ensure(2);
      final v = ByteData.sublistView(bytes, offset, offset + 2).getUint16(0, Endian.big);
      offset += 2;
      return v;
    }
    if (ai == 26) {
      _ensure(4);
      final v = ByteData.sublistView(bytes, offset, offset + 4).getUint32(0, Endian.big);
      offset += 4;
      return v;
    }
    if (ai == 27) {
      _ensure(8);
      final v = ByteData.sublistView(bytes, offset, offset + 8).getUint64(0, Endian.big);
      offset += 8;
      return v;
    }
    throw const FormatException('Unsupported CBOR argument');
  }

  void _ensure(int len) {
    if (offset + len > bytes.length) {
      throw const FormatException('Unexpected end of CBOR');
    }
  }

  int _toInt(int n) {
    if (n < 0) throw const FormatException('Invalid CBOR length');
    return n;
  }
}
