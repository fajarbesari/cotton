import 'package:cotton/l10n/app_localization.dart';

/// What went wrong while registering or verifying, in the user's language.
String registrationErrorText(String error, AppLocalizations? l10n) {
  bool has(String code) => error.contains('[auth.$code]');
  if (has('email_taken')) {
    return l10n?.registerErrorEmailTaken ??
        'This email is already registered. Sign in instead.';
  }
  if (has('email_invalid')) {
    return l10n?.emailInvalidValidation ??
        'Enter a valid email address, like name@example.com.';
  }
  if (has('code_invalid')) {
    return l10n?.verifyErrorInvalid ??
        "That code isn't right. Check it and try again.";
  }
  if (has('code_expired')) {
    return l10n?.verifyErrorExpired ??
        'This code no longer works. Request a new one.';
  }
  if (has('registration_expired')) {
    return l10n?.verifyErrorRestart ??
        'This registration has expired. Go back and register again.';
  }
  if (has('code_recently_sent')) {
    return l10n?.verifyErrorTooSoon ??
        'A code was sent recently. Check your inbox, or try again later.';
  }
  if (has('email_unavailable')) {
    return l10n?.verifyErrorNotSent ??
        "We couldn't send the email right now. Try again later.";
  }
  if (has('backend_unreachable')) {
    return l10n?.verifyErrorOffline ??
        "Can't reach the server. Check your connection and try again.";
  }
  return l10n?.registerErrorRejected ??
      "The server didn't accept this registration. Try again later.";
}
