@TestOn('vm')
library;

import 'dart:io';

import 'package:test/test.dart';

/// What `test/support/redact_defines.dart` prints when run with [defines].
Future<List<String>> run(List<String> defines) async {
  final ProcessResult result = await Process.run(Platform.resolvedExecutable, [
    for (final String define in defines) '-D$define',
    'test/support/redact_defines.dart',
  ]);
  expect(result.exitCode, 0, reason: '${result.stderr}');
  return (result.stdout as String).trim().split('\n');
}

void main() {
  test('without defines nothing is hidden', () async {
    expect(await run([]), [
      'rules: []',
      'email: shown',
      'userEmail: shown',
      'cardNumber: shown',
      'accessToken: shown',
      'age: shown',
      'after reset: 0 false',
    ]);
  });

  test('urdume.redactKeys lists exact keys, separated by commas', () async {
    expect(await run(['urdume.redactKeys= email, cpf ,,age ']), [
      'rules: [RedactKey("email"), RedactKey("cpf"), RedactKey("age")]',
      'email: hidden',
      'userEmail: shown',
      'cardNumber: shown',
      'accessToken: shown',
      'age: hidden',
      'after reset: 3 false',
    ]);
  });

  test('a * in urdume.redactKeys stands for any text', () async {
    expect(await run(['urdume.redactKeys=*Email*,card*,*Token,*,**']), [
      'rules: [RedactKey.contains("Email"), RedactKey.startsWith("card"), '
          'RedactKey.endsWith("Token"), RedactKey("*")]',
      'email: hidden',
      'userEmail: hidden',
      'cardNumber: hidden',
      'accessToken: hidden',
      'age: shown',
      'after reset: 4 false',
    ]);
  });

  test('urdume.redactValues=true hides every value', () async {
    expect(await run(['urdume.redactValues=true']), [
      'rules: []',
      'email: hidden',
      'userEmail: hidden',
      'cardNumber: hidden',
      'accessToken: hidden',
      'age: hidden',
      'after reset: 0 true',
    ]);
  });
}
