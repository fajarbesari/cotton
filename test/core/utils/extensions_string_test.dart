import 'package:crypnote/core/utils/extensions_string.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('StringExtensions.capitalize', () {
    test('happy path: capitalizes first letter and lowercases rest', () {
      expect('hello'.capitalize(), 'Hello');
      expect('hELLO'.capitalize(), 'Hello');
    });

    test('edge case: empty string returns empty', () {
      expect(''.capitalize(), '');
    });

    test('edge case: single character', () {
      expect('a'.capitalize(), 'A');
    });

    test('negative/edge: already capitalized', () {
      expect('Hello'.capitalize(), 'Hello');
    });
  });

  group('StringExtensions.capitalizeWords', () {
    test('happy path: capitalizes each word', () {
      expect('hello world'.capitalizeWords(), 'Hello World');
    });

    test('edge case: extra spaces produce empty-word segments', () {
      // current implementation maps empty words back as-is
      expect('hello  world'.capitalizeWords(), 'Hello  World');
    });

    test('edge case: empty string', () {
      expect(''.capitalizeWords(), '');
    });
  });

  group('StringExtensions.toTitleCase', () {
    test('happy path: title-cases words', () {
      expect('hello world'.toTitleCase(), 'Hello World');
    });

    test('edge case: multiple whitespace is normalized by split', () {
      expect('hello   world'.toTitleCase(), 'Hello World');
    });
  });

  group('StringExtensions.removeWhitespace', () {
    test('happy path: removes spaces/tabs/newlines', () {
      expect(' a b\tc\n'.removeWhitespace(), 'abc');
    });

    test('edge case: no whitespace', () {
      expect('abc'.removeWhitespace(), 'abc');
    });
  });

  group('StringExtensions.reverse', () {
    test('happy path: reverses string', () {
      expect('abcd'.reverse(), 'dcba');
    });

    test('edge case: empty string', () {
      expect(''.reverse(), '');
    });

    test('edge case: palindrome', () {
      expect('aba'.reverse(), 'aba');
    });
  });

  group('StringExtensions.isNumeric', () {
    test('happy path: integer string', () {
      expect('123'.isNumeric(), isTrue);
    });

    test('happy path: decimal string', () {
      expect('12.34'.isNumeric(), isTrue);
    });

    test('negative: non-numeric string', () {
      expect('12a'.isNumeric(), isFalse);
      expect('abc'.isNumeric(), isFalse);
    });

    test('edge case: empty string is not numeric', () {
      expect(''.isNumeric(), isFalse);
    });

    test('edge case: negative number', () {
      expect('-5'.isNumeric(), isTrue);
    });
  });

  group('StringExtensions.truncate', () {
    test('happy path: truncates longer string', () {
      expect('hello world'.truncate(5), 'hello...');
    });

    test('edge case: exact length returns original', () {
      expect('hello'.truncate(5), 'hello');
    });

    test('edge case: shorter than max returns original', () {
      expect('hi'.truncate(5), 'hi');
    });

    test('edge case: zero max length', () {
      expect('hi'.truncate(0), '...');
    });
  });
}
