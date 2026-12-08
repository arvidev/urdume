// ignore_for_file: deprecated_member_use_from_same_package
import 'package:test/test.dart';
import 'package:urdume/urdume.dart';

/// On the web a whole double such as `4.0` is an `int`.
const bool isWeb = identical(0, 0.0);

void main() {
  setUp(Urdume.reset);
  tearDown(Urdume.reset);

  final Map<String, dynamic> data = {
    'whole': 4,
    'wholeDouble': 4.0,
    'text': '4',
    'textDecimal': '4.0',
    'fraction': 4.9,
    'negative': -2.5,
    'half': 4.5,
    'huge': 1e300,
    'word': 'four',
    'nothing': null,
  };

  test('get<int> reads ints and integer strings, never a double', () {
    expect(data.get<int>('whole').required, 4);
    expect(data.get<int>('text').required, 4);
    expect(data.get<int>('textDecimal').orNull, isNull);
    expect(data.get<int>('fraction').orNull, isNull);
    expect(data.get<int>('negative').orNull, isNull);
    // On the web, 4.0 is an int: the platform can't tell them apart.
    expect(data.get<int>('wholeDouble').orNull, isWeb ? 4 : isNull);
    expect(
      <String, dynamic>{
        'ids': [1, 2.5],
      }.get('ids').items<int>().required,
      [1],
    );
  });

  test('a double read as int says how to convert it', () {
    expect(
      () => data.get<int>('fraction').required,
      throwsA(
        isA<UrdumeException>()
            .having((e) => e.path, 'path', 'fraction')
            .having(
              (e) => e.message,
              'message',
              'expected int, got double `4.9` (use truncated or rounded)',
            ),
      ),
    );
  });

  test('truncated drops the fractional part', () {
    expect(data.get<double>('fraction').truncated.required, 4);
    expect(data.get<double>('negative').truncated.required, -2);
    expect(data.get<num>('whole').truncated.required, 4);
    expect(data.get<double>('text').truncated.required, 4);
    expect(data.get<double?>('nothing').truncated.orNull, isNull);
    expect(data.get<double>('nope').truncated.optional, isNull);
  });

  test('rounded goes to the nearest int, halves away from zero', () {
    expect(data.get<double>('fraction').rounded.required, 5);
    expect(data.get<double>('half').rounded.required, 5);
    expect(data.get<double>('negative').rounded.required, -3);
    expect(data.get<num>('whole').rounded.required, 4);
  });

  test('truncated and rounded fail outside the 64-bit range', () {
    expect(data.get<double>('huge').truncated.orNull, isNull);
    expect(
      () => data.get<double>('huge').rounded.required,
      throwsA(
        isA<UrdumeException>().having(
          (e) => e.message,
          'message',
          'expected int, got ${isWeb ? 'int' : 'double'} `1e+300` '
              '(outside the 64-bit range)',
        ),
      ),
    );
  });

  test('truncated keeps the reason of a value that did not convert', () {
    expect(
      () => data.get<double>('word').truncated.required,
      throwsA(
        isA<UrdumeException>().having(
          (e) => e.message,
          'message',
          'expected double, got String `four`',
        ),
      ),
    );
    expect(
      () => 'oops'.decode.get<double>('n').truncated.required,
      throwsA(
        isA<UrdumeException>().having(
          (e) => e.message,
          'message',
          startsWith('invalid JSON'),
        ),
      ),
    );
  });

  test('a truncated value that fails is reported like any other', () {
    final List<UrdumeFailure> failures = <UrdumeFailure>[];
    Urdume.onFailure = failures.add;
    expect(data.get<double>('huge').truncated.or(-1), -1);
    expect(failures.single.operation, UrdumeOperation.or);
    expect(failures.single.raw, 1e300);
    expect(failures.single.fallback, -1);
  });

  test('onlyInt has no effect any more', () {
    expect(data.get<int>('whole').onlyInt.required, 4);
    expect(data.get<int>('fraction').onlyInt.orNull, isNull);
    expect(data.get<int>('nope').onlyInt.optional, isNull);
  });
}
