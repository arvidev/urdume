import 'package:test/test.dart';
import 'package:urdume/urdume.dart';

/// On the web `int` and `double` are the same type: `1.0 is int`.
const bool isWeb = identical(0, 0.0);

enum Color { red, green, blue }

enum Level {
  low(1),
  mid(2),
  high(3);

  const Level(this.n);
  final int n;
}

enum Grade {
  a('L'),
  b('M'),
  c('H');

  const Grade(this.code);
  final String code;
}

enum Ratio {
  quarter(0.25),
  half(0.5),
  whole(1.0);

  const Ratio(this.share);
  final double share;
}

enum Mixed {
  text('x'),
  number(2),
  digits('3'),
  three(3);

  const Mixed(this.code);
  final Object code;
}

enum Twin { a, A }

/// The name of [T] as messages show it: release web builds minify names.
String name<T>() => '$T';

T? read<T>(Object? raw) => UrdumeValue<T>(raw).orNull;

/// The message of the exception that `required` throws for [raw] as [T].
String messageOf<T>(Object? raw) {
  try {
    UrdumeValue<T>(raw).required;
  } on UrdumeException catch (e) {
    return e.message;
  }
  fail('expected an UrdumeException for ${show(raw)} as ${name<T>()}');
}

/// The path and message of the exception [read] throws.
String errorOf(Object? Function() read) {
  try {
    read();
  } on UrdumeException catch (e) {
    return '${e.path}: ${e.message}';
  }
  fail('expected an UrdumeException');
}

String show(Object? raw) => raw is String
    ? '"${raw.replaceAll('\n', r'\n').replaceAll('\t', r'\t')}"'
    : '$raw';

typedef Row = (Object?, Object?);

/// One test per row, for `T` and `T?`: every row of [ok] reads as its
/// expected value, every raw in [bad] is rejected with the stable message.
void matrix<T extends Object>({
  String? type,
  List<Row> ok = const [],
  List<Object?> bad = const [],
}) {
  final String shown = type ?? name<T>();
  for (final (Object? raw, Object? want) in ok) {
    test('reads ${show(raw)}', () {
      expect(read<T>(raw), want);
      expect(read<T?>(raw), want);
      expect(UrdumeValue<T>(raw).required, want);
      expect(UrdumeValue<T?>(raw).required, want);
    });
  }
  for (final Object? raw in bad) {
    test('rejects ${show(raw)}', () {
      expect(read<T>(raw), isNull);
      expect(read<T?>(raw), isNull);
      expect(messageOf<T>(raw), startsWith('expected $shown, got '));
      expect(messageOf<T?>(raw), startsWith('expected $shown?, got '));
    });
  }
  test('null: required throws, nullable reads null', () {
    expect(read<T>(null), isNull);
    expect(messageOf<T>(null), 'is null, expected $shown');
    expect(UrdumeValue<T?>(null).required, isNull);
    expect(UrdumeValue<T?>(null).optional, isNull);
  });
}

