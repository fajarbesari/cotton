class CrypnoteException implements Exception {
  final String message;
  final Object? exception;
  final String? code;

  CrypnoteException(this.message, [this.exception, this.code]);

  @override
  String toString() {
    final details = exception?.toString();
    final codePart = code == null ? '' : ' [$code]';
    return '$message$codePart${details == null || details.isEmpty ? '' : ' $details'}';
  }
}

class AuthException extends CrypnoteException {
  AuthException(super.message, [super.exception, super.code]);
}

class CryptoException extends CrypnoteException {
  CryptoException(super.message, [super.exception, super.code]);
}

class StorageException extends CrypnoteException {
  StorageException(super.message, [super.exception, super.code]);
}
