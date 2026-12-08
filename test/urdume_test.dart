import 'package:test/test.dart';
import 'package:urdume/urdume.dart';

enum Status { active, blocked }

enum Priority {
  low('P3'),
  high('P1');

  const Priority(this.code);

  final String code;
}

final class User {
  const User(this.name, this.age);

  factory User.fromJson(Map<String, dynamic> data) =>
      User(data.get<String>('name').required, data.get<int>('age').or(0));

  final String name;
  final int age;
}

extension type const Cents(int value) {}

final class Money {
  const Money(this.cents);

  final int cents;
}

void main() {
  setUp(() {
    Urdume.reset();
    Urdume.registerModel(User.fromJson);
    Urdume.registerEnum(Status.values);
    Urdume.register<Money>((raw) => raw is int ? Money(raw) : null);
  });

  tearDown(Urdume.reset);

  final Map<String, dynamic> data = {
    'int': 42,
    'dbl': 3.7,
    'inf': double.infinity,
    'negInf': double.negativeInfinity,
    'nan': double.nan,
    'sInf': 'Infinity',
    'sNegInf': '-Infinity',
    'sNan': 'NaN',
    'snum': '12',
    'snumSpaced': ' 42 ',
    'sdbl': '3.5',
    'sdblSpaced': ' 3.5 ',
    'sbad': 'abc',
    'str': 'hi',
    'bool': true,
    'sbool': 'TRUE',
    'sboolFalse': 'False',
    'sboolTrimTrue': '  true  ',
    'sboolTrimFalse': '  false  ',
    'sboolYes': 'yes',
    'one': 1,
    'zero': 0,
    'two': 2,
    'date': '2026-11-27T10:00:00Z',
    'badDate': 'not-a-date',
    'uri': 'https://dart.dev/guides',
    'badUri': '::not valid uri::',
    'null': null,
    'status': 'blocked',
    'price': 1999,
    'ids': [1, '2', 'x', 3],
    'emptyList': <dynamic>[],
    'scores': <dynamic, dynamic>{'ana': 10, 'bia': '20', 'bad': 'x', 99: 1},
    'emptyMap': <String, dynamic>{},
    'user': {
      'name': 'Ana',
      'age': 30,
      'tags': ['a', 'b'],
      'addresses': [
        {'zip': '01000-000'},
        {'city': 'Rio'},
      ],
    },
    'users': [
      {'name': 'Ana', 'age': 30},
      {'name': 'Bia'},
    ],
    'brokenOwner': {'age': 3},
    'brokenUsers': [
      {'name': 'Ana'},
      {'age': 3},
    ],
    'dyn': <dynamic, dynamic>{'k': 1},
    'nonStringKeyMap': <dynamic, dynamic>{1: 'a'},
  };

  group('reading', () {
    test('orNull / or / orElse / required', () {
      expect(data.get<int>('int').orNull, 42);
      expect(data.get<int>('missing').orNull, isNull);
      expect(data.get<int>('missing').or(7), 7);
      expect(data.get<int>('int').required, 42);
      expect(
        () => data.get<int>('missing').required,
        throwsA(isA<UrdumeException>()),
      );

      bool called = false;
      expect(
        data.get<int>('int').orElse(() {
          called = true;
          return 99;
        }),
        42,
      );
      expect(called, isFalse);

      expect(
        data.get<int>('missing').orElse(() {
          called = true;
          return 99;
        }),
        99,
      );
      expect(called, isTrue);
    });

    test('raw and path getters', () {
      final UrdumeValue<int> age = data.get('user').get<int>('age');
      expect(age.raw, 30);
      expect(age.path, 'user.age');

      final UrdumeValue<String> zip = data
          .get('user')
          .get('addresses')
          .at(0)
          .get<String>('zip');
      expect(zip.raw, '01000-000');
      expect(zip.path, 'user.addresses[0].zip');
    });

    test('lenient conversions for int, double, num (finite only)', () {
      expect(data.get<int>('snum').orNull, 12);
      expect(data.get<int>('snumSpaced').orNull, 42);
      expect(data.get<int>('sdbl').orNull, isNull);
      expect(data.get<int>('dbl').orNull, isNull);
      expect(data.get<double>('dbl').truncated.orNull, 3);
      expect(data.get<int>('inf').orNull, isNull);
      expect(data.get<int>('negInf').orNull, isNull);
      expect(data.get<int>('nan').orNull, isNull);
      expect(data.get<int>('sbad').orNull, isNull);

      expect(data.get<double>('int').orNull, 42.0);
      expect(data.get<double>('sdbl').orNull, 3.5);
      expect(data.get<double>('sdblSpaced').orNull, 3.5);
      expect(data.get<double>('sbad').orNull, isNull);
      expect(data.get<double>('inf').orNull, isNull);
      expect(data.get<double>('negInf').orNull, isNull);
      expect(data.get<double>('nan').orNull, isNull);
      expect(data.get<double>('sInf').orNull, isNull);
      expect(data.get<double>('sNegInf').orNull, isNull);
      expect(data.get<double>('sNan').orNull, isNull);

      expect(data.get<num>('int').orNull, 42);
      expect(data.get<num>('dbl').orNull, 3.7);
      expect(data.get<num>('snum').orNull, 12);
      expect(data.get<num>('sdblSpaced').orNull, 3.5);
      expect(data.get<num>('sbad').orNull, isNull);
      expect(data.get<num>('inf').orNull, isNull);
      expect(data.get<num>('nan').orNull, isNull);
      expect(data.get<num>('sInf').orNull, isNull);
      expect(data.get<num>('sNan').orNull, isNull);
    });

    test('lenient conversions for bool, String, DateTime, Uri, Map', () {
      expect(data.get<bool>('bool').orNull, isTrue);
      expect(data.get<bool>('sbool').orNull, isTrue);
      expect(data.get<bool>('sboolFalse').orNull, isFalse);
      expect(data.get<bool>('sboolTrimTrue').orNull, isTrue);
      expect(data.get<bool>('sboolTrimFalse').orNull, isFalse);
      expect(data.get<bool>('one').orNull, isTrue);
      expect(data.get<bool>('zero').orNull, isFalse);
      expect(data.get<bool>('two').orNull, isNull);
      expect(data.get<bool>('sboolYes').orNull, isNull);

      expect(data.get<String>('int').orNull, '42');
      expect(data.get<String>('dbl').orNull, '3.7');
      expect(data.get<String>('bool').orNull, isNull);

      expect(data.get<DateTime>('date').orNull, DateTime.utc(2026, 11, 27, 10));
      expect(data.get<DateTime>('badDate').orNull, isNull);
      expect(
        UrdumeValue<DateTime>(1795773600000).required,
        DateTime.utc(2026, 11, 27, 10),
      );
      expect(UrdumeValue<DateTime>(1795773600000).required.isUtc, isTrue);
      expect(
        UrdumeValue<DateTime>(0).required,
        DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      );
      expect(
        UrdumeValue<DateTime>(-1000).required,
        DateTime.fromMillisecondsSinceEpoch(-1000, isUtc: true),
      );
      expect(UrdumeValue<DateTime>(100000000000000000).orNull, isNull);

      expect(data.get<Uri>('uri').orNull, Uri.parse('https://dart.dev/guides'));
      expect(data.get<Uri>('badUri').orNull, isNull);
      expect(data.get<Uri>('int').orNull, isNull);

      expect(data.get<Map<String, dynamic>>('dyn').orNull, {'k': 1});
      expect(data.get<Map<String, Object?>>('dyn').orNull, {'k': 1});
      expect(data.get<Map<String, dynamic>>('nonStringKeyMap').orNull, isNull);
      expect(data.get<Map<String, Object?>>('nonStringKeyMap').orNull, isNull);
    });

    test('nullable type parameter', () {
      expect(data.get<int?>('snum').orNull, 12);
      expect(data.get<int?>('null').required, isNull);
    });

    test('root UrdumeValue with primitive, list, and null', () {
      expect(data.get('str').orNull, 'hi');
      expect(UrdumeValue<int>(5).required, 5);
      expect(UrdumeValue<dynamic>([10, 20]).at<int>(1).required, 20);
      expect(UrdumeValue<dynamic>([10, 20]).path, isEmpty);
      expect(
        () => UrdumeValue<int>(null).required,
        throwsA(
          isA<UrdumeException>()
              .having((e) => e.path, 'path', isEmpty)
              .having((e) => e.toString(), 'toString', contains('<root>')),
        ),
      );
    });
  });

  group('String.decode', () {
    test('decodes valid JSON objects, lists, and primitives', () {
      expect(
        '{"foo": "bar", "n": "42"}'.decode.get<String>('foo').orNull,
        'bar',
      );
      expect('{"foo": "bar", "n": "42"}'.decode.get<int>('n').required, 42);
      expect('[10, 20, 30]'.decode.at<int>(1).required, 20);
      expect('42'.decode.to<int>().required, 42);
      expect('null'.decode.optional, isNull);
    });

    test(
      'handles invalid JSON safely without throwing until required/optional',
      () {
        const String broken = '{not valid json';
        expect(broken.decode.orNull, isNull);
        expect(broken.decode.get<String>('foo').orNull, isNull);
        expect(
          () => broken.decode.required,
          throwsA(
            isA<UrdumeException>()
                .having((e) => e.path, 'path', isEmpty)
                .having((e) => e.message, 'message', contains('invalid JSON')),
          ),
        );
        expect(
          () => broken.decode.optional,
          throwsA(
            isA<UrdumeException>().having(
              (e) => e.message,
              'message',
              contains('invalid JSON'),
            ),
          ),
        );
      },
    );
  });

  group('optional', () {
    test('null when missing, value when valid', () {
      expect(data.get<int>('missing').optional, isNull);
      expect(data.get<int>('null').optional, isNull);
      expect(data.get<int>('snum').optional, 12);
      expect(data.get('nope').get<String>('deep').optional, isNull);
    });

    test('throws when present but invalid', () {
      expect(
        () => data.get<int>('sbad').optional,
        throwsA(
          isA<UrdumeException>().having(
            (e) => e.message,
            'message',
            contains('got String `abc`'),
          ),
        ),
      );
      expect(
        () => data.get<int>('int').where((v) => v > 100).optional,
        throwsA(
          isA<UrdumeException>().having(
            (e) => e.message,
            'message',
            contains('validation'),
          ),
        ),
      );
      expect(
        () => data.get<String>('str').parse<int>(int.parse).optional,
        throwsA(
          isA<UrdumeException>().having(
            (e) => e.message,
            'message',
            contains('parsed'),
          ),
        ),
      );
    });

    test('nullable T still throws on invalid', () {
      expect(
        () => data.get<int?>('sbad').optional,
        throwsA(isA<UrdumeException>()),
      );
    });
  });

  group('navigating', () {
    test('nested get and at', () {
      expect(data.get('user').get<String>('name').orNull, 'Ana');
      expect(
        data.get('user').get('addresses').at(0).get<String>('zip').orNull,
        '01000-000',
      );
      expect(
        data.get('user').get('addresses').at(9).get<String>('zip').orNull,
        isNull,
      );
      expect(data.get('user').get('addresses').at(-1).orNull, isNull);
      expect(data.get('str').at<String>(0).orNull, isNull);
      expect(data.get('str').get<String>('nope').orNull, isNull);
    });

    test('getAny picks first valid key and preserves error context', () {
      final Map<String, dynamic> payload = {
        'firstName': 'Ana',
        'bad_age': 'abc',
        'age': '30',
        'only_bad': 'nope',
      };

      expect(payload.getAny<String>(['first_name', 'firstName']).orNull, 'Ana');
      expect(
        payload.getAny<String>(['first_name', 'firstName']).path,
        'firstName',
      );
      expect(payload.getAny<int>(['missing', 'age']).required, 30);
      expect(
        () => payload.getAny<int>(['bad_age', 'age']).required,
        throwsA(
          isA<UrdumeException>().having((e) => e.path, 'path', 'bad_age'),
        ),
      );
      expect(
        () => payload.getAny<int>(['only_bad', 'missing']).optional,
        throwsA(
          isA<UrdumeException>()
              .having((e) => e.path, 'path', 'only_bad')
              .having(
                (e) => e.message,
                'message',
                contains('got String `nope`'),
              ),
        ),
      );
      expect(payload.getAny<int>(['missing1', 'missing2']).optional, isNull);
      expect(
        () => payload.getAny<int>(['missing1', 'missing2']).required,
        throwsA(
          isA<UrdumeException>().having((e) => e.path, 'path', 'missing1'),
        ),
      );
      expect(payload.getAny<int>(const []).orNull, isNull);
      expect(
        data.get('user').getAny<String>(['full_name', 'name']).required,
        'Ana',
      );
    });

    test('errors carry the path', () {
      expect(
        () =>
            data.get('user').get('addresses').at(1).get<String>('zip').required,
        throwsA(
          isA<UrdumeException>()
              .having((e) => e.path, 'path', 'user.addresses[1].zip')
              .having((e) => e.message, 'message', contains('missing')),
        ),
      );
      expect(
        () => data.get<int>('sbad').required,
        throwsA(
          isA<UrdumeException>().having(
            (e) => e.message,
            'message',
            contains('got String `abc`'),
          ),
        ),
      );
    });

    test('hint when no converter is registered', () {
      expect(
        () => data.get<Duration>('int').required,
        throwsA(
          isA<UrdumeException>().having(
            (e) => e.message,
            'message',
            contains('Urdume.register'),
          ),
        ),
      );
    });
  });

  group('transforming', () {
    test('parse catches Exception and TypeError but propagates Error', () {
      expect(data.get<int>('price').parse((c) => c / 100).orNull, 19.99);
      expect(data.get<int>('missing').parse((c) => c / 100).orNull, isNull);
      expect(
        data
            .get<String>('str')
            .parse<int>((_) => throw const FormatException('boom'))
            .orNull,
        isNull,
      );
      expect(
        data.get<String>('str').parse<int>((s) => (s as dynamic) as int).orNull,
        isNull,
      );
      expect(
        () =>
            data.get<String>('str').parse<int>((_) => throw StateError('bug')),
        throwsStateError,
      );
      expect(
        () => data
            .get<String>('str')
            .parse<int>((_) => throw const FormatException('boom'))
            .required,
        throwsA(
          isA<UrdumeException>().having(
            (e) => e.message,
            'message',
            'could not be parsed into int, threw FormatException: boom',
          ),
        ),
      );
      Urdume.redactValues = true;
      expect(
        () => data
            .get<String>('str')
            .parse<int>((_) => throw const FormatException('boom'))
            .required,
        throwsA(
          isA<UrdumeException>().having(
            (e) => e.message,
            'message',
            allOf(
              startsWith('could not be parsed into int, threw '),
              isNot(contains('boom')),
            ),
          ),
        ),
      );
      expect(
        () => data.get<String>('str').parse<int>((_) => null).required,
        throwsA(
          isA<UrdumeException>().having(
            (e) => e.message,
            'message',
            contains('parsed'),
          ),
        ),
      );
    });

    test('where catches Exception and TypeError but propagates Error', () {
      expect(data.get<int>('int').where((v) => v > 0).orNull, 42);
      expect(data.get<int>('int').where((v) => v > 100).or(-1), -1);
      expect(
        data
            .get<int>('int')
            .where((_) => throw const FormatException('boom'))
            .orNull,
        isNull,
      );
      expect(
        data.get<int>('int').where((v) => (v as dynamic) as bool).orNull,
        isNull,
      );
      expect(
        () => data.get<int>('int').where((_) => throw StateError('bug')),
        throwsStateError,
      );
    });

    test('where says the reason it was given', () {
      expect(
        () => data
            .get<int>('int')
            .where((v) => v > 100, reason: 'must be over 100')
            .required,
        throwsA(
          isA<UrdumeException>().having(
            (e) => e.message,
            'message',
            'failed validation: must be over 100',
          ),
        ),
      );
      expect(
        () => data.get<int>('int').where((v) => v > 100).required,
        throwsA(
          isA<UrdumeException>().having(
            (e) => e.message,
            'message',
            'failed validation',
          ),
        ),
      );
    });

    test('chaining parse and where preserves failure reason', () {
      expect(
        () => data
            .get<int>('price')
            .parse((c) => c / 100)
            .where((v) => v > 100)
            .required,
        throwsA(
          isA<UrdumeException>().having(
            (e) => e.message,
            'message',
            contains('validation'),
          ),
        ),
      );
      expect(
        () => data
            .get<int>('price')
            .where((v) => v > 0)
            .parse<int>((_) => null)
            .required,
        throwsA(
          isA<UrdumeException>().having(
            (e) => e.message,
            'message',
            contains('parsed'),
          ),
        ),
      );
    });

    test('to re-reads the raw value', () {
      expect(data.get('snum').to<int>().orNull, 12);
    });
  });

  group('lists and maps', () {
    test('get<List<E>> is all-or-nothing', () {
      expect(data.get<List<String>>('user.tags').orNull, isNull);
      expect(data.get('user').get<List<String>>('tags').orNull, ['a', 'b']);
      expect(data.get<List<int>>('ids').orNull, isNull);
      expect(data.get<List<int>>('emptyList').orNull, isEmpty);
    });

    test('items skips what fails', () {
      expect(data.get('ids').items<int>().orNull, [1, 2, 3]);
      expect(data.get('emptyList').items<int>().orNull, isEmpty);
      expect(
        data.get('users').items((u) => u.get<String>('name').required).orNull,
        ['Ana', 'Bia'],
      );
      expect(data.get('str').items<int>().orNull, isNull);
    });

    test('entries reads Map<String, V> and skips invalid entries', () {
      expect(data.get('scores').entries<int>().orNull, {'ana': 10, 'bia': 20});
      expect(data.get('emptyMap').entries<int>().orNull, isEmpty);
      expect(data.get('str').entries<int>().orNull, isNull);
      expect(
        data
            .get('scores')
            .entries((v) => v.to<int>().parse((n) => n * 2).orNull)
            .orNull,
        {'ana': 20, 'bia': 40},
      );
    });
  });

  group('registered types', () {
    test('model, list of models, enum, custom', () {
      expect(data.get<User>('user').required.name, 'Ana');
      expect(data.get<List<User>>('users').required.map((u) => u.age), [30, 0]);
      expect(data.get<List<User>>('brokenUsers').orNull, isNull);
      expect(data.get('brokenUsers').items<User>().required.length, 1);
      expect(data.get<Status>('status').orNull, Status.blocked);
      expect(data.get<Status>('str').orNull, isNull);
      expect(data.get<Money>('price').required.cents, 1999);
    });

    test(
      'registerEnum supports caseSensitive: false and custom by selector',
      () {
        Urdume.registerEnum(Status.values, caseSensitive: false, replace: true);
        expect(UrdumeValue<Status>('BLOCKED').orNull, Status.blocked);
        expect(UrdumeValue<Status>('Active').orNull, Status.active);

        Urdume.registerEnum(Priority.values, by: (p) => p.code);
        expect(UrdumeValue<Priority>('P1').orNull, Priority.high);
        expect(UrdumeValue<Priority>('p1').orNull, isNull);

        Urdume.registerEnum(
          Priority.values,
          by: (p) => p.code,
          caseSensitive: false,
          replace: true,
        );
        expect(UrdumeValue<Priority>('p1').orNull, Priority.high);
      },
    );

    test('required on a broken model points at the nested field', () {
      expect(
        () => data.get<User>('brokenOwner').required,
        throwsA(
          isA<UrdumeException>()
              .having((e) => e.path, 'path', 'brokenOwner.name')
              .having(
                (e) => e.message,
                'message',
                startsWith('is missing, expected String (no key "name"'),
              ),
        ),
      );
      expect(data.get<User>('brokenOwner').orNull, isNull);
    });

    test('refuses to silently replace a converter unless replace: true', () {
      expect(() => Urdume.register<Cents>((raw) => null), throwsStateError);
      expect(() => Urdume.registerModel(User.fromJson), throwsStateError);
      expect(data.get<int>('dbl').orNull, isNull);
      expect(data.get<int>('price').parse(Cents.new).required.value, 1999);

      Urdume.register<Money>(
        (raw) => raw is int ? Money(raw * 100) : null,
        replace: true,
      );
      expect(data.get<Money>('price').required.cents, 199900);
    });

    test('canConvert, unregister, and reset', () {
      expect(Urdume.canConvert<int>(), isTrue);
      expect(Urdume.canConvert<Money>(), isTrue);
      expect(Urdume.canConvert<Money?>(), isTrue);
      expect(Urdume.canConvert<List<Money>>(), isTrue);
      expect(Urdume.canConvert<Duration>(), isFalse);

      expect(Urdume.unregister<Money>(), isTrue);
      expect(Urdume.unregister<Money>(), isFalse);
      expect(Urdume.canConvert<Money>(), isFalse);
      expect(Urdume.canConvert<Money?>(), isFalse);
      expect(Urdume.canConvert<List<Money>>(), isFalse);

      Urdume.reset();
      expect(Urdume.canConvert<User>(), isFalse);
      expect(Urdume.canConvert<Status>(), isFalse);
      expect(Urdume.canConvert<int>(), isTrue);
    });
  });
}