void main() {
  setUp(Urdume.reset);
  tearDown(Urdume.reset);

  group('non-finite doubles', () {
    for (final double d in <double>[
      double.nan,
      double.infinity,
      double.negativeInfinity,
    ]) {
      // On the web an infinity is called an int.
      final String label = isWeb && d.isInfinite ? 'int' : 'double';
      test('$d is rejected by every built-in', () {
        void check<T>(String type) {
          expect(read<T>(d), isNull);
          expect(read<T?>(d), isNull);
          expect(
            messageOf<T>(d),
            'expected $type, got $label `$d` (not a finite number)',
          );
        }

        check<int>('int');
        check<double>('double');
        check<num>('num');
        check<BigInt>('BigInt');
        check<bool>('bool');
        check<String>('String');
        check<DateTime>('DateTime');
        check<Uri>('Uri');
        check<Map<String, dynamic>>('Map<String, dynamic>');
      });
    }
  });

  group('int', () {
    matrix<int>(
      type: 'int',
      ok: <Row>[
        (7, 7),
        (-7, -7),
        (0, 0),
        (3.7, 3),
        (-3.7, -3),
        (0.9, 0),
        (-0.9, 0),
        (2.0, 2),
        ('12', 12),
        ('-12', -12),
        ('+12', 12),
        ('007', 7),
        ('-007', -7),
        ('+0', 0),
        ('-0', 0),
        ('00', 0),
        (' 12 ', 12),
        ('\t12\n', 12),
        ('999999999999999', 999999999999999),
        ('1000000000000000', 1000000000000000),
        ('9007199254740991', 9007199254740991),
        ('-9007199254740991', -9007199254740991),
        ('0000000000000000012', 12),
      ],
      bad: <Object?>[
        '3.5',
        '1.0',
        '1e3',
        '1E3',
        '.5',
        '5.',
        '12.',
        '0x1F',
        '-0x1F',
        '0b1',
        '0o7',
        '',
        '   ',
        '\n',
        'abc',
        '12abc',
        '1 2',
        '1,000',
        '1_000',
        '+',
        '-',
        '--1',
        '+-1',
        '-+1',
        '- 1',
        'NaN',
        'Infinity',
        '-Infinity',
        'null',
        'true',
        '١٢',
        '１２',
        true,
        false,
        <dynamic>[1],
        <String, dynamic>{'a': 1},
      ],
    );

    test('64-bit limits, on the VM', () {
      if (isWeb) return;
      final int max = int.parse('9223372036854775807');
      final int min = int.parse('-9223372036854775808');
      expect(read<int>('9223372036854775807'), max);
      expect(read<int>('-9223372036854775808'), min);
      expect(read<int>('+9223372036854775807'), max);
      expect(read<int>('9223372036854775808'), isNull);
      expect(read<int>('-9223372036854775809'), isNull);
      expect(read<int>('99999999999999999999'), isNull);
      expect(read<int>('123456789012345678901234567890'), isNull);
      expect(read<int>('-123456789012345678901234567890'), isNull);
      expect(read<int>('9007199254740993'), int.parse('9007199254740993'));
      expect(read<int>(9223372036854774784.0), 9223372036854774784);
      expect(read<int>(-9223372036854775808.0), min);
      expect(read<int>(9223372036854775808.0), isNull);
      expect(read<int>(-9223372036854777856.0), isNull);
      expect(read<int>(1e19), isNull);
      expect(read<int>(-1e19), isNull);
      expect(read<int>(1e300), isNull);
      expect(read<int>(1.7976931348623157e308), isNull);
      expect(messageOf<int>(1e19), startsWith('expected int, got double `'));
    });

    test('whole doubles beyond 64 bits are plain ints on the web', () {
      if (!isWeb) return;
      expect(read<int>(1e19), isNotNull);
      expect(read<int>(1e300), isNotNull);
    });

    test('a value that already is an int is returned as it is', () {
      expect(UrdumeValue<int>(5).required, 5);
      expect(UrdumeValue<Object>(5).required, 5);
      expect(UrdumeValue<Object>('x').required, 'x');
    });
  });

  group('double', () {
    matrix<double>(
      type: 'double',
      ok: <Row>[
        (1.5, 1.5),
        (2, 2.0),
        (0, 0.0),
        (-0.5, -0.5),
        ('1.5', 1.5),
        (' 1.5 ', 1.5),
        ('-1.5', -1.5),
        ('+1.5', 1.5),
        ('1', 1.0),
        ('-7', -7.0),
        ('007.5', 7.5),
        ('1e3', 1000.0),
        ('1E3', 1000.0),
        ('1e-3', 0.001),
        ('-1e3', -1000.0),
        ('1.5e+2', 150.0),
        ('.5', 0.5),
        ('-.5', -0.5),
        ('5.', 5.0),
        ('1.7976931348623157e308', 1.7976931348623157e308),
        ('5e-324', 5e-324),
        ('9223372036854775808', 9223372036854775808.0),
        ('123456789012345678901234567890', 1.2345678901234568e29),
      ],
      bad: <Object?>[
        '',
        '   ',
        'abc',
        '1,5',
        '1_0',
        '0x1F',
        '0x1.8',
        'NaN',
        'nan',
        'Infinity',
        '-Infinity',
        'infinity',
        '1e400',
        '-1e400',
        '1e',
        'e5',
        '1.2.3',
        '--1',
        '1 2',
        '١٢',
        true,
        <dynamic>[1.5],
        <String, dynamic>{'a': 1.5},
      ],
    );

    test('always a double, even from an int or an integer string', () {
      expect(read<double>(2), isA<double>());
      expect(read<double>('2'), isA<double>());
    });
  });

  group('num', () {
    matrix<num>(
      type: 'num',
      ok: <Row>[
        (1, 1),
        (1.5, 1.5),
        (-3, -3),
        ('1', 1),
        ('1.5', 1.5),
        (' 7 ', 7),
        ('-7', -7),
        ('+7', 7),
        ('007', 7),
        ('1e3', 1000),
        ('1E3', 1000),
        ('.5', 0.5),
        ('5.', 5.0),
        ('-.5', -0.5),
        ('9007199254740991', 9007199254740991),
      ],
      bad: <Object?>[
        '',
        '   ',
        'x',
        '0x1F',
        'NaN',
        'Infinity',
        '-Infinity',
        '1e400',
        '1,5',
        '1_0',
        '1 2',
        true,
        <dynamic>[1],
        <String, dynamic>{'a': 1},
      ],
    );

    test('an integer string is an int and a decimal one a double', () {
      if (isWeb) return;
      expect(read<num>('5'), isA<int>());
      expect(read<num>('5.0'), isA<double>());
      expect(read<num>('1e3'), isA<double>());
      expect(read<num>(' 5 '), isA<int>());
      expect(read<num>(5), isA<int>());
      expect(read<num>(5.5), isA<double>());
    });

    test('an integer string beyond 64 bits reads as a double, on the VM', () {
      if (isWeb) return;
      expect(read<num>('9223372036854775807'), isA<int>());
      expect(read<num>('9223372036854775808'), 9223372036854775808.0);
      expect(read<num>('9223372036854775808'), isA<double>());
    });
  });

  group('BigInt', () {
    matrix<BigInt>(
      type: 'BigInt',
      ok: <Row>[
        (7, BigInt.from(7)),
        (-7, BigInt.from(-7)),
        (0, BigInt.zero),
        (2.0, BigInt.two),
        (-3.0, BigInt.from(-3)),
        ('12', BigInt.from(12)),
        ('-12', BigInt.from(-12)),
        ('+12', BigInt.from(12)),
        ('007', BigInt.from(7)),
        ('-0', BigInt.zero),
        (' 12 ', BigInt.from(12)),
        ('\t12\n', BigInt.from(12)),
        ('9223372036854775808', BigInt.parse('9223372036854775808')),
        ('-9223372036854775809', BigInt.parse('-9223372036854775809')),
        (
          '123456789012345678901234567890',
          BigInt.parse('123456789012345678901234567890'),
        ),
        (
          '-123456789012345678901234567890',
          BigInt.parse('-123456789012345678901234567890'),
        ),
        (1e19, BigInt.parse('10000000000000000000')),
        (BigInt.from(5), BigInt.from(5)),
      ],
      bad: <Object?>[
        1.5,
        -0.5,
        '1.5',
        '1.0',
        '1e3',
        '0x1F',
        '',
        '   ',
        'abc',
        '1_000',
        '--1',
        'NaN',
        '١٢',
        true,
        <dynamic>[1],
        <String, dynamic>{'a': 1},
      ],
    );
  });

  group('bool', () {
    matrix<bool>(
      type: 'bool',
      ok: <Row>[
        (true, true),
        (false, false),
        ('true', true),
        ('false', false),
        ('TRUE', true),
        ('FALSE', false),
        ('True', true),
        ('False', false),
        ('tRuE', true),
        ('fAlSe', false),
        (' true ', true),
        ('\ttrue\n', true),
        (' false ', false),
        ('1', true),
        ('0', false),
        (' 1 ', true),
        (' 0\n', false),
        (1, true),
        (0, false),
        (1.0, true),
        (0.0, false),
      ],
      bad: <Object?>[
        '',
        ' ',
        '01',
        '00',
        '2',
        '-1',
        '+1',
        '1.0',
        '0.0',
        'yes',
        'no',
        'y',
        'n',
        't',
        'f',
        'on',
        'off',
        'truee',
        'tru',
        'fals',
        'true false',
        '1 0',
        'null',
        '"true"',
        'truе',
        2,
        -1,
        0.5,
        1.5,
        <dynamic>[],
        <dynamic>[true],
        <String, dynamic>{},
      ],
    );
  });

  group('String', () {
    matrix<String>(
      type: 'String',
      ok: <Row>[
        ('abc', 'abc'),
        ('', ''),
        ('  ', '  '),
        (' x ', ' x '),
        (1, '1'),
        (-1, '-1'),
        (0, '0'),
        (1.5, '1.5'),
        (-1.5, '-1.5'),
      ],
      bad: <Object?>[
        true,
        false,
        <dynamic>[],
        <dynamic>['a'],
        <String, dynamic>{},
        <String, dynamic>{'a': 1},
      ],
    );

    test('a whole double, per platform', () {
      expect(read<String>(2.0), isWeb ? '2' : '2.0');
    });

    test('a bool is not turned into text', () {
      expect(messageOf<String>(true), 'expected String, got bool `true`');
    });
  });

  group('DateTime', () {
    final DateTime max = DateTime.utc(275760, 9, 13);

    group('ISO 8601', () {
      matrix<DateTime>(
        type: 'DateTime',
        ok: <Row>[
          ('2026-11-27', DateTime(2026, 11, 27)),
          ('2026-11-27T10:00:00', DateTime(2026, 11, 27, 10)),
          ('2026-11-27 10:00:00', DateTime(2026, 11, 27, 10)),
          ('2026-11-27T10:00:00Z', DateTime.utc(2026, 11, 27, 10)),
          ('2026-11-27T10:00:00z', DateTime.utc(2026, 11, 27, 10)),
          ('2026-11-27T10:00:00 Z', DateTime.utc(2026, 11, 27, 10)),
          ('2026-11-27T10:00:00+00:00', DateTime.utc(2026, 11, 27, 10)),
          ('2026-11-27T10:00:00-00:00', DateTime.utc(2026, 11, 27, 10)),
          ('2026-11-27T10:00:00+02:00', DateTime.utc(2026, 11, 27, 8)),
          ('2026-11-27T10:00:00+0200', DateTime.utc(2026, 11, 27, 8)),
          ('2026-11-27T10:00:00+02', DateTime.utc(2026, 11, 27, 8)),
          ('2026-11-27T10:00:00 +02:00', DateTime.utc(2026, 11, 27, 8)),
          ('2026-11-27T10:00:00-03:30', DateTime.utc(2026, 11, 27, 13, 30)),
          ('2026-11-27T10:00:00-0330', DateTime.utc(2026, 11, 27, 13, 30)),
          ('2026-11-27T10:00:00+05:45', DateTime.utc(2026, 11, 27, 4, 15)),
          ('2026-11-27T10:00:00+23:59', DateTime.utc(2026, 11, 26, 10, 1)),
          ('2026-01-01T00:30:00+01:00', DateTime.utc(2025, 12, 31, 23, 30)),
          ('2024-03-01T00:00:00+01:00', DateTime.utc(2024, 2, 29, 23)),
          ('2026-12-31T23:00:00-05:00', DateTime.utc(2027, 1, 1, 4)),
          ('2026-11-27T10:00:00.5', DateTime(2026, 11, 27, 10, 0, 0, 500)),
          ('2026-11-27T10:00:00.50', DateTime(2026, 11, 27, 10, 0, 0, 500)),
          ('2026-11-27T10:00:00.123', DateTime(2026, 11, 27, 10, 0, 0, 123)),
          ('2026-11-27T10:00:00,25', DateTime(2026, 11, 27, 10, 0, 0, 250)),
          ('2026-11-27T10:00:00.5Z', DateTime.utc(2026, 11, 27, 10, 0, 0, 500)),
          (
            '2026-11-27T10:00:00.5+02:00',
            DateTime.utc(2026, 11, 27, 8, 0, 0, 500),
          ),
          ('2026-11-27T10:00', DateTime(2026, 11, 27, 10)),
          ('2026-11-27T10', DateTime(2026, 11, 27, 10)),
          ('2026-11-27T10:00Z', DateTime.utc(2026, 11, 27, 10)),
          ('20261127', DateTime(2026, 11, 27)),
          ('20261127T101010', DateTime(2026, 11, 27, 10, 10, 10)),
          ('20261127T101010Z', DateTime.utc(2026, 11, 27, 10, 10, 10)),
          ('2023-12-31T23:59:59', DateTime(2023, 12, 31, 23, 59, 59)),
          ('2026-01-01T00:00:00', DateTime(2026)),
          ('9999-12-31', DateTime(9999, 12, 31)),
          ('+002026-01-01', DateTime(2026)),
          ('275760-09-13T00:00:00Z', max),
          (' 2026-11-27 ', DateTime(2026, 11, 27)),
          ('\n2026-11-27T10:00:00Z\t', DateTime.utc(2026, 11, 27, 10)),
          (DateTime.utc(2020, 5, 5), DateTime.utc(2020, 5, 5)),
        ],
        bad: <Object?>[
          '2026-00-10',
          '2026-13-01',
          '2026-99-99',
          '2026-01-00',
          '2026-01-32',
          '2026-1-1',
          '26-01-01',
          '2026/01/01',
          '01-01-2026',
          '2026-01-01T',
          '2026-01-01Tx',
          '2026-01-01T10:00:00.',
          '2026-01-01T10:00:00.Z',
          '2026-01-01T10:00:00ZZ',
          '2026-01-01T10:00:00Z+02',
          '2026-01-01x',
          '2026-01-01T10:00:00+2',
          '2026-01-01T10:00:00+02:0',
          '2026-01-01T10:00:00+02:000',
          'Z',
          'T10:00:00',
          'abc',
          'tomorrow',
          'now',
          '2026',
          '2026-01',
          '',
          '   ',
          '1700000000000',
          '0',
          true,
          1.5,
          <dynamic>[],
          <String, dynamic>{},
        ],
      );
    });

    group('every field at and past its range', () {
      final Map<String, bool> days = <String, bool>{
        // Feb 29 only in leap years: divisible by 4, but not by 100 unless
        // also by 400.
        '2024-02-29': true,
        '2000-02-29': true,
        '2400-02-29': true,
        '2028-02-29': true,
        '2026-02-29': false,
        '1900-02-29': false,
        '2100-02-29': false,
        '2023-02-29': false,
        '2024-02-30': false,
        '2026-02-28': true,
        '2026-02-30': false,
        '2026-02-31': false,
        '2026-01-31': true,
        '2026-03-31': true,
        '2026-05-31': true,
        '2026-07-31': true,
        '2026-08-31': true,
        '2026-10-31': true,
        '2026-12-31': true,
        '2026-04-30': true,
        '2026-06-30': true,
        '2026-09-30': true,
        '2026-11-30': true,
        '2026-04-31': false,
        '2026-06-31': false,
        '2026-09-31': false,
        '2026-11-31': false,
        '2026-01-01': true,
        '2026-12-01': true,
        '2026-00-01': false,
        '2026-13-01': false,
      };
      days.forEach((String text, bool valid) {
        test('$text is ${valid ? 'valid' : 'invalid'}', () {
          expect(read<DateTime>(text) != null, valid);
          expect(read<DateTime>('${text}T00:00:00Z') != null, valid);
          expect(read<DateTime>('${text}T00:00:00') != null, valid);
          expect(read<DateTime>(text.replaceAll('-', '')) != null, valid);
        });
      });

      final Map<String, bool> times = <String, bool>{
        '00:00:00': true,
        '23:59:59': true,
        '12:30:45': true,
        '24:00:00': false,
        '25:00:00': false,
        '99:00:00': false,
        '10:60:00': false,
        '10:99:00': false,
        '10:00:60': false,
        '10:00:61': false,
        '10:00:99': false,
        '23:59:60': false,
      };
      times.forEach((String text, bool valid) {
        test('time $text is ${valid ? 'valid' : 'invalid'}', () {
          expect(read<DateTime>('2026-06-01T$text') != null, valid);
          expect(read<DateTime>('2026-06-01 $text') != null, valid);
          expect(read<DateTime>('2026-06-01T${text}Z') != null, valid);
          expect(read<DateTime>('2026-06-01T$text+01:00') != null, valid);
        });
      });

      final Map<String, bool> zones = <String, bool>{
        '+00:00': true,
        '+23:59': true,
        '-23:59': true,
        '+24:00': false,
        '-24:00': false,
        '+99:00': false,
        '+02:60': false,
        '-02:99': false,
        '+0260': false,
        '+2400': false,
      };
      zones.forEach((String text, bool valid) {
        test('zone $text is ${valid ? 'valid' : 'invalid'}', () {
          expect(read<DateTime>('2026-06-01T10:00:00$text') != null, valid);
          expect(read<DateTime>('2026-06-01T10:00$text') != null, valid);
        });
      });

      test('an hour past range with minutes only', () {
        expect(read<DateTime>('2026-06-01T25'), isNull);
        expect(read<DateTime>('2026-06-01T24'), isNull);
        expect(read<DateTime>('2026-06-01T10:60'), isNull);
        expect(read<DateTime>('20260601T256000'), isNull);
      });
    });

    test('a date without a zone is local and one with a zone is UTC', () {
      expect(read<DateTime>('2026-11-27')!.isUtc, isFalse);
      expect(read<DateTime>('2026-11-27T10:00:00')!.isUtc, isFalse);
      expect(read<DateTime>('2026-11-27T10:00:00Z')!.isUtc, isTrue);
      expect(read<DateTime>('2026-11-27T10:00:00+02:00')!.isUtc, isTrue);
      expect(read<DateTime>('20261127T101010Z')!.isUtc, isTrue);
    });

    test('fractional seconds beyond milliseconds', () {
      final DateTime time = read<DateTime>('2026-11-27T10:00:00.123456789')!;
      expect(time.millisecond, 123);
      if (!isWeb) expect(time.microsecond, 456);
      final DateTime six = read<DateTime>('2026-11-27T10:00:00.000001Z')!;
      expect(six.millisecond, 0);
      if (!isWeb) expect(six.microsecond, 1);
    });

    test('the range of the year', () {
      expect(read<DateTime>('0000-01-01'), DateTime(0));
      expect(read<DateTime>('275760-09-13T00:00:01Z'), isNull);
      expect(read<DateTime>('275761-01-01T00:00:00Z'), isNull);
    });

    group('HTTP, e-mail and C formats', () {
      matrix<DateTime>(
        type: 'DateTime',
        ok: <Row>[
          (
            'Sun, 06 Nov 1994 08:49:37 GMT',
            DateTime.utc(1994, 11, 6, 8, 49, 37),
          ),
          (
            'Sun, 6 Nov 1994 08:49:37 GMT',
            DateTime.utc(1994, 11, 6, 8, 49, 37),
          ),
          (
            'Mon, 06 Nov 1994 08:49:37 GMT',
            DateTime.utc(1994, 11, 6, 8, 49, 37),
          ),
          (
            'Sun, 06 NOV 1994 08:49:37 GMT',
            DateTime.utc(1994, 11, 6, 8, 49, 37),
          ),
          (
            'Sunday, 06-Nov-94 08:49:37 GMT',
            DateTime.utc(1994, 11, 6, 8, 49, 37),
          ),
          (
            'Sunday, 06-Nov-49 08:49:37 GMT',
            DateTime.utc(2049, 11, 6, 8, 49, 37),
          ),
          (
            'Sunday, 06-Nov-50 08:49:37 GMT',
            DateTime.utc(1950, 11, 6, 8, 49, 37),
          ),
          (
            'Sunday, 06-Nov-00 08:49:37 GMT',
            DateTime.utc(2000, 11, 6, 8, 49, 37),
          ),
          (
            'Sunday, 06-Nov-99 08:49:37 GMT',
            DateTime.utc(1999, 11, 6, 8, 49, 37),
          ),
          ('Sun Nov  6 08:49:37 1994', DateTime.utc(1994, 11, 6, 8, 49, 37)),
          ('Sun Nov 6 08:49:37 1994', DateTime.utc(1994, 11, 6, 8, 49, 37)),
          ('Sun Nov 16 08:49:37 1994', DateTime.utc(1994, 11, 16, 8, 49, 37)),
          ('Sun Feb 29 00:00:00 2024', DateTime.utc(2024, 2, 29)),
          (
            'Wed, 21 Oct 2015 07:28:00 +0200',
            DateTime.utc(2015, 10, 21, 5, 28),
          ),
          (
            'Wed, 21 Oct 2015 07:28:00 -0330',
            DateTime.utc(2015, 10, 21, 10, 58),
          ),
          (
            'Wed, 21 Oct 2015 07:28:00 +0000',
            DateTime.utc(2015, 10, 21, 7, 28),
          ),
          ('Wed, 21 Oct 2015 07:28:00 UTC', DateTime.utc(2015, 10, 21, 7, 28)),
          ('Wed, 21 Oct 2015 07:28:00 UT', DateTime.utc(2015, 10, 21, 7, 28)),
          ('Wed, 21 Oct 2015 07:28:00 Z', DateTime.utc(2015, 10, 21, 7, 28)),
          ('Wed, 21 Oct 2015 07:28 GMT', DateTime.utc(2015, 10, 21, 7, 28)),
          ('21 Oct 2015 07:28', DateTime.utc(2015, 10, 21, 7, 28)),
          ('Wed, 21 Oct 15 07:28:00 GMT', DateTime.utc(2015, 10, 21, 7, 28)),
          ('Wed, 29 Feb 2024 00:00:00 GMT', DateTime.utc(2024, 2, 29)),
          ('29 Feb 2000 00:00', DateTime.utc(2000, 2, 29)),
          (
            ' Sun, 06 Nov 1994 08:49:37 GMT\n',
            DateTime.utc(1994, 11, 6, 8, 49, 37),
          ),
        ],
        bad: <Object?>[
          'Wed, 31 Feb 2015 07:28:00 GMT',
          'Wed, 29 Feb 2023 07:28:00 GMT',
          'Wed, 29 Feb 1900 07:28:00 GMT',
          'Wed, 00 Oct 2015 07:28:00 GMT',
          'Wed, 32 Oct 2015 07:28:00 GMT',
          'Wed, 31 Apr 2015 07:28:00 GMT',
          'Wed, 21 Foo 2015 07:28:00 GMT',
          'Wed, 21 Oct 2015 24:00:00 GMT',
          'Wed, 21 Oct 2015 07:60:00 GMT',
          'Wed, 21 Oct 2015 07:28:60 GMT',
          'Wed, 21 Oct 2015 07:28:00 +2500',
          'Wed, 21 Oct 2015 07:28:00 +0260',
          'Wed, 21 Oct 2015 07:28:00 EST',
          'Sun, 06 Nov 1994 08:49:37 EST',
          'Sun Nov 31 08:49:37 1994',
          'Sun Feb 30 08:49:37 1994',
          'Sun Feb 29 08:49:37 2023',
          'Sun Nov  6 25:49:37 1994',
          'Sun Nov  6 08:60:37 1994',
          'Sun Nov  6 08:49:60 1994',
          'Sun Nov  6 08:49:37',
          '06 Nov 1994',
          'Sun, 06 Nov 1994',
          'Sun, 06 Nov 1994 8:49:37 GMT',
          'Sun, 06 Nov 1994 08:49:37 GMT extra',
          'Sunday',
          'Nov 1994',
        ],
      );
    });

    group('epoch milliseconds', () {
      matrix<DateTime>(
        type: 'DateTime',
        ok: <Row>[
          (0, DateTime.fromMillisecondsSinceEpoch(0, isUtc: true)),
          (1, DateTime.fromMillisecondsSinceEpoch(1, isUtc: true)),
          (-1, DateTime.fromMillisecondsSinceEpoch(-1, isUtc: true)),
          (
            1700000000000,
            DateTime.fromMillisecondsSinceEpoch(1700000000000, isUtc: true),
          ),
          (
            8640000000000000,
            DateTime.fromMillisecondsSinceEpoch(8640000000000000, isUtc: true),
          ),
          (
            -8640000000000000,
            DateTime.fromMillisecondsSinceEpoch(-8640000000000000, isUtc: true),
          ),
        ],
        bad: <Object?>[8640000000000001, -8640000000000001, 1.5, -0.5],
      );

      test('is read as UTC', () {
        expect(read<DateTime>(0)!.isUtc, isTrue);
        expect(read<DateTime>(1700000000000)!.isUtc, isTrue);
      });

      test('a whole double is an epoch only on the web', () {
        if (isWeb) {
          expect(read<DateTime>(1000.0), DateTime.utc(1970, 1, 1, 0, 0, 1));
        } else {
          expect(read<DateTime>(1000.0), isNull);
        }
      });

      test('a numeric string is not an epoch', () {
        expect(read<DateTime>('0'), isNull);
        expect(read<DateTime>('1700000000000'), isNull);
        expect(read<DateTime>('-1'), isNull);
      });
    });
  });

  group('Uri', () {
    matrix<Uri>(
      type: 'Uri',
      ok: <Row>[
        ('http://x.y/z?q=1', Uri.parse('http://x.y/z?q=1')),
        ('https://example.com', Uri.parse('https://example.com')),
        ('/relative/path', Uri.parse('/relative/path')),
        ('relative', Uri.parse('relative')),
        (' /rel ', Uri.parse('/rel')),
        ('\nhttps://a.b\t', Uri.parse('https://a.b')),
        ('mailto:a@b.c', Uri.parse('mailto:a@b.c')),
        ('//host/path', Uri.parse('//host/path')),
        ('?q=1', Uri.parse('?q=1')),
        ('#frag', Uri.parse('#frag')),
        ('a b', Uri.parse('a b')),
        ('http://a.b/c%20d', Uri.parse('http://a.b/c%20d')),
        (Uri.parse('http://a.b'), Uri.parse('http://a.b')),
      ],
      bad: <Object?>[
        '',
        ' ',
        '\n\t',
        'http://[bad',
        'http://host:abc',
        1,
        1.5,
        true,
        <dynamic>['http://a.b'],
        <String, dynamic>{'a': 'b'},
      ],
    );
  });

  group('Map<String, dynamic> and Map<String, Object?>', () {
    final List<Row> okRows = <Row>[
      (<String, dynamic>{}, <String, dynamic>{}),
      (<String, dynamic>{'a': 1}, <String, dynamic>{'a': 1}),
      (<String, dynamic>{'a': null}, <String, dynamic>{'a': null}),
      (
        <String, dynamic>{
          'a': <String, dynamic>{
            'b': <dynamic>[1, 2],
          },
        },
        <String, dynamic>{
          'a': <String, dynamic>{
            'b': <dynamic>[1, 2],
          },
        },
      ),
      (<dynamic, dynamic>{'a': 1}, <String, dynamic>{'a': 1}),
      (<Object, Object?>{'a': null}, <String, dynamic>{'a': null}),
      (
        <Object?, Object?>{'a': 1, 'b': 'x'},
        <String, dynamic>{'a': 1, 'b': 'x'},
      ),
    ];
    final List<Object?> badRows = <Object?>[
      <dynamic, dynamic>{1: 2},
      <dynamic, dynamic>{'a': 1, 2: 3},
      <dynamic, dynamic>{null: 1},
      <int, int>{1: 1},
      <dynamic>[],
      <dynamic>[
        <String, dynamic>{'a': 1},
      ],
      'a',
      '{"a":1}',
      1,
      1.5,
      true,
    ];

    group('dynamic', () {
      matrix<Map<String, dynamic>>(
        type: 'Map<String, dynamic>',
        ok: okRows,
        bad: badRows,
      );
    });
    group('Object?', () {
      matrix<Map<String, Object?>>(
        type: 'Map<String, Object?>',
        ok: okRows,
        bad: badRows,
      );
    });

    test('the result has the requested type', () {
      expect(
        read<Map<String, dynamic>>(<dynamic, dynamic>{'a': 1}),
        isA<Map<String, dynamic>>(),
      );
      expect(
        read<Map<String, Object?>>(<dynamic, dynamic>{'a': 1}),
        isA<Map<String, Object?>>(),
      );
    });
  });

  group('registerEnum by name', () {
    setUp(() => Urdume.registerEnum(Color.values));

    matrix<Color>(
      ok: <Row>[
        ('red', Color.red),
        ('green', Color.green),
        ('blue', Color.blue),
        (Color.green, Color.green),
      ],
      bad: <Object?>[
        'Red',
        'RED',
        ' red ',
        'red\n',
        'purple',
        '',
        ' ',
        '0',
        '1',
        'Color.red',
        0,
        1,
        0.0,
        true,
        <dynamic>['red'],
        <String, dynamic>{'red': 1},
      ],
    );

    test('the error shows the raw value', () {
      expect(
        messageOf<Color>('Red'),
        'expected ${name<Color>()}, got String `Red`',
      );
      expect(messageOf<Color>(0), 'expected ${name<Color>()}, got int `0`');
    });
  });

  group('registerEnum caseSensitive: false', () {
    setUp(() => Urdume.registerEnum(Color.values, caseSensitive: false));

    matrix<Color>(
      ok: <Row>[
        ('red', Color.red),
        ('Red', Color.red),
        ('RED', Color.red),
        ('rEd', Color.red),
        ('GREEN', Color.green),
        ('Blue', Color.blue),
      ],
      bad: <Object?>[' red ', 'purple', '', 0, true],
    );

    test('names that differ only by case clash', () {
      expect(
        () => Urdume.registerEnum(Twin.values, caseSensitive: false),
        throwsA(
          isA<ArgumentError>().having(
            (e) => e.message,
            'message',
            contains('both match "a"'),
          ),
        ),
      );
    });

    test('and are two values when the case counts', () {
      Urdume.reset();
      Urdume.registerEnum(Twin.values);
      expect(read<Twin>('a'), Twin.a);
      expect(read<Twin>('A'), Twin.A);
    });
  });

  group('registerEnum by int codes', () {
    setUp(() => Urdume.registerEnum(Level.values, by: (l) => l.n));

    matrix<Level>(
      ok: <Row>[
        (1, Level.low),
        (2, Level.mid),
        (3, Level.high),
        (1.0, Level.low),
        (3.0, Level.high),
        ('1', Level.low),
        ('2', Level.mid),
        ('3', Level.high),
        (' 2 ', Level.mid),
        ('\t3\n', Level.high),
        ('+1', Level.low),
        ('01', Level.low),
        ('001', Level.low),
        ('2.0', Level.mid),
        ('2.00', Level.mid),
        ('1e0', Level.low),
        ('1E0', Level.low),
        ('2e0', Level.mid),
        ('3.0000', Level.high),
        (Level.mid, Level.mid),
      ],
      bad: <Object?>[
        0,
        4,
        -1,
        1.5,
        0.0,
        '0',
        '4',
        '-1',
        '1.5',
        '0x1',
        '0x01',
        'abc',
        'low',
        'Level.low',
        '',
        ' ',
        'NaN',
        'Infinity',
        '1e400',
        '1_0',
        '1 2',
        '١',
        true,
        false,
        <dynamic>[1],
        <String, dynamic>{'n': 1},
      ],
    );

    test('the name is not a key when by is given', () {
      expect(read<Level>('low'), isNull);
      expect(read<Level>('mid'), isNull);
    });
  });

  group('registerEnum by double codes', () {
    setUp(() => Urdume.registerEnum(Ratio.values, by: (r) => r.share));

    matrix<Ratio>(
      ok: <Row>[
        (0.25, Ratio.quarter),
        (0.5, Ratio.half),
        (1, Ratio.whole),
        (1.0, Ratio.whole),
        ('0.25', Ratio.quarter),
        ('.5', Ratio.half),
        ('0.50', Ratio.half),
        ('5e-1', Ratio.half),
        (' 0.5 ', Ratio.half),
        ('1', Ratio.whole),
        ('1.0', Ratio.whole),
        ('+1', Ratio.whole),
      ],
      bad: <Object?>[0.3, 0, 2, '0.3', '0', '2', 'half', '', 'NaN', true],
    );
  });

  group('registerEnum by String codes', () {
    setUp(() => Urdume.registerEnum(Grade.values, by: (g) => g.code));

    matrix<Grade>(
      ok: <Row>[('L', Grade.a), ('M', Grade.b), ('H', Grade.c)],
      bad: <Object?>[
        'l',
        'h',
        'a',
        'low',
        'Grade.a',
        '',
        ' ',
        '1',
        'LL',
        0,
        1,
        true,
      ],
    );

    test('case-insensitive codes', () {
      Urdume.reset();
      Urdume.registerEnum(
        Grade.values,
        by: (g) => g.code,
        caseSensitive: false,
      );
      expect(read<Grade>('l'), Grade.a);
      expect(read<Grade>('L'), Grade.a);
      expect(read<Grade>('m'), Grade.b);
      expect(read<Grade>('x'), isNull);
    });
  });

  group('registerEnum mixed text and numeric codes', () {
    setUp(() => Urdume.registerEnum(Mixed.values, by: (m) => m.code));

    matrix<Mixed>(
      ok: <Row>[
        ('x', Mixed.text),
        (2, Mixed.number),
        (2.0, Mixed.number),
        ('2', Mixed.number),
        (' 2 ', Mixed.number),
        ('2.0', Mixed.number),
        ('3', Mixed.digits),
        (3, Mixed.three),
        (3.0, Mixed.three),
        (' 3 ', Mixed.three),
        ('3.0', Mixed.three),
        ('+3', Mixed.three),
      ],
      bad: <Object?>['X', 'y', '', 1, '1', 4, '4', 2.5, true],
    );

    test('a text code wins over a number with the same digits', () {
      expect(read<Mixed>('3'), Mixed.digits);
      expect(read<Mixed>(3), Mixed.three);
    });

    test('case-insensitive text codes', () {
      Urdume.reset();
      Urdume.registerEnum(
        Mixed.values,
        by: (m) => m.code,
        caseSensitive: false,
      );
      expect(read<Mixed>('X'), Mixed.text);
      expect(read<Mixed>('3'), Mixed.digits);
      expect(read<Mixed>(' 3 '), Mixed.three);
    });
  });

  group('registerEnum clashes', () {
    void clash(String reason, void Function() register) {
      test(reason, () {
        expect(
          register,
          throwsA(
            isA<ArgumentError>().having(
              (e) => e.message,
              'message',
              contains('both match "'),
            ),
          ),
        );
        expect(Urdume.canConvert<Level>(), isFalse);
        expect(Urdume.canConvert<Mixed>(), isFalse);
      });
    }

    clash(
      'the same int code',
      () => Urdume.registerEnum(Level.values, by: (_) => 1),
    );
    clash(
      'the same String code',
      () => Urdume.registerEnum(Level.values, by: (_) => 'same'),
    );
    clash(
      'an int and the equal double',
      () => Urdume.registerEnum(
        Level.values,
        by: (l) => l == Level.low ? 1 : (l == Level.mid ? 1.0 : 3),
      ),
    );
    clash(
      'text codes that differ by case',
      () => Urdume.registerEnum(
        Grade.values,
        by: (_) => 'x',
        caseSensitive: false,
      ),
    );
    clash(
      'upper and lower case when not case-sensitive',
      () => Urdume.registerEnum(
        Mixed.values,
        by: (m) => m == Mixed.text ? 'X' : (m == Mixed.digits ? 'x' : m.code),
        caseSensitive: false,
      ),
    );

    test('a text code and a number never clash', () {
      Urdume.registerEnum(
        Level.values,
        by: (l) => l == Level.low ? 1 : (l == Level.mid ? '1' : 3),
      );
      expect(read<Level>('1'), Level.mid);
      expect(read<Level>(1), Level.low);
      expect(read<Level>(3), Level.high);
      expect(read<Level>('3'), Level.high);
    });
  });

  group('registerEnum name', () {
    test('the error and canConvert use the given name', () {
      Urdume.registerEnum(Level.values, by: (l) => l.n, name: 'Priority');
      expect(messageOf<Level>('zz'), 'expected Priority, got String `zz`');
      expect(messageOf<Level>(null), 'is null, expected Priority');
      expect(messageOf<Level?>('zz'), 'expected Priority?, got String `zz`');
      expect(
        errorOf(() => UrdumeValue<List<Level>>(<dynamic>[1, 9]).required),
        '[1]: expected Priority, got int `9`',
      );
    });

    test('without a name the type name is used', () {
      Urdume.registerEnum(Color.values);
      expect(
        messageOf<Color>('zz'),
        'expected ${name<Color>()}, got String `zz`',
      );
    });
  });

  group('enums inside collections', () {
    setUp(() {
      Urdume.registerEnum(Color.values, caseSensitive: false);
      Urdume.registerEnum(Level.values, by: (l) => l.n);
    });

    test('lists, maps and nullable items', () {
      final Map<String, dynamic> data = <String, dynamic>{
        'colors': <dynamic>['red', 'GREEN', null],
        'levels': <dynamic>[1, '2', 3.0],
        'byColor': <String, dynamic>{'Red': 1, 'blue': '3'},
      };
      expect(data.get<List<Color?>>('colors').required, <Color?>[
        Color.red,
        Color.green,
        null,
      ]);
      expect(data.get<List<Level>>('levels').required, <Level>[
        Level.low,
        Level.mid,
        Level.high,
      ]);
      expect(data.get<Map<Color, Level>>('byColor').required, <Color, Level>{
        Color.red: Level.low,
        Color.blue: Level.high,
      });
      expect(
        errorOf(() => data.get<List<Color>>('colors').required),
        'colors[2]: is null, expected ${name<Color>()}',
      );
    });

    test('mapOf converts the keys', () {
      final Map<String, dynamic> data = <String, dynamic>{
        'x': <String, dynamic>{'1': 'a', ' 2 ': 'b', 'zz': 'c'},
      };
      expect(data.get('x').mapOf<Level, String>().or(const {}), <Level, String>{
        Level.low: 'a',
        Level.mid: 'b',
      });
    });
  });

  group('Set<E>', () {
    setUp(() {
      Urdume.registerEnum(Color.values, caseSensitive: false);
    });

    test('from a list, repeated items kept once in first-seen order', () {
      final Set<int> ids = read<Set<int>>(<dynamic>[3, '3', 3.0, 1, 2, 1])!;
      expect(ids, <int>{3, 1, 2});
      expect(ids.toList(), <int>[3, 1, 2]);
      expect(ids, isA<Set<int>>());
    });

    test('the elements are converted before they are compared', () {
      expect(read<Set<int>>(<dynamic>['1', 1, ' 1 ', 1.0]), <int>{1});
      expect(read<Set<String>>(<dynamic>['a', 'a', 'b', 'a']), <String>{
        'a',
        'b',
      });
      expect(
        read<Set<String>>(<dynamic>['a', 'a', 'b', 'a'])!.toList(),
        <String>['a', 'b'],
      );
      expect(read<Set<double>>(<dynamic>[1, 1.0, '1']), <double>{1.0});
      expect(read<Set<Color>>(<dynamic>['red', 'RED', 'Blue', 'red']), <Color>{
        Color.red,
        Color.blue,
      });
      expect(
        read<Set<Color>>(<dynamic>['red', 'RED', 'Blue', 'red'])!.toList(),
        <Color>[Color.red, Color.blue],
      );
    });

    test('numbers and their text are different strings', () {
      final Set<String> text = read<Set<String>>(<dynamic>[1, '1', 1.5])!;
      expect(text.containsAll(<String>['1', '1.5']), isTrue);
      expect(text.length, 2);
    });

    test('empty and single', () {
      expect(read<Set<int>>(<dynamic>[]), <int>{});
      expect(read<Set<int>>(<dynamic>[]), isA<Set<int>>());
      expect(read<Set<int>>(<dynamic>[7]), <int>{7});
      expect(read<Set<int>>(<dynamic>[7, 7, 7]), <int>{7});
    });

    test('nullable items: null is kept once', () {
      expect(read<Set<int?>>(<dynamic>[null, 1, null, '1']), <int?>{null, 1});
      expect(read<Set<int?>>(<dynamic>[null, 1, null])!.toList(), <int?>[
        null,
        1,
      ]);
      expect(read<Set<Color?>>(<dynamic>[null, 'red']), <Color?>{
        null,
        Color.red,
      });
    });

    test('a null item fails a non-nullable set', () {
      expect(read<Set<int>>(<dynamic>[1, null]), isNull);
      expect(messageOf<Set<int>>(<dynamic>[1, null]), 'is null, expected int');
    });

    test('dynamic and Object? items are read as they are', () {
      expect(read<Set<dynamic>>(<dynamic>[1, null, 1, 'a']), <dynamic>{
        1,
        null,
        'a',
      });
      expect(read<Set<Object?>>(<dynamic>[1, null, 1]), <Object?>{1, null});
    });

    test('a nullable set', () {
      expect(read<Set<int>?>(null), isNull);
      expect(read<Set<int>?>(<dynamic>[1, 1]), <int>{1});
      expect(UrdumeValue<Set<int>?>(null).required, isNull);
      expect(messageOf<Set<int>>(null), 'is null, expected Set<int>');
    });

    test('all or nothing, the path names the failing item', () {
      expect(read<Set<int>>(<dynamic>[1, 'x', 3]), isNull);
      expect(
        messageOf<Set<int>>(<dynamic>[1, 'x', 3]),
        'expected int, got String `x`',
      );
      final Map<String, dynamic> data = <String, dynamic>{
        'ids': <dynamic>[1, 2, 'x', 'y'],
        'colors': <dynamic>['red', 'purple'],
        'm': <String, dynamic>{
          'a': <dynamic>[1, 1],
          'b': <dynamic>[2, 'z'],
        },
        'l': <dynamic>[
          <dynamic>[1],
          <dynamic>[2, 'z'],
        ],
      };
      expect(
        errorOf(() => data.get<Set<int>>('ids').required),
        'ids[2]: expected int, got String `x`',
      );
      expect(
        errorOf(() => data.get<Set<Color>>('colors').required),
        'colors[1]: expected ${name<Color>()}, got String `purple`',
      );
      expect(
        errorOf(() => data.get<Map<String, Set<int>>>('m').required),
        'm.b[1]: expected int, got String `z`',
      );
      expect(
        errorOf(() => data.get<List<Set<int>>>('l').required),
        'l[1][1]: expected int, got String `z`',
      );
    });

    test('nested in a map and in a list', () {
      expect(
        read<Map<String, Set<int>>>(<String, dynamic>{
          'a': <dynamic>[1, 1, 2],
          'b': <dynamic>[],
        }),
        <String, Set<int>>{
          'a': <int>{1, 2},
          'b': <int>{},
        },
      );
      expect(
        read<List<Set<int>>>(<dynamic>[
          <dynamic>[1, 1],
          <dynamic>[2],
        ]),
        <Set<int>>[
          <int>{1},
          <int>{2},
        ],
      );
      expect(
        read<Set<List<int>>>(<dynamic>[
          <dynamic>[1],
        ])!.length,
        1,
      );
    });

    test('anything that is not a list is rejected', () {
      for (final Object? raw in <Object?>[
        'a',
        '[1]',
        '',
        1,
        1.5,
        true,
        <String, dynamic>{'a': 1},
        <String, dynamic>{},
      ]) {
        expect(read<Set<int>>(raw), isNull, reason: show(raw));
        expect(
          messageOf<Set<int>>(raw),
          startsWith('expected Set<int>, got '),
          reason: show(raw),
        );
        expect(
          messageOf<Set<int>?>(raw),
          startsWith('expected Set<int>?, got '),
          reason: show(raw),
        );
      }
    });

    test('a list of lists is not a set of ints', () {
      expect(
        read<Set<int>>(<dynamic>[
          <dynamic>[1],
        ]),
        isNull,
      );
      expect(
        messageOf<Set<int>>(<dynamic>[
          <dynamic>[1],
        ]),
        'expected int, got List `[1]`',
      );
    });

    test('a value that already is a Set of the type is accepted as it is', () {
      final Set<int> raw = <int>{1, 2};
      expect(UrdumeValue<Set<int>>(raw).required, same(raw));
      expect(UrdumeValue<Object>(raw).required, same(raw));
    });

    test('canConvert follows the item type', () {
      expect(Urdume.canConvert<Set<int>>(), isTrue);
      expect(Urdume.canConvert<Set<int?>>(), isTrue);
      expect(Urdume.canConvert<Set<Color>>(), isTrue);
      expect(Urdume.canConvert<Set<Level>>(), isFalse);
      expect(Urdume.canConvert<Map<String, Set<int>>>(), isTrue);
    });
  });

  group('onlyInt', () {
    int? only(Object? raw) => UrdumeValue<int>(raw).onlyInt.orNull;

    final List<Row> ok = <Row>[
      (4, 4),
      (-4, -4),
      (0, 0),
      (4.0, 4),
      (-4.0, -4),
      (0.0, 0),
      (-0.0, 0),
      ('4', 4),
      (' 4 ', 4),
      ('+4', 4),
      ('-4', -4),
      ('007', 7),
      (1e15, 1000000000000000),
    ];
    for (final (Object? raw, Object? want) in ok) {
      test('keeps ${show(raw)}', () {
        expect(only(raw), want);
        expect(UrdumeValue<int>(raw).onlyInt.required, want);
      });
    }

    for (final double raw in <double>[4.9, -4.9, 0.5, -0.5, 4.1, 1.0000001]) {
      test('rejects $raw but get<int> truncates it', () {
        expect(only(raw), isNull);
        expect(UrdumeValue<int>(raw).onlyInt.or(-1), -1);
        expect(UrdumeValue<int>(raw).orNull, raw.truncate());
      });
    }

    test('the message of a fractional number', () {
      expect(
        errorOf(
          () => <String, dynamic>{'q': 4.9}.get<int>('q').onlyInt.required,
        ),
        'q: expected int, got double `4.9` (has a fractional part)',
      );
      expect(
        errorOf(
          () => <String, dynamic>{'q': -0.5}.get<int>('q').onlyInt.required,
        ),
        'q: expected int, got double `-0.5` (has a fractional part)',
      );
    });

    test('everything that is not a number is left to int', () {
      for (final Object? raw in <Object?>[
        'x',
        '4.5',
        '4.0',
        '',
        true,
        <dynamic>[4],
        double.nan,
      ]) {
        expect(only(raw), isNull, reason: show(raw));
      }
      expect(messageOf<int>('4.5'), 'expected int, got String `4.5`');
    });

    test('missing and null stay missing and null', () {
      expect(<String, dynamic>{}.get<int>('q').onlyInt.optional, isNull);
      expect(<String, dynamic>{'q': null}.get<int>('q').onlyInt.orNull, isNull);
      expect(<String, dynamic>{}.get<int>('q').onlyInt.or(9), 9);
    });

    test('a double beyond 64 bits is left to int, on the VM', () {
      if (isWeb) return;
      expect(only(1e19), isNull);
      expect(only(1e300), isNull);
      expect(only(9223372036854775808.0), isNull);
      expect(only(-9223372036854775808.0), int.parse('-9223372036854775808'));
    });

    test('the fallback is reported once, as `or`', () {
      final List<UrdumeFailure> failures = <UrdumeFailure>[];
      Urdume.onFailure = failures.add;
      expect(<String, dynamic>{'q': 4.9}.get<int>('q').onlyInt.or(0), 0);
      expect(failures, hasLength(1));
      expect(failures.single.operation, UrdumeOperation.or);
      expect(failures.single.path, 'q');
      expect(failures.single.raw, 4.9);
      expect(failures.single.fallback, 0);
      expect(
        failures.single.error.message,
        'expected int, got double `4.9` (has a fractional part)',
      );
    });

    test('a whole value reports nothing', () {
      final List<UrdumeFailure> failures = <UrdumeFailure>[];
      Urdume.onFailure = failures.add;
      expect(<String, dynamic>{'q': 4.0}.get<int>('q').onlyInt.or(0), 4);
      expect(failures, isEmpty);
    });
  });
}
