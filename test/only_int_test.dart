import 'package:test/test.dart';
import 'package:urdume/urdume.dart';

void main() {
  setUp(Urdume.reset);
  tearDown(Urdume.reset);

  final Map<String, dynamic> data = {
    'whole': 4,
    'wholeDouble': 4.0,
    'text': '4',
    'fraction': 4.9,
    'negative': -2.5,
    'word': 'four',
    'nothing': null,
  };

  test('get<int> truncates, as before', () {
    expect(data.get<int>('fraction').required, 4);
    expect(data.get<int>('negative').required, -2);
  });

  test('onlyInt keeps whole numbers, wherever they come from', () {
    expect(data.get<int>('whole').onlyInt.required, 4);
    expect(data.get<int>('wholeDouble').onlyInt.required, 4);
    expect(data.get<int>('text').onlyInt.required, 4);
  });

  test('onlyInt rejects numbers with a fractional part', () {
    expect(data.get<int>('fraction').onlyInt.orNull, isNull);
    expect(data.get<int>('negative').onlyInt.or(0), 0);
    expect(
      () => data.get<int>('fraction').onlyInt.required,
      throwsA(
        isA<UrdumeException>()
            .having((e) => e.path, 'path', 'fraction')
            .having(
              (e) => e.message,
              'message',
              'expected int, got double `4.9` (has a fractional part)',
            ),
      ),
    );
  });

  test('onlyInt leaves missing and invalid values as they were', () {
    expect(data.get<int>('nope').onlyInt.optional, isNull);
    expect(data.get<int>('nothing').onlyInt.orNull, isNull);
    expect(
      () => data.get<int>('word').onlyInt.required,
      throwsA(
        isA<UrdumeException>().having(
          (e) => e.message,
          'message',
          'expected int, got String `four`',
        ),
      ),
    );
    expect(
      () => 'oops'.decode.get<int>('n').onlyInt.required,
      throwsA(
        isA<UrdumeException>().having(
          (e) => e.message,
          'message',
          startsWith('invalid JSON'),
        ),
      ),
    );
    expect(UrdumeValue<int>(double.nan).onlyInt.orNull, isNull);
  });

  test('onlyInt failures are reported like any other', () {
    final List<UrdumeFailure> failures = <UrdumeFailure>[];
    Urdume.onFailure = failures.add;
    expect(data.get<int>('fraction').onlyInt.or(-1), -1);
    expect(failures.single.operation, UrdumeOperation.or);
    expect(failures.single.raw, 4.9);
    expect(failures.single.fallback, -1);
  });
}
