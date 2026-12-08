import 'dart:math';

import 'package:test/test.dart';
import 'package:urdume/urdume.dart';

/// Converts [raw] to a [DateTime] through a root value.
DateTime? date(Object? raw) => UrdumeValue<DateTime>(raw).orNull;

String two(int n) => n.toString().padLeft(2, '0');

/// Whether every field of the ISO 8601 [text] is in range, read with the
/// pattern of [DateTime.parse]. Out of range, `DateTime.parse` rolls over.
bool inRange(String text) {
  final RegExpMatch? m = RegExp(
    r'^([+-]?\d{4,6})-?(\d\d)-?(\d\d)'
    r'(?:[ T](\d\d)(?::?(\d\d)(?::?(\d\d)(?:[.,](\d+))?)?)?'
    r'( ?[zZ]| ?([-+])(\d\d)(?::?(\d\d))?)?)?$',
  ).firstMatch(text);
  if (m == null) return false;
  int field(int group) => int.parse(m[group] ?? '0');
  final int month = field(2);
  final int day = field(3);
  return month >= 1 &&
      month <= 12 &&
      day >= 1 &&
      // The calendar repeats every 400 years.
      DateTime.utc(2000 + field(1) % 400, month, day).day == day &&
      field(4) <= 23 &&
      field(5) <= 59 &&
      field(6) <= 59 &&
      field(10) <= 23 &&
      field(11) <= 59;
}

