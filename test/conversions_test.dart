import 'package:test/test.dart';
import 'package:urdume/urdume.dart';

/// Converts [raw] to [T] through a root value.
T? as<T>(Object? raw) => UrdumeValue<T>(raw).orNull;

void main() {
  setUp(Urdume.reset);
  tearDown(Urdume.reset);

  group('int', () {
    test('accepts ints and integer strings, not decimals', () {
      expect(as<int>(7), 7);
      expect(as<int>(-7), -7);
      expect(as<int>(3.7), isNull);
      expect(as<int>(-3.7), isNull);
      expect(as<int>('12'), 12);
      expect(as<int>('-12'), -12);
      expect(as<int>('+12'), 12);
      expect(as<int>('  12\n'), 12);
    });

    test('rejects a double outside the 64-bit range', () {
      // On the web every whole number is an int already, read as it is.
      if (identical(0, 0.0)) return;
      expect(as<int>(12345678901234567890.0), isNull);
      expect(as<int>(1e300), isNull);
      expect(as<int>(-1e300), isNull);
      expect(as<int>(9223372036854775808.0), isNull);
      expect(as<int>(-9223372036854775808.0), isNull);
      expect(as<int>(9223372036854774784.0), isNull);
    });

    test('rejects non-integer strings, non-finite numbers and other types', () {
      for (final Object raw in <Object>[
        '3.5',
        '1e3',
        '0x1F',
        '-0x1F',
        '',
        '   ',
        'abc',
        double.nan,
        double.infinity,
        double.negativeInfinity,
        true,
        <dynamic>[1],
        <String, dynamic>{'a': 1},
      ]) {
        expect(as<int>(raw), isNull, reason: '$raw');
      }
    });

    test('reads strings like int.tryParse of the trimmed text, base 10', () {
      for (final String raw in <String>[
        '0',
        '7',
        '007',
        '-0',
        '-',
        '--1',
        '1-',
        '+',
        '12a',
        '١٢', // Arabic-Indic digits
        '/',
        ':',
        ' -5 ',
        '999999999999999', // 15 digits
        '-99999999999999', // 15 characters
        '1234567890123456', // 16 digits
        '-1234567890123456',
        '9007199254740993',
      ]) {
        final int? parsed = int.tryParse(raw.trim(), radix: 10);
        // On the web an int beyond 2^53 is not exact: such text is invalid.
        final int? expected =
            identical(0, 0.0) &&
                parsed != null &&
                parsed.abs() > 9007199254740991
            ? null
            : parsed;
        final int? actual = as<int>(raw);
        expect(actual, expected, reason: raw);
        expect(actual?.isNegative, expected?.isNegative, reason: raw);
      }
    });

    test('text beyond the safe integer range is invalid on the web', () {
      const bool web = identical(0, 0.0);
      expect(as<int>('9007199254740991'), 9007199254740991);
      expect(as<int>(' -9007199254740991 '), -9007199254740991);
      expect(as<int>('99999999999999999999999999'), isNull);
      for (final String text in <String>[
        '9007199254740993',
        '-9007199254740993',
        '9223372036854775807',
      ]) {
        expect(as<int>(text), web ? isNull : int.parse(text), reason: text);
      }
      if (web) {
        expect(
          () => UrdumeValue<int>('9007199254740993').required,
          throwsA(
            isA<UrdumeException>().having(
              (e) => e.message,
              'message',
              'expected int, got String `9007199254740993`',
            ),
          ),
        );
      }
    });
  });

  group('double', () {
    test('accepts finite numbers and numeric strings', () {
      expect(as<double>(2), 2.0);
      expect(as<double>(2), isA<double>());
      expect(as<double>(3.5), 3.5);
      expect(as<double>('3.5'), 3.5);
      expect(as<double>(' -0.25 '), -0.25);
      expect(as<double>('1e3'), 1000.0);
      expect(as<double>('7'), 7.0);
    });

    test('rejects NaN, infinities and other types', () {
      for (final Object raw in <Object>[
        double.nan,
        double.infinity,
        double.negativeInfinity,
        'NaN',
        'Infinity',
        '-Infinity',
        'abc',
        '',
        false,
        <dynamic>[],
      ]) {
        expect(as<double>(raw), isNull, reason: '$raw');
      }
    });
  });

  group('num', () {
    test('keeps ints as ints and doubles as doubles', () {
      expect(as<num>(5), isA<int>());
      expect(as<num>(5.5), 5.5);
      expect(as<num>('5'), isA<int>());
      expect(as<num>('5.0'), isA<double>());
      expect(as<num>(' 2.5 '), 2.5);
    });

    test('reads only decimal text', () {
      expect(as<num>('0x1F'), isNull);
      expect(as<num>('-0x1F'), isNull);
      expect(as<num>('31'), 31);
      expect(as<num>('1e3'), 1000.0);
      expect(as<num>('99999999999999999999'), 1e20);
    });

    test('rejects non-finite values and other types', () {
      for (final Object raw in <Object>[
        double.nan,
        double.infinity,
        'NaN',
        'Infinity',
        'x',
        true,
      ]) {
        expect(as<num>(raw), isNull, reason: '$raw');
      }
    });
  });

  group('bool', () {
    test('accepts bools, "true"/"false" in any case and 1/0', () {
      expect(as<bool>(true), isTrue);
      expect(as<bool>(false), isFalse);
      expect(as<bool>('true'), isTrue);
      expect(as<bool>('TRUE'), isTrue);
      expect(as<bool>(' False '), isFalse);
      expect(as<bool>(1), isTrue);
      expect(as<bool>(0), isFalse);
      expect(as<bool>(1.0), isTrue);
      expect(as<bool>(0.0), isFalse);
      expect(as<bool>('1'), isTrue);
      expect(as<bool>('0'), isFalse);
      expect(as<bool>(' 1\n'), isTrue);
      expect(as<bool>('\u00A00 '), isFalse);
      expect(as<bool>('\ttRuE'), isTrue);
      expect(as<bool>('FaLsE\u2028'), isFalse);
    });

    test('rejects anything else', () {
      for (final Object raw in <Object>[
        2,
        -1,
        0.5,
        'yes',
        'no',
        '01',
        '1.0',
        '2',
        'tru',
        'truee',
        'fals',
        'trUe!',
        ' t rue',
        '',
        '   ',
        <dynamic>[],
      ]) {
        expect(as<bool>(raw), isNull, reason: '$raw');
      }
    });
  });

  group('String', () {
    test('accepts strings and finite numbers', () {
      expect(as<String>('hi'), 'hi');
      expect(as<String>(''), '');
      expect(as<String>(42), '42');
      expect(as<String>(3.7), '3.7');
      expect(as<String>(-1), '-1');
    });

    test('rejects bools, collections and non-finite numbers', () {
      for (final Object raw in <Object>[
        true,
        double.nan,
        double.infinity,
        <dynamic>['a'],
        <String, dynamic>{},
      ]) {
        expect(as<String>(raw), isNull, reason: '$raw');
      }
    });
  });

  group('DateTime', () {
    test('accepts ISO-8601 strings (trimmed)', () {
      expect(
        as<DateTime>('2026-11-27T10:00:00Z'),
        DateTime.utc(2026, 11, 27, 10),
      );
      expect(as<DateTime>('2026-11-27T10:00:00Z')!.isUtc, isTrue);
      expect(as<DateTime>('2026-11-27'), DateTime(2026, 11, 27));
      expect(as<DateTime>('2026-11-27')!.isUtc, isFalse);
      expect(
        as<DateTime>(' 2026-11-27T10:00:00+03:00 '),
        DateTime.utc(2026, 11, 27, 7),
      );
    });

    test('accepts epoch milliseconds as UTC, within DateTime range', () {
      expect(as<DateTime>(0), DateTime.utc(1970));
      expect(as<DateTime>(0)!.isUtc, isTrue);
      expect(as<DateTime>(1795773600000), DateTime.utc(2026, 11, 27, 10));
      expect(as<DateTime>(-1000), DateTime.utc(1969, 12, 31, 23, 59, 59));
      expect(as<DateTime>(8640000000000000), isNotNull);
      expect(as<DateTime>(-8640000000000000), isNotNull);
      expect(as<DateTime>(8640000000000001), isNull);
      expect(as<DateTime>(-8640000000000001), isNull);
    });

    test('rejects invalid strings, doubles and other types', () {
      for (final Object raw in <Object>[
        'not-a-date',
        '',
        double.nan,
        8.7e15,
        true,
        <dynamic>[],
      ]) {
        expect(as<DateTime>(raw), isNull, reason: '$raw');
      }
    });

    test('keeps DateTime instances as they are', () {
      final DateTime now = DateTime.now();
      expect(as<DateTime>(now), same(now));
    });

    test('accepts RFC 1123 / RFC 2822 dates (HTTP, RSS, e-mail) as UTC', () {
      final DateTime expected = DateTime.utc(2015, 10, 21, 7, 28);
      for (final String raw in <String>[
        'Wed, 21 Oct 2015 07:28:00 GMT',
        'Wed, 21 Oct 2015 07:28:00 UTC',
        'Wed, 21 Oct 2015 07:28:00 UT',
        'Wed, 21 Oct 2015 07:28:00 Z',
        'Wed, 21 Oct 2015 07:28:00 +0000',
        'Wed, 21 Oct 2015 07:28:00',
        '21 Oct 2015 07:28:00 GMT',
        'Wed, 21 Oct 2015 07:28 GMT',
        'wed, 21 oct 2015 07:28:00 gmt'.replaceAll('gmt', 'GMT'),
        ' Wed, 21 Oct 2015 07:28:00 GMT ',
        'Wed, 21 Oct 15 07:28:00 GMT',
        'Wed, 21 Oct 2015 09:28:00 +0200',
        'Wed, 21 Oct 2015 03:58:00 -0330',
      ]) {
        expect(as<DateTime>(raw), expected, reason: raw);
        expect(as<DateTime>(raw)!.isUtc, isTrue, reason: raw);
      }
      expect(
        as<DateTime>('Tue, 1 Jul 2003 10:52:37 +0200'),
        DateTime.utc(2003, 7, 1, 8, 52, 37),
      );
    });

    test('accepts RFC 850 and asctime dates', () {
      final DateTime expected = DateTime.utc(1994, 11, 6, 8, 49, 37);
      expect(as<DateTime>('Sunday, 06-Nov-94 08:49:37 GMT'), expected);
      expect(as<DateTime>('Sun Nov  6 08:49:37 1994'), expected);
      expect(
        as<DateTime>('Mon Nov 16 08:49:37 1994'),
        DateTime.utc(1994, 11, 16, 8, 49, 37),
      );
    });

    test('reads two-digit years like RFC 2822: 00-49 are 20xx', () {
      expect(as<DateTime>('01 Jan 49 00:00 GMT')!.year, 2049);
      expect(as<DateTime>('01 Jan 50 00:00 GMT')!.year, 1950);
      expect(as<DateTime>('01 Jan 00 00:00 GMT')!.year, 2000);
    });

    test('rejects HTTP-like dates with fields out of range', () {
      for (final String raw in <String>[
        'Wed, 31 Feb 2015 07:28:00 GMT',
        'Wed, 00 Oct 2015 07:28:00 GMT',
        'Wed, 21 Foo 2015 07:28:00 GMT',
        'Wed, 21 Oct 2015 24:00:00 GMT',
        'Wed, 21 Oct 2015 07:60:00 GMT',
        'Wed, 21 Oct 2015 07:28:60 GMT',
        'Wed, 21 Oct 2015 07:28:00 +2400',
        'Wed, 21 Oct 2015 07:28:00 +0060',
        'Wed, 21 Oct 2015 07:28:00 EST',
        'Wed, 21 Oct 215 07:28:00 GMT',
        'Sun Nov  6 08:49:37',
        'Sun Foo  6 08:49:37 1994',
      ]) {
        expect(as<DateTime>(raw), isNull, reason: raw);
      }
    });
  });

  group('BigInt', () {
    test('accepts ints, whole doubles and decimal integer strings', () {
      expect(as<BigInt>(7), BigInt.from(7));
      expect(as<BigInt>(-7), BigInt.from(-7));
      expect(as<BigInt>(1e20), BigInt.parse('100000000000000000000'));
      expect(as<BigInt>(2.0), BigInt.two);
      expect(
        as<BigInt>(' 123456789012345678901234567890 '),
        BigInt.parse('123456789012345678901234567890'),
      );
      expect(as<BigInt>('-5'), BigInt.from(-5));
      expect(as<BigInt>('+5'), BigInt.from(5));
      expect(as<BigInt>(BigInt.one), BigInt.one);
    });

    test('rejects fractions, other text and other types', () {
      for (final Object raw in <Object>[
        1.5,
        double.nan,
        double.infinity,
        '1.5',
        '1e3',
        '0x1F',
        'abc',
        '',
        true,
        <dynamic>[1],
      ]) {
        expect(as<BigInt>(raw), isNull, reason: '$raw');
      }
    });

    test('works nullable and in lists', () {
      expect(as<BigInt?>('3'), BigInt.from(3));
      expect(as<List<BigInt>>(<dynamic>[1, '2']), [BigInt.one, BigInt.two]);
      expect(
        () => UrdumeValue<List<BigInt>>(<dynamic>[1, 'x']).required,
        throwsA(
          isA<UrdumeException>().having(
            (e) => e.toString(),
            'text',
            'UrdumeException at [1]: expected BigInt, got String `x`',
          ),
        ),
      );
    });
  });

  group('Uri', () {
    test('accepts absolute and relative strings (trimmed)', () {
      expect(
        as<Uri>('https://dart.dev/x?y=1'),
        Uri.parse('https://dart.dev/x?y=1'),
      );
      expect(as<Uri>('path/to/file'), Uri.parse('path/to/file'));
      expect(as<Uri>(' https://dart.dev '), Uri.parse('https://dart.dev'));
    });

    test('rejects empty, blank and malformed strings and non-strings', () {
      expect(as<Uri>(''), isNull);
      expect(as<Uri>('  \n'), isNull);
      expect(as<Uri>('::not valid uri::'), isNull);
      expect(as<Uri>('http://[::1'), isNull);
      expect(as<Uri>(42), isNull);
    });
  });

  group('Map', () {
    test(
      'Map<String, dynamic> and Map<String, Object?> copy String-keyed maps',
      () {
        final Map<dynamic, dynamic> loose = <dynamic, dynamic>{
          'k': 1,
          'n': null,
        };
        expect(as<Map<String, dynamic>>(loose), {'k': 1, 'n': null});
        expect(as<Map<String, Object?>>(loose), {'k': 1, 'n': null});
        expect(as<Map<String, dynamic>>(<dynamic, dynamic>{}), isEmpty);
      },
    );

    test('typed maps pass through without copying', () {
      final Map<String, dynamic> typed = <String, dynamic>{'k': 1};
      expect(as<Map<String, dynamic>>(typed), same(typed));
    });

    test('rejects non-String keys and non-maps', () {
      expect(as<Map<String, dynamic>>(<dynamic, dynamic>{1: 'a'}), isNull);
      expect(
        as<Map<String, Object?>>(<dynamic, dynamic>{'a': 1, 2: 'b'}),
        isNull,
      );
      expect(as<Map<String, dynamic>>(<dynamic>[]), isNull);
      expect(as<Map<String, dynamic>>('{}'), isNull);
    });
  });

  group('List<E>', () {
    test('converts every item, all-or-nothing', () {
      expect(as<List<int>>(<dynamic>[1, '2', 3]), [1, 2, 3]);
      expect(as<List<int>>(<dynamic>[1, 3.9]), isNull);
      expect(as<List<String>>(<dynamic>['a', 1]), ['a', '1']);
      expect(as<List<bool>>(<dynamic>['true', 0]), [true, false]);
      expect(as<List<double>>(<dynamic>[]), isEmpty);
      expect(as<List<int>>(<dynamic>[1, 'x']), isNull);
      expect(as<List<int>>(<dynamic>[1, null]), isNull);
      expect(as<List<int>>('1,2'), isNull);
      expect(as<List<int>>(<String, dynamic>{}), isNull);
    });

    test('any iterable converts, not only lists', () {
      expect(as<List<int>>(<Object?>{1, '2', 3}), [1, 2, 3]);
      expect(as<List<int>>(<int>[1, 2].map((i) => '${i * 2}')), [2, 4]);
      expect(as<List<String>>(const <Object?>{}), isEmpty);
      expect(as<List<int>>(<Object?>{1, 'x'}), isNull);
      expect(as<List<int>>(<Object?>{1, null}), isNull);
      expect(
        () => UrdumeValue<List<int>>(<Object?>{1, 'x'}).required,
        throwsA(
          isA<UrdumeException>()
              .having((e) => e.path, 'path', '[1]')
              .having(
                (e) => e.message,
                'message',
                'expected int, got String `x`',
              ),
        ),
      );
    });

    test('nullable list types work too', () {
      expect(as<List<int>?>(<dynamic>['1']), [1]);
      expect(UrdumeValue<List<int>?>(null).required, isNull);
    });

    test('already typed lists pass through', () {
      final List<int> ids = <int>[1, 2];
      expect(as<List<int>>(ids), same(ids));
    });

    test('nested lists are read too, or with items for leniency', () {
      expect(
        as<List<List<int>>>(<dynamic>[
          <dynamic>[1],
        ]),
        [
          [1],
        ],
      );
      expect(
        UrdumeValue<dynamic>(<dynamic>[
          <dynamic>[1, '2'],
          <dynamic>['x'],
        ]).items<List<int>>((row) => row.to<List<int>>().orNull).orNull,
        [
          [1, 2],
        ],
      );
    });
  });

  group('pass-through and untyped reads', () {
    test('values that already are T are returned unchanged', () {
      final Object marker = Object();
      expect(as<Object>(marker), same(marker));
      expect(as<dynamic>('hi'), 'hi');
      expect(as<List<dynamic>>(<dynamic>[1, 'a']), [1, 'a']);
    });

    test(
      'non-finite doubles pass through only for types without a converter',
      () {
        expect(as<Object>(double.nan), isNaN);
        expect(as<dynamic>(double.infinity), double.infinity);
        expect(as<double>(double.infinity), isNull);
      },
    );

    test('null is always missing', () {
      expect(as<int>(null), isNull);
      expect(as<Object>(null), isNull);
      expect(as<dynamic>(null), isNull);
    });

    test('types without a converter only accept instances of themselves', () {
      expect(as<Duration>(1000), isNull);
      expect(
        as<Duration>(const Duration(seconds: 1)),
        const Duration(seconds: 1),
      );
    });
  });
}
