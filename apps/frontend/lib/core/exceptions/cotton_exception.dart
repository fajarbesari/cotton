class CottonException implements Exception {
  final String message;
  final Object? exception;
  final String? code;

  CottonException(this.message, [this.exception, this.code]);

  @override
  String toString() {
    final details = exception?.toString();
    final codePart = code == null ? '' : ' [$code]';
    return '$message$codePart${details == null || details.isEmpty ? '' : ' $details'}';
  }
}

class AuthException extends CottonException {
  AuthException(super.message, [super.exception, super.code]);
}

class CryptoException extends CottonException {
  CryptoException(super.message, [super.exception, super.code]);
}

class StorageException extends CottonException {
  StorageException(super.message, [super.exception, super.code]);
}
