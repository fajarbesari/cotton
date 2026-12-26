import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// Sends the emails that prove a new user owns their address.
abstract interface class Mailer {
  /// Throws [MailerException] when the email was not accepted for delivery.
  Future<void> sendVerificationCode({
    required String to,
    required String code,
    required Duration validFor,
  });
}

class MailerException implements Exception {
  MailerException(this.reason);

  /// Safe to log: never holds an address, a code or the API key.
  final String reason;

  @override
  String toString() => 'MailerException: $reason';
}

/// Prints codes instead of sending them. For local development and tests only.
class LogMailer implements Mailer {
  LogMailer(this._write);
  final void Function(String line) _write;

  @override
  Future<void> sendVerificationCode({
    required String to,
    required String code,
    required Duration validFor,
  }) async =>
      _write('verification code for $to: $code');
}

/// https://resend.com/docs/api-reference/emails/send-email
class ResendMailer implements Mailer {
  ResendMailer({
    required String apiKey,
    required String from,
    Uri? endpoint,
    this.timeout = const Duration(seconds: 10),
    void Function(String? id)? onAccepted,
  })  : _apiKey = apiKey,
        _from = from,
        _endpoint = endpoint ?? Uri.parse('https://api.resend.com/emails'),
        _onAccepted = onAccepted;

  final String _apiKey;
  final String _from;
  final Uri _endpoint;
  final Duration timeout;

  /// Gets Resend's id of each accepted email, to look up its delivery there.
  final void Function(String? id)? _onAccepted;

  @override
  Future<void> sendVerificationCode({
    required String to,
    required String code,
    required Duration validFor,
  }) async {
    final minutes = validFor.inMinutes;
    // Resend rejects requests without a User-Agent.
    final client = HttpClient()
      ..userAgent = 'cotton-backend'
      ..connectionTimeout = timeout;
    try {
      await () async {
        final request = await client.postUrl(_endpoint);
        request.headers
          ..set(HttpHeaders.authorizationHeader, 'Bearer $_apiKey')
          ..contentType = ContentType.json;
        request.add(utf8.encode(jsonEncode({
          'from': _from,
          'to': [to],
          'subject': '$code is your Cotton verification code',
          'text': 'Your Cotton verification code is $code.\n\n'
              'It works for $minutes minutes. If you did not try to create a '
              'Cotton account, ignore this email and do not share the code.\n',
          'html': '<p>Your Cotton verification code is</p>'
              '<p style="font-size:28px;font-weight:700;letter-spacing:6px">'
              '$code</p>'
              '<p>It works for $minutes minutes. If you did not try to create a '
              'Cotton account, ignore this email and do not share the code.</p>',
        })));
        final response = await request.close();
        final body = await utf8.decodeStream(response);
        if (response.statusCode < 200 || response.statusCode >= 300) {
          throw MailerException(
              'status ${response.statusCode} ${_errorName(body) ?? ''}'
                  .trimRight());
        }
        _onAccepted?.call(_field(body, 'id', RegExp(r'^[\w-]{1,64}$')));
      }()
          .timeout(timeout);
    } on MailerException {
      rethrow;
    } catch (e) {
      throw MailerException('${e.runtimeType}');
    } finally {
      client.close(force: true);
    }
  }

  /// Only the error name: the message can quote the recipient's address.
  static String? _errorName(String body) =>
      _field(body, 'name', RegExp(r'^[a-z_]{1,64}$'));

  static String? _field(String body, String key, RegExp allowed) {
    try {
      final value = (jsonDecode(body) as Map)[key];
      return value is String && allowed.hasMatch(value) ? value : null;
    } catch (_) {
      return null;
    }
  }
}
