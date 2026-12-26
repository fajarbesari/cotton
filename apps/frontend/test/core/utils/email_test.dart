import 'dart:io';

import 'package:cotton/core/utils/email.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('normalizes valid addresses and rejects malformed ones', () {
    expect(
      normalizeEmail(' User.Name+tag@Mail.Example.com '),
      'user.name+tag@mail.example.com',
    );
    for (final bad in [
      '',
      'alice',
      'alice@example',
      'a@b@example.com',
      'a..b@example.com',
      'a b@example.com',
    ]) {
      expect(normalizeEmail(bad), isNull, reason: bad);
    }
  });

  // The app and the backend are separate packages, so the rule is duplicated.
  test('uses the same rule as the backend', () {
    String code(String path) => File(path)
        .readAsLinesSync()
        .where((l) => !l.trimLeft().startsWith('///'))
        .join('\n');
    expect(
      code('lib/core/utils/email.dart'),
      code('../backend/lib/src/email.dart'),
    );
  });
}
