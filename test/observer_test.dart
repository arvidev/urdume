import 'package:test/test.dart';
import 'package:urdume/urdume.dart';

final class User {
  const User(this.name);

  factory User.fromJson(Map<String, dynamic> json) =>
      User(json.get<String>('name').required);

  final String name;
}

void main() {
  late List<UrdumeFailure> failures;

  setUp(() {
    Urdume.reset();
    Urdume.registerModel(User.fromJson);
    failures = <UrdumeFailure>[];
    Urdume.onFailure = failures.add;
  });

  tearDown(Urdume.reset);

  final Map<String, dynamic> data = {
    'age': 'abc',
    'ok': 7,
    'nil': null,
    'ids': [1, 'x', null],
    'scores': {'a': 1, 'b': 'x'},
    'owner': {'age': 3},
    'users': [
      {'name': 'Ana'},
      {'age': 3},
    ],
  };

  group('what is reported', () {
    test('every terminal reports a present but invalid value', () {
      data.get<int>('age').orNull;
      data.get<int>('age').or(0);
      data.get<int>('age').orElse(() => 1);
      expect(
        () => data.get<int>('age').optional,
        throwsA(isA<UrdumeException>()),
      );
      expect(
        () => data.get<int>('age').required,
        throwsA(isA<UrdumeException>()),
      );
      expect(failures.map((f) => f.operation), [
        UrdumeOperation.orNull,
        UrdumeOperation.or,
        UrdumeOperation.orElse,
        UrdumeOperation.optional,
        UrdumeOperation.required,
      ]);
    });

    test('valid values are never reported', () {
      data.get<int>('ok').orNull;
      data.get<int>('ok').or(0);
      data.get<int>('ok').orElse(() => 0);
      data.get<int>('ok').optional;
      data.get<int>('ok').required;
      data.get('ids').at<int>(0).required;
      expect(failures, isEmpty);
    });

    test('missing values are only reported by required', () {
      data.get<int>('nope').orNull;
      data.get<int>('nope').or(0);
      data.get<int>('nope').orElse(() => 0);
      data.get<int>('nope').optional;
      data.get<int>('nil').optional;
      data.get<int?>('nil').required;
      expect(failures, isEmpty);
      expect(
        () => data.get<int>('nil').required,
        throwsA(isA<UrdumeException>()),
      );
      expect(failures.single.operation, UrdumeOperation.required);
      expect(failures.single.error.message, 'is null, expected int');
    });

    test('values from a failed source are reported, even when missing', () {
      'oops'.decode.get<String>('name').orNull;
      data.get<int>('ok').where((n) => n > 10).or(0);
      expect(failures, hasLength(2));
      expect(failures.first.error.message, startsWith('invalid JSON'));
      expect(failures.first.path, 'name');
      expect(failures.last.error.message, 'failed validation');
    });

    test('items reports every skipped item', () {
      expect(data.get('ids').items<int>().required, [1]);
      expect(failures.map((f) => f.operation), [
        UrdumeOperation.items,
        UrdumeOperation.items,
      ]);
      expect(failures.map((f) => f.path), ['ids[1]', 'ids[2]']);
      expect(failures.map((f) => f.key), [1, 2]);
      expect(failures.first.error.message, 'expected int, got String `x`');
      expect(failures.last.error.message, 'is null, expected int');
    });

    test('entries reports every skipped value', () {
      expect(data.get('scores').entries<int>().required, {'a': 1});
      expect(failures.single.operation, UrdumeOperation.entries);
      expect(failures.single.path, 'scores.b');
      expect(failures.single.key, 'b');
    });

    test('readers that skip say why', () {
      data.get('users').items((u) => u.get<String>('name').required);
      data.get('ids').items<int>((i) => null);
      data
          .get('scores')
          .entries<int>((_) => throw const FormatException('nope'));
      data.get('scores').mapOf<String, int>((v) => v.raw as int);
      expect(failures.skip(6).map((f) => f.error.message), [
        startsWith('skipped, the reader threw '),
      ]);
      expect(
        failures.take(6).map((f) => '${f.error.path}: ${f.error.message}'),
        [
          'users[1].name: is missing, expected String '
              '(no key "name" in users[1], which has "age")',
          'ids[0]: skipped, the reader returned null',
          'ids[1]: skipped, the reader returned null',
          'ids[2]: skipped, the reader returned null',
          'scores.a: skipped, the reader threw FormatException: nope',
          'scores.b: skipped, the reader threw FormatException: nope',
        ],
      );
    });
  });

  group('what a failure carries', () {
    test('operation, path, key, raw, type, error and fallback', () {
      data.get<int>('age').or(42);
      final UrdumeFailure failure = failures.single;
      expect(failure.operation, UrdumeOperation.or);
      expect(failure.path, 'age');
      expect(failure.key, 'age');
      expect(failure.raw, 'abc');
      expect(failure.type, int);
      expect(failure.error.path, 'age');
      expect(failure.error.message, 'expected int, got String `abc`');
      expect(failure.fallback, 42);
      expect(failure.willThrow, isFalse);
    });

    test('orElse reports the computed fallback', () {
      data.get<int>('age').orElse(() => 9);
      expect(failures.single.fallback, 9);
    });

    test('required reports the exact exception it throws', () {
      UrdumeException? thrown;
      try {
        data.get<User>('owner').required;
      } on UrdumeException catch (e) {
        thrown = e;
      }
      expect(failures.single.error, same(thrown));
      expect(failures.single.willThrow, isTrue);
      expect(failures.single.path, 'owner');
      expect(failures.single.error.path, 'owner.name');
      expect(failures.single.type, User);
    });

    test('keys are Strings for get, ints for at and null at the root', () {
      data.get('ids').at<int>(1).orNull;
      UrdumeValue<int>('x').orNull;
      expect(failures.map((f) => f.key), [1, null]);
      expect(failures.last.path, isEmpty);
    });

    test('toString is ready for logs', () {
      data.get('ids').at<int>(1).orNull;
      UrdumeValue<int>('x').orNull;
      expect(
        failures.first.toString(),
        'UrdumeFailure(orNull) at ids[1]: expected int, got String `x`',
      );
      expect(
        failures.last.toString(),
        startsWith('UrdumeFailure(orNull) at <root>:'),
      );
    });

    test('can be built by hand, to test your own listener', () {
      const UrdumeFailure failure = UrdumeFailure(
        operation: UrdumeOperation.required,
        path: 'a',
        key: 'a',
        raw: null,
        type: int,
        error: UrdumeException('a', 'is missing or null, expected int'),
      );
      expect(failure.willThrow, isTrue);
      expect(failure.fallback, isNull);
    });
  });

  group('noise control', () {
    test(
      'a broken model is reported once by the outer read, with the full path',
      () {
        data.get<User>('owner').orNull;
        data.get<List<User>>('users').orNull;
        data.get('users').items<User>().required;
        expect(failures.map((f) => '${f.operation.name} ${f.error.path}'), [
          'orNull owner.name',
          'orNull users[1].name',
          'items users[1].name',
        ]);
      },
    );

    test('reads inside the listener are not reported', () {
      int calls = 0;
      Urdume.onFailure = (failure) {
        calls++;
        data.get<int>('age').orNull;
      };
      data.get<int>('age').orNull;
      expect(calls, 1);
    });

    test('each terminal call reports once', () {
      final UrdumeValue<int> age = data.get<int>('age');
      age.orNull;
      age.orNull;
      expect(failures, hasLength(2));
    });

    test('getAny tries candidates without reporting them', () {
      expect(data.getAny<int>(['nope', 'nil', 'ok']).required, 7);
      expect(failures, isEmpty);
    });

    test('parse and where on invalid values report only at the terminal', () {
      final UrdumeValue<int> doubled = data
          .get<int>('age')
          .parse((n) => n * 2)
          .where((n) => n > 0);
      expect(failures, isEmpty);
      doubled.orNull;
      expect(failures.single.error.message, 'expected int, got String `abc`');
    });
  });

  group('listener lifecycle', () {
    test('no listener means no reports and no extra work', () {
      Urdume.onFailure = null;
      data.get<int>('age').orNull;
      data.get('ids').items<int>().orNull;
      expect(failures, isEmpty);
    });

    test('an exception thrown by the listener propagates', () {
      Urdume.onFailure = (_) => throw StateError('listener bug');
      expect(() => data.get<int>('age').orNull, throwsStateError);
      expect(data.get<int>('ok').orNull, 7, reason: 'still usable afterwards');
    });

    test('reset clears the listener', () {
      Urdume.reset();
      expect(Urdume.onFailure, isNull);
    });
  });

  group('sources', () {
    test('failures carry the source of their payload', () {
      final UrdumeValue<dynamic> root = UrdumeValue<dynamic>(<String, dynamic>{
        'age': 'x',
        'ids': [1, 'y'],
      }, source: 'GET /me');
      root.get<int>('age').orNull;
      root.get('ids').items<int>();
      expect(failures.map((f) => f.source), ['GET /me', 'GET /me']);
      expect(failures.map((f) => f.error.source), ['GET /me', 'GET /me']);
      expect(
        failures.first.toString(),
        'UrdumeFailure(orNull) [GET /me] at age: expected int, got String `x`',
      );
    });

    test('without a source, there is none', () {
      data.get<int>('age').orNull;
      expect(failures.single.source, isNull);
      expect(failures.single.error.source, isNull);
    });
  });
}
