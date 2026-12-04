@TestOn('vm')
library;

// The only way to see the private cache without changing lib/.
// ignore: deprecated_member_use
import 'dart:mirrors';

import 'package:test/test.dart';
import 'package:urdume/urdume.dart';

/// The private cache of compiled `RedactKey.regex` patterns.
Expando<Object> get _cache {
  final LibraryMirror library = currentMirrorSystem()
      .libraries[Uri.parse('package:urdume/src/redact_key.dart')]!;
  return library.getField(MirrorSystem.getSymbol('_regexes', library)).reflectee
      as Expando<Object>;
}

void main() {
  test('a regex pattern is compiled once and reused', () {
    final RedactKey rule = RedactKey.regex(r'^cpf$');
    expect(_cache[rule], isNull);

    expect(rule.matches('cpf'), isTrue);
    final Object? compiled = _cache[rule];
    expect(compiled, isA<RegExp>());

    expect(rule.matches('CPF'), isTrue);
    expect(rule.matches('email'), isFalse);
    expect(_cache[rule], same(compiled));
  });

  test('an invalid pattern is tried once', () {
    final RedactKey rule = RedactKey.regex('(');

    expect(rule.matches('name'), isTrue);
    expect(_cache[rule], isFalse);
    expect(rule.matches('other'), isTrue);
    expect(_cache[rule], isFalse);
  });
}
