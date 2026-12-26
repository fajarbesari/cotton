/// A registration the backend holds back until the code it emailed is entered.
class EmailVerification {
  const EmailVerification({
    required this.id,
    required this.email,
    required this.expiresAt,
    required this.resendAt,
  });

  /// Reads the backend's answer. Null when it asks for no verification.
  static EmailVerification? fromResponse(Map<String, dynamic> data) {
    if (data['verificationRequired'] != true) return null;
    final now = DateTime.now();
    DateTime after(String key) =>
        now.add(Duration(seconds: (data[key] as num).toInt()));
    return EmailVerification(
      id: data['verificationId'] as String,
      email: data['email'] as String,
      expiresAt: after('expiresInSeconds'),
      resendAt: after('resendAfterSeconds'),
    );
  }

  /// Secret: together with the code it opens the account.
  final String id;
  final String email;
  final DateTime expiresAt;

  /// When the backend accepts a request for a new code.
  final DateTime resendAt;
}
