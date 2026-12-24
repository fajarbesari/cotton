class cottonException implements Exception {
  final String message;
  final Object? exception;
  final String? code;

  cottonException(this.message, [this.exception, this.code]);

  @override
  String toString() {
    final details = exception?.toString();
    final codePart = code == null ? '' : ' [$code]';
    return '$message$codePart${details == null || details.isEmpty ? '' : ' $details'}';
  }
}

class AuthException extends cottonException {
  AuthException(super.message, [super.exception, super.code]);
}

class CryptoException extends cottonException {
  CryptoException(super.message, [super.exception, super.code]);
}

class StorageException extends cottonException {
  StorageException(super.message, [super.exception, super.code]);
}
