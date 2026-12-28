import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

Map<String, String> _texts(String locale) =>
    _read('lib/l10n/app_$locale.arb');

Map<String, String> _read(String path) {
  final json =
      jsonDecode(File(path).readAsStringSync()) as Map<String, dynamic>;
  return {
    for (final e in json.entries)
      if (!e.key.startsWith('@')) e.key: e.value as String,
  };
}

void main() {
  // A tool that did not write UTF-8 once turned "privées" into "priv?es" in
  // most of the French texts, and "You’ll" into "You?ll".
  for (final file in [
    'lib/l10n/app_en.arb',
    'lib/l10n/app_fr.arb',
    'assets/lang/app_en.json',
  ]) {
    test('$file has no letters that were replaced by a question mark', () {
      final broken = [
        for (final MapEntry(:key, :value) in _read(file).entries)
          // Real question marks follow a word (English) or a space (French)
          // and are never followed by a small letter.
          if (RegExp(r'\?\p{L}|\? \p{Ll}|^\?', unicode: true).hasMatch(value) ||
              value.contains('\uFFFD'))
            '$key: $value',
      ];
      expect(broken, isEmpty);
    });
  }

  test('French has a space before every question mark', () {
    final broken = [
      for (final MapEntry(:key, :value) in _texts('fr').entries)
        if (RegExp(r'\S\?').hasMatch(value)) '$key: $value',
    ];
    expect(broken, isEmpty);
  });

  test('both languages have the same texts', () {
    expect(_texts('fr').keys.toSet(), _texts('en').keys.toSet());
  });
}