/// The usual shapes of ISO 8601 and of HTTP dates are read without the
/// regular expressions behind `DateTime.tryParse`. These tests pin the fast
/// readers to the slow ones: same result for every string.
void main() {
  setUp(Urdume.reset);
  tearDown(Urdume.reset);

  group('ISO 8601', () {
    test('the usual shapes read like DateTime.parse', () {
      for (final String text in <String>[
        '2026-11-27',
        '2026-11-27T10:00:00',
        '2026-11-27 10:00:00',
        '2026-11-27T10:00:00Z',
        '2026-11-27T10:00:00z',
        '2026-11-27T10:00:00 Z',
        '2026-11-27T10:00:00.1',
        '2026-11-27T10:00:00.123',
        '2026-11-27T10:00:00.123456',
        '2026-11-27T10:00:00.123456789',
        '2026-11-27T10:00:00,5Z',
        '2026-11-27T10:00:00.999999Z',
        '2026-11-27T10:00:00+02:00',
        '2026-11-27T10:00:00-03:00',
        '2026-11-27T10:00:00+0530',
        '2026-11-27T10:00:00-08',
        '2026-11-27T10:00:00 +02:00',
        '2026-11-27T10:00:00.250-03:00',
        '2026-11-27T00:30:00+02:00',
        '2026-12-31T23:59:59-14:00',
        '0001-01-01T00:00:00Z',
        '0000-01-01',
        '9999-12-31T23:59:59.999999Z',
        '1969-12-31T23:59:59.999999Z',
        '1970-01-01T00:00:00Z',
      ]) {
        expect(date(text), DateTime.parse(text), reason: text);
      }
    });

    test('keeps the instant, the zone and the microseconds', () {
      final DateTime utc = date('2026-11-27T10:00:00.123456Z')!;
      expect(utc.isUtc, isTrue);
      expect(utc, DateTime.utc(2026, 11, 27, 10, 0, 0, 123, 456));

      final DateTime offset = date('2026-11-27T10:00:00+02:00')!;
      expect(offset.isUtc, isTrue);
      expect(offset, DateTime.utc(2026, 11, 27, 8));

      final DateTime local = date('2026-11-27T10:00:00.5')!;
      expect(local.isUtc, isFalse);
      expect(local, DateTime(2026, 11, 27, 10, 0, 0, 500));

      final DateTime day = date('2026-11-27')!;
      expect(day.isUtc, isFalse);
      expect(day, DateTime(2026, 11, 27));
    });

    test('a field out of range is invalid, never rolled over', () {
      for (final String text in <String>[
        '2026-02-29',
        '2026-02-30',
        '2026-04-31',
        '1900-02-29',
        '2026-13-01',
        '2026-00-10',
        '2026-01-00',
        '2026-01-32',
        '0000-00-00',
        '2026-11-27T24:00:00Z',
        '2026-11-27T10:60:00Z',
        '2026-11-27T10:00:60Z',
        '2026-11-27T10:00:00+24:00',
        '2026-11-27T10:00:00-00:60',
        '2026-11-27T99:99:99.999999+99:99',
        '2026-13-45T25:61:61Z',
        // Shapes read through DateTime.tryParse.
        '20260231',
        '12345678',
        '2026-02-31T10:00',
        '20261127T250000Z',
        '2026-11-27T10:61',
        '+002026-02-30T00:00:00Z',
        '2026-11-27T10:00+2400',
        '2026-11-27T10:00-0060',
      ]) {
        expect(date(text), isNull, reason: text);
      }
    });

    test('the last day of each month and leap days are valid', () {
      for (final String text in <String>[
        '2024-02-29',
        '2000-02-29',
        '0000-02-29',
        '1900-02-28',
        '2026-04-30',
        '2026-12-31T23:59:59+23:59',
        '2026-01-31T00:00:00-23:59',
        '20240229',
        '2024-02-29T23:59',
      ]) {
        expect(date(text), DateTime.parse(text), reason: text);
      }
    });

    test('other valid shapes still read, through DateTime.parse', () {
      for (final String text in <String>[
        '20261127',
        '20261127T100000Z',
        '2026-11-27T10',
        '2026-11-27T10:00',
        '2026-11-27T10:00Z',
        '2026-11-27T1000',
        '+002026-11-27T10:00:00Z',
        '-0001-11-27',
        '12026-11-27T10:00:00Z',
        '202611-27',
      ]) {
        expect(date(text), isNotNull, reason: text);
        expect(date(text), DateTime.parse(text), reason: text);
      }
    });

    test('rejects what DateTime.parse rejects', () {
      for (final String text in <String>[
        '',
        '2026',
        '2026-11',
        '2026-11-2',
        '2026-1-27',
        '2026/11/27',
        '2026-11-27T',
        '2026-11-27X10:00:00',
        '2026-11-27T10:00:0',
        '2026-11-27T10:00:00.',
        '2026-11-27T10:00:00.Z',
        '2026-11-27T10:00:00.12a',
        '2026-11-27T10:00:00Zz',
        '2026-11-27T10:00:00  Z',
        '2026-11-27T10:00:00+',
        '2026-11-27T10:00:00+2',
        '2026-11-27T10:00:00+02:',
        '2026-11-27T10:00:00+02:0',
        '2026-11-27T10:00:00+02:000',
        '2026-11-27T10:00:00*02:00',
        '2026-11-27T1x:00:00',
        '2026-1x-27',
        '２０２６-11-27',
        '2026-11-27T10:00:00٠',
      ]) {
        expect(DateTime.tryParse(text), isNull, reason: text);
        expect(date(text), isNull, reason: text);
      }
    });

    test('agrees with DateTime.tryParse on generated strings', () {
      final Random random = Random(20261127);
      const String noise = '0123456789-:., TZz+x';
      int digits(int count) => random.nextInt(pow(10, count).toInt());
      String pad(int value, int width) => value.toString().padLeft(width, '0');

      String generate() {
        final StringBuffer text = StringBuffer()
          ..write(pad(digits(4), 4))
          ..write('-')
          ..write(pad(random.nextInt(14), 2))
          ..write('-')
          ..write(pad(random.nextInt(33), 2));
        if (random.nextInt(6) > 0) {
          text
            ..write(random.nextBool() ? 'T' : ' ')
            ..write(pad(random.nextInt(26), 2))
            ..write(':')
            ..write(pad(random.nextInt(62), 2))
            ..write(':')
            ..write(pad(random.nextInt(62), 2));
          if (random.nextBool()) {
            text
              ..write(random.nextInt(8) == 0 ? ',' : '.')
              ..write(pad(digits(1 + random.nextInt(9)), 1));
          }
          switch (random.nextInt(6)) {
            case 0:
              text.write('Z');
            case 1:
              text.write(random.nextBool() ? ' Z' : 'z');
            case 2:
              text.write(
                '${random.nextBool() ? '+' : '-'}'
                '${pad(random.nextInt(15), 2)}:${pad(random.nextInt(60), 2)}',
              );
            case 3:
              text.write(
                '${random.nextBool() ? ' +' : '-'}'
                '${pad(random.nextInt(15), 2)}${pad(random.nextInt(60), 2)}',
              );
            case 4:
              text.write('+${pad(random.nextInt(15), 2)}');
          }
        }
        return text.toString();
      }

      /// [text] with one character changed, removed or added.
      String damage(String text) {
        final int at = random.nextInt(text.length);
        final String char = noise[random.nextInt(noise.length)];
        return switch (random.nextInt(3)) {
          0 => text.replaceRange(at, at + 1, char),
          1 => text.replaceRange(at, at + 1, ''),
          _ => text.replaceRange(at, at, char),
        };
      }

      int valid = 0;
      int invalid = 0;
      for (int i = 0; i < 20000; i++) {
        String text = generate();
        // Half of them damaged once or twice, to walk every rejection.
        for (int hits = random.nextInt(4) - 1; hits > 0; hits--) {
          text = damage(text);
        }
        final DateTime? expected = inRange(text.trim())
            ? DateTime.tryParse(text.trim())
            : null;
        expected == null ? invalid++ : valid++;
        final DateTime? actual = date(text);
        expect(actual, expected, reason: '"$text"');
        expect(actual?.isUtc, expected?.isUtc, reason: '"$text"');
      }
      // Both outcomes are well represented.
      expect(valid, greaterThan(5000));
      expect(invalid, greaterThan(2000));
    });
  });

  group('HTTP dates', () {
    test('the standard format reads as UTC', () {
      expect(
        date('Sun, 06 Nov 1994 08:49:37 GMT'),
        DateTime.utc(1994, 11, 6, 8, 49, 37),
      );
      expect(
        date('  wed, 21 OCT 2015 07:28:00 GMT\n'),
        DateTime.utc(2015, 10, 21, 7, 28),
      );
      expect(date('Sun, 06 Nov 1994 08:49:37 GMT')!.isUtc, isTrue);
      for (int month = 1; month <= 12; month++) {
        const List<String> names = <String>[
          'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
          'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
        ];
        expect(
          date('Mon, 15 ${names[month - 1]} 2026 12:00:00 GMT'),
          DateTime.utc(2026, month, 15, 12),
        );
      }
    });

    test('the weekday is not checked against the date', () {
      expect(
        date('Mon, 06 Nov 1994 08:49:37 GMT'),
        DateTime.utc(1994, 11, 6, 8, 49, 37),
      );
    });

    test('rejects fields out of range and anything that is not a name', () {
      for (final String text in <String>[
        'Sun, 31 Feb 1994 08:49:37 GMT',
        'Sun, 00 Nov 1994 08:49:37 GMT',
        'Sun, 32 Nov 1994 08:49:37 GMT',
        'Sun, 06 Nov 1994 24:00:00 GMT',
        'Sun, 06 Nov 1994 08:60:00 GMT',
        'Sun, 06 Nov 1994 08:49:60 GMT',
        'Sun, 06 Foo 1994 08:49:37 GMT',
        'Sun, 06 N0v 1994 08:49:37 GMT',
        'Sun, 0x Nov 1994 08:49:37 GMT',
        'Sun, 06 Nov 19x4 08:49:37 GMT',
        'Sun, 06 Nov 1994 0x:49:37 GMT',
        'S1n, 06 Nov 1994 08:49:37 GMT',
        'Sun, 06 Nov 1994 08:49:37 GMX',
        // Letters outside ASCII are not month names, whatever their bits.
        'Sun, 06 lšr 1994 08:49:37 GMT',
        'Sun, 06 Ūan 1994 08:49:37 GMT',
        'Sun, 06 JaŮ 1994 08:49:37 GMT',
        'œun, 06 Nov 1994 08:49:37 GMT',
      ]) {
        expect(date(text), isNull, reason: text);
      }
    });

    test('agrees with the other spellings of the same date', () {
      // "GMT" takes the fast reader; "UTC" and "+0000" mean the same and
      // take the general one. Every field is random, valid or not.
      final Random random = Random(19941106);
      const List<String> months = <String>[
        'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', //
        'Oct', 'Nov', 'Dec', 'jan', 'DEC', 'mAy', 'Foo', 'J4n', 'Ma_',
      ];
      const List<String> weekdays = <String>[
        'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun', 'sun', 'XYZ', //
        'S_n', '1on',
      ];
      int valid = 0;
      int invalid = 0;
      for (int i = 0; i < 20000; i++) {
        final String head =
            '${weekdays[random.nextInt(weekdays.length)]}, '
            '${two(random.nextInt(34))} '
            '${months[random.nextInt(months.length)]} '
            '${1000 + random.nextInt(9000)} '
            '${two(random.nextInt(26))}:${two(random.nextInt(63))}:'
            '${two(random.nextInt(63))}';
        final DateTime? fast = date('$head GMT');
        expect(fast, date('$head UTC'), reason: head);
        expect(fast, date('$head +0000'), reason: head);
        fast == null ? invalid++ : valid++;
      }
      expect(valid, greaterThan(5000));
      expect(invalid, greaterThan(5000));
    });
  });

  group('num', () {
    test('strings read like num.tryParse, decimal only', () {
      for (final String text in <String>[
        '4', '-4', '4.5', '-4.5', '.5', '5.', '4.5e3', '1e3', '0x1F', //
        '4.5.6', '.', 'four', '4,5', 'NaN', 'Infinity', '-Infinity', '1.0',
      ]) {
        // Decimal only: no hexadecimal.
        final num? parsed =
            int.tryParse(text, radix: 10) ?? double.tryParse(text);
        expect(
          UrdumeValue<num>(text).orNull,
          parsed != null && parsed.isFinite ? parsed : null,
          reason: text,
        );
      }
      expect(UrdumeValue<num>('4').orNull, isA<int>());
      expect(UrdumeValue<num>('4.0').orNull, isA<double>());
    });
  });

  group('epoch numbers', () {
    test('a double is milliseconds on every platform, to the microsecond', () {
      expect(
        UrdumeValue<DateTime>(1795773600000.0).required,
        DateTime.utc(2026, 11, 27, 10),
      );
      expect(
        UrdumeValue<DateTime>(1795773600000.5).required,
        DateTime.fromMicrosecondsSinceEpoch(1795773600000500, isUtc: true),
      );
    });

    test('fromSeconds reads the number as seconds', () {
      final Map<String, dynamic> data = {
        'exp': 1795773600,
        'precise': 1795773600.25,
        'text': '2026-11-27T10:00:00Z',
        'huge': 8.7e12,
        'nothing': null,
      };
      expect(
        data.get<DateTime>('exp').fromSeconds.required,
        DateTime.utc(2026, 11, 27, 10),
      );
      expect(data.get<DateTime>('exp').fromSeconds.required.isUtc, isTrue);
      expect(
        data.get<DateTime>('precise').fromSeconds.required,
        DateTime.fromMicrosecondsSinceEpoch(1795773600250000, isUtc: true),
      );
      expect(
        data.get<DateTime>('text').fromSeconds.required,
        DateTime.utc(2026, 11, 27, 10),
      );
      expect(data.get<DateTime?>('nothing').fromSeconds.required, isNull);
      expect(data.get<DateTime>('nope').fromSeconds.optional, isNull);
      expect(
        () => data.get<DateTime>('huge').fromSeconds.required,
        throwsA(
          isA<UrdumeException>().having(
            (e) => e.message,
            'message',
            'expected DateTime, got double `8700000000000.0` '
                '(not a valid epoch in seconds)',
          ),
        ),
        skip: identical(0, 0.0) ? 'the web prints 8700000000000' : null,
      );
    });

    test('a whole double is exact, however far in time', () {
      expect(
        UrdumeValue<DateTime>(253402300799999.0).required,
        DateTime.fromMillisecondsSinceEpoch(253402300799999, isUtc: true),
      );
      expect(
        UrdumeValue<DateTime>(8639999999999.0).fromSeconds.required,
        DateTime.fromMillisecondsSinceEpoch(8639999999999000, isUtc: true),
      );
    });

    test('a fraction is kept, however far in time', () {
      final DateTime ms = UrdumeValue<DateTime>(253402300799999.5).required;
      final DateTime seconds = UrdumeValue<DateTime>(
        253402300799.25,
      ).fromSeconds.required;
      expect(seconds, DateTime.utc(9999, 12, 31, 23, 59, 59, 250));
      // Where DateTime has no microseconds, both sides lose them alike.
      expect(ms, DateTime.utc(9999, 12, 31, 23, 59, 59, 999, 500));
    });

    group('fromSeconds after where or parse', () {
      final Map<String, dynamic> data = {
        'exp': 1795773600,
        'text': '2026-11-27T10:00:00Z',
        'nothing': null,
      };
      final DateTime time = DateTime.utc(2026, 11, 27, 10);

      test('is invalid for a number', () {
        final Matcher misplaced = throwsA(
          isA<UrdumeException>()
              .having((e) => e.path, 'path', 'exp')
              .having(
                (e) => e.message,
                'message',
                'fromSeconds must come right after get, before where or parse',
              ),
        );
        expect(
          () =>
              data.get<DateTime>('exp').where((_) => true).fromSeconds.required,
          misplaced,
        );
        expect(
          () => data
              .get<DateTime?>('exp')
              .where((_) => true)
              .fromSeconds
              .required,
          misplaced,
        );
        expect(
          () => data
              .get<int>('exp')
              .parse<DateTime>((_) => DateTime.utc(2000))
              .fromSeconds
              .required,
          misplaced,
        );
        expect(
          () => data
              .get<DateTime>('exp')
              .where((_) => false)
              .fromSeconds
              .required,
          throwsA(
            isA<UrdumeException>().having(
              (e) => e.message,
              'message',
              'failed validation',
            ),
          ),
        );
      });

      test('is fine right after get, and for text, null or missing', () {
        expect(
          data.get<DateTime>('exp').fromSeconds.where((_) => true).required,
          time,
        );
        expect(
          data.get<DateTime>('exp').fromSeconds.fromSeconds.required,
          time,
        );
        expect(
          data
              .get<DateTime>('exp')
              .fromSeconds
              .where((_) => true)
              .fromSeconds
              .required,
          time,
        );
        expect(
          data
              .get<int>('exp')
              .parse<DateTime>((_) => DateTime.utc(2000))
              .to<DateTime>()
              .fromSeconds
              .required,
          time,
        );
        expect(
          data.get<DateTime>('text').where((_) => true).fromSeconds.required,
          time,
        );
        expect(
          data
              .get<DateTime?>('nothing')
              .where((_) => true)
              .fromSeconds
              .required,
          isNull,
        );
        expect(
          data.get<DateTime>('nothing').where((_) => true).fromSeconds.orNull,
          isNull,
        );
        expect(
          data.get<DateTime>('nope').where((_) => true).fromSeconds.optional,
          isNull,
        );
      });
    });
  });

  test('HTTP dates accept their zone in any letter case', () {
    final DateTime want = DateTime.utc(1994, 11, 6, 8, 49, 37);
    for (final String text in <String>[
      'Sun, 06 Nov 1994 08:49:37 gmt',
      'Sun, 06 Nov 1994 08:49:37 Gmt',
      'Sun, 06 Nov 1994 08:49:37 utc',
      'Sun, 06 Nov 1994 08:49:37 ut',
      'Sun, 06 Nov 1994 08:49:37 z',
    ]) {
      expect(date(text), want, reason: text);
    }
  });
}
