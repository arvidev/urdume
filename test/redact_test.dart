import 'package:test/test.dart';
import 'package:urdume/urdume.dart';

final class Money {
  const Money(this.cents);
  final int cents;
}

/// The message of the exception `read` throws.
String messageOf(Object? Function() read) {
  try {
    read();
  } on UrdumeException catch (e) {
    return e.message;
  }
  fail('expected an UrdumeException');
}

void main() {
  setUp(Urdume.reset);
  tearDown(Urdume.reset);

  final Map<String, dynamic> data = {
    'email': 'jane@example.com',
    'age': 'forty',
    'price': 4.9,
    'tags': 'not a list',
    'user': {'email': 'jane@example.com', 'phone': '555-0100'},
    'solo': {'email': 'jane@example.com'},
  };

  test('is off by default, and reset turns it off again', () {
    expect(Urdume.redactValues, isFalse);
    Urdume.redactValues = true;
    Urdume.reset();
    expect(Urdume.redactValues, isFalse);
  });

  group('when off, messages quote the values', () {
    test('of invalid values and the keys around missing ones', () {
      expect(
        messageOf(() => data.get<int>('age').required),
        'expected int, got String `forty`',
      );
      expect(
        messageOf(() => data.get('user').get<int>('name').required),
        'is missing, expected int '
        '(no key "name" in user, which has "email", "phone")',
      );
    });
  });

  group('when on, messages keep types, paths and counts, not values', () {
    setUp(() => Urdume.redactValues = true);

    test('invalid values', () {
      expect(
        messageOf(() => data.get<int>('age').required),
        'expected int, got String (value hidden)',
      );
      expect(
        messageOf(() => data.get<int>('email').optional),
        isNot(contains('jane')),
      );
      expect(
        messageOf(() => data.get('tags').items<int>().required),
        'expected a JSON array, got String (value hidden)',
      );
      expect(
        messageOf(() => data.get<int>('price').onlyInt.required),
        'expected int, got double (value hidden) (has a fractional part)',
      );
      expect(
        messageOf(() => UrdumeValue<double>(double.nan).required),
        'expected double, got double (value hidden) (not a finite number)',
      );
    });

    test('the keys around a missing value', () {
      expect(
        messageOf(() => data.get('user').get<int>('name').required),
        'is missing, expected int (no key "name" in user, which has 2 keys)',
      );
      expect(
        messageOf(() => data.get('solo').get<int>('name').required),
        'is missing, expected int (no key "name" in solo, which has 1 key)',
      );
    });

    test('what a converter or a reader threw', () {
      Urdume.register<Money>(
        (raw) => throw FormatException('bad money: $raw'),
        name: 'Money',
      );
      expect(
        messageOf(() => data.get<Money>('email').required),
        'expected Money, got String (value hidden), threw ${const FormatException().runtimeType}',
      );
      final List<UrdumeFailure> failures = <UrdumeFailure>[];
      Urdume.onFailure = failures.add;
      data
          .get('user')
          .entries<String>((v) => throw FormatException('bad ${v.raw}'));
      expect(failures.map((f) => f.error.message), [
        'skipped, the reader threw ${const FormatException().runtimeType}',
        'skipped, the reader threw ${const FormatException().runtimeType}',
      ]);
    });

    test('the source of invalid JSON', () {
      // The reason comes from the platform, and JavaScript engines quote the
      // source in it (V8: `"jane@example.com" is not valid JSON`).
      for (final String body in <String>[
        'jane@example.com',
        '{"email": jane@example.com}',
        '{"email": "jane@example.com", }',
        '',
      ]) {
        final UrdumeValue<dynamic> root = body.decode;
        for (final String message in <String>[
          messageOf(() => root.required),
          messageOf(() => root.get<String>('email').optional),
        ]) {
          expect(
            message,
            matches(RegExp(r'^invalid JSON( \(offset \d+\))?$')),
            reason: body,
          );
        }
      }
    });

    test('the observer still gets the raw value', () {
      final List<UrdumeFailure> failures = <UrdumeFailure>[];
      Urdume.onFailure = failures.add;
      data.get<int>('email').orNull;
      expect(failures.single.raw, 'jane@example.com');
      expect(failures.single.error.message, isNot(contains('jane')));
    });
  });
}
