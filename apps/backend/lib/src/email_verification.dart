import 'dart:math';

import 'auth.dart';
import 'db.dart';
import 'mailer.dart';

/// A registration waiting for the code sent to its email address. It becomes a
/// user only once the code is confirmed.
class PendingRegistration {
  PendingRegistration({
    required this.id,
    required this.email,
    required this.passwordHash,
    required this.codeHash,
    required this.attempts,
    required this.sendCount,
    required this.lastSentAt,
    required this.expiresAt,
  });

  /// Secret known only to the device that registered. A code works only
  /// together with the id it was sent for, so somebody else registering the
  /// same address cannot get their password confirmed by the owner's code.
  final String id;
  final String email;
  final String passwordHash;
  final String codeHash;
  final int attempts;
  final int sendCount;
  final DateTime lastSentAt;
  final DateTime expiresAt;
}

/// A refusal the client should show; becomes the JSON error response.
class VerificationException implements Exception {
  VerificationException(this.statusCode, this.code, this.message,
      {this.retryAfter});
  final int statusCode;
  final String code;
  final String message;
  final Duration? retryAfter;
}

class EmailVerification {
  EmailVerification(this._db, this._mailer,
      {DateTime Function()? now, void Function(String reason)? onSendFailure})
      : _now = now ?? (() => DateTime.now().toUtc()),
        _onSendFailure = onSendFailure;

  final AppDb _db;
  final Mailer _mailer;
  final DateTime Function() _now;
  final void Function(String reason)? _onSendFailure;

  static const codeLifetime = Duration(minutes: 15);
  static const resendDelay = Duration(minutes: 1);
  static const maxAttempts = 5;
  static const maxSendsPerHour = 5;
  static const _keepFor = Duration(hours: 24);

  static final _random = Random.secure();

  static String _newCode() =>
      _random.nextInt(1000000).toString().padLeft(6, '0');
  static String _hash(String id, String code) => hashToken('$id:$code');

  /// Sends a code for a new registration. [hashPassword] is slow, so it only
  /// runs once the send limits allow the request.
  Future<PendingRegistration> start(
      String email, String Function() hashPassword) {
    final now = _now();
    _db.deletePendingRegistrationsBefore(now.subtract(_keepFor));
    _checkSendLimits(email, now);
    return _send(
      PendingRegistration(
        id: randomHex(32),
        email: email,
        passwordHash: hashPassword(),
        codeHash: '',
        attempts: 0,
        sendCount: 0,
        lastSentAt: now,
        expiresAt: now,
      ),
      previous: null,
    );
  }

  /// Replaces the code of a registration that is still waiting.
  Future<PendingRegistration> resend(String id) {
    final now = _now();
    final pending = _db.pendingRegistration(id);
    if (pending == null ||
        pending.lastSentAt.isBefore(now.subtract(_keepFor))) {
      throw VerificationException(
          410, 'registration_expired', 'Registration expired, start again');
    }
    _checkSendLimits(pending.email, now);
    return _send(pending, previous: pending);
  }

  /// Returns the new user, or throws when the code is not right.
  AuthUserRecord confirm(String id, String code) {
    final pending = _db.pendingRegistration(id);
    if (pending == null ||
        pending.attempts >= maxAttempts ||
        !pending.expiresAt.isAfter(_now())) {
      throw _codeExpired();
    }
    if (_hash(id, code) != pending.codeHash) {
      _db.countPendingRegistrationAttempt(id);
      if (pending.attempts + 1 >= maxAttempts) throw _codeExpired();
      throw VerificationException(400, 'invalid_code', 'Wrong code');
    }
    if (_db.findUserByUsername(pending.email) != null) {
      _db.deletePendingRegistrationsFor(pending.email);
      throw VerificationException(
          409, 'email_taken', 'Email already registered');
    }
    final user = AuthUserRecord(
      id: randomHex(16),
      username: pending.email,
      salt: randomHex(16),
      passwordHash: pending.passwordHash,
    );
    _db.createUser(user);
    _db.deletePendingRegistrationsFor(pending.email);
    return user;
  }

  static VerificationException _codeExpired() => VerificationException(
      410, 'code_expired', 'This code no longer works, request a new one');

  void _checkSendLimits(String email, DateTime now) {
    const window = Duration(hours: 1);
    final sends =
        _db.recentVerificationSends(email, since: now.subtract(window));
    final last = sends.lastSentAt;
    if (last == null) return;
    final wait = sends.count >= maxSendsPerHour
        ? window - now.difference(last)
        : resendDelay - now.difference(last);
    if (wait <= Duration.zero) return;
    throw VerificationException(
        429, 'code_recently_sent', 'A code was sent recently, try again later',
        retryAfter: wait);
  }

  Future<PendingRegistration> _send(PendingRegistration pending,
      {required PendingRegistration? previous}) async {
    final now = _now();
    final code = _newCode();
    final next = PendingRegistration(
      id: pending.id,
      email: pending.email,
      passwordHash: pending.passwordHash,
      codeHash: _hash(pending.id, code),
      attempts: 0,
      sendCount: pending.sendCount + 1,
      lastSentAt: now,
      expiresAt: now.add(codeLifetime),
    );
    // Saved before sending, so parallel requests already see it.
    _db.savePendingRegistration(next);
    try {
      await _mailer.sendVerificationCode(
          to: next.email, code: code, validFor: codeLifetime);
    } on MailerException catch (e) {
      // Nothing was sent: the earlier code, if any, must keep working.
      if (previous == null) {
        _db.deletePendingRegistration(next.id);
      } else {
        _db.savePendingRegistration(previous);
      }
      _onSendFailure?.call(e.reason);
      throw VerificationException(
          503, 'email_unavailable', 'The email could not be sent');
    }
    return next;
  }
}
