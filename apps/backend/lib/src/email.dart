final _local =
    RegExp(r"^[a-z0-9!#$%&'*+/=?^_`{|}~-]+(\.[a-z0-9!#$%&'*+/=?^_`{|}~-]+)*$");
final _domainLabel = RegExp(r'^[a-z0-9]([a-z0-9-]*[a-z0-9])?$');
final _topLevel = RegExp(r'^([a-z]{2,}|xn--[a-z0-9-]+)$');

/// Returns [input] trimmed and in lowercase when it is a well-formed email
/// address, otherwise null.
///
/// Checks the format only, not whether the mailbox exists. Quoted local parts
/// and IP address domains are valid in RFC 5321 but rejected here on purpose.
/// Keep in sync with `apps/frontend/lib/core/utils/email.dart`.
String? normalizeEmail(String input) {
  final email = input.trim().toLowerCase();
  if (email.length > 254) return null;
  final at = email.indexOf('@');
  if (at < 1 || at != email.lastIndexOf('@') || at > 64) return null;
  if (!_local.hasMatch(email.substring(0, at))) return null;

  final labels = email.substring(at + 1).split('.');
  if (labels.length < 2) return null;
  if (labels.any((l) => l.length > 63 || !_domainLabel.hasMatch(l))) {
    return null;
  }
  return _topLevel.hasMatch(labels.last) ? email : null;
}
