import 'dart:collection';

import 'package:test/test.dart';
import 'package:urdume/urdume.dart';

enum Role { admin, member }

final class User {
  const User(this.name, this.role);

  factory User.fromJson(Map<String, dynamic> data) => User(
    data.get<String>('name').required,
    data.get<Role>('role').or(Role.member),
  );

  final String name;
  final Role role;
}

final class Team {
  const Team(this.owner, this.members);

  factory Team.fromJson(Map<String, dynamic> data) => Team(
    data.get<User>('owner').required,
    data.get<List<User>>('members').required,
  );

  final User owner;
  final List<User> members;
}

final class Money {
  const Money(this.cents);

  final int cents;
}

/// Matches an [UrdumeException] with [path] and a message containing
/// [message].
Matcher fails(String path, Object message) => throwsA(
  isA<UrdumeException>()
      .having((e) => e.path, 'path', path)
      .having(
        (e) => e.message,
        'message',
        message is String ? contains(message) : message,
      ),
);

void main() {
  setUp(() {
    Urdume.reset();
    Urdume.registerEnum(Role.values, name: 'Role');
    Urdume.registerModel(User.fromJson, name: 'User');
    Urdume.registerModel(Team.fromJson, name: 'Team');
  });

  tearDown(Urdume.reset);

  group('UrdumeException', () {
    test('toString shows the path, or <root> when empty', () {
      expect(
        const UrdumeException('a.b[0]', 'oops').toString(),
        'UrdumeException at a.b[0]: oops',
      );
      expect(
        const UrdumeException('', 'oops').toString(),
        'UrdumeException at <root>: oops',
      );
    });

    test('is an Exception, so attempt-style code can catch it', () {
      expect(const UrdumeException('', ''), isA<Exception>());
    });
  });

  group('messages', () {
    test('missing values name the expected type', () {
      expect(
        () => <String, dynamic>{}.get<int>('age').required,
        fails(
          'age',
          'is missing, expected int (no key "age" in the object, '
              'which is empty)',
        ),
      );
      expect(
        () => <String, dynamic>{'age': null}.get<int>('age').required,
        fails('age', 'is null, expected int'),
      );
    });

    test('invalid values show the runtime type and the raw value', () {
      expect(
        () => <String, dynamic>{'age': 'abc'}.get<int>('age').required,
        fails('age', 'expected int, got String `abc`'),
      );
      expect(
        () => <String, dynamic>{'on': 2}.get<bool>('on').required,
        fails('on', 'expected bool, got int `2`'),
      );
    });

    test('non-finite numbers are called out', () {
      expect(
        () => UrdumeValue<double>(double.nan).required,
        fails('', 'expected double, got double `NaN` (not a finite number)'),
      );
      expect(
        () => UrdumeValue<int>(double.infinity).required,
        fails('', 'not a finite number'),
      );
    });

    test('type names stay right across many different types', () {
      // Names are remembered, up to a limit; going past it must not mix
      // them up.
      final List<String> messages = <String>[];
      void fail<T>(int depth) {
        if (depth > 0) return fail<List<T>>(depth - 1);
        try {
          UrdumeValue<T>('x').required;
        } on UrdumeException catch (e) {
          messages.add(e.message);
        }
      }

      for (int round = 0; round < 2; round++) {
        for (int depth = 1; depth <= 70; depth++) {
          fail<int>(depth);
        }
      }
      expect(messages, hasLength(140));
      for (int i = 0; i < messages.length; i++) {
        final int depth = i % 70 + 1;
        final String name = '${'List<' * depth}int${'>' * depth}';
        // Nested lists are built from List<int>, at any depth.
        expect(messages[i], 'expected $name, got String `x`');
      }
      expect(
        () => UrdumeValue<int>('x').required,
        fails('', 'expected int, got String `x`'),
      );
    });

    test('long raw values are shortened', () {
      final String long = 'x' * 500;
      expect(
        () => UrdumeValue<int>(long).required,
        throwsA(
          isA<UrdumeException>().having(
            (e) => e.message,
            'message',
            allOf(contains('…'), hasLength(lessThan(100))),
          ),
        ),
      );
    });

    test('a map or list that throws while it is shown hides its value', () {
      expect(
        () => <String, dynamic>{'m': _ThrowingMap()}.get<int>('m').required,
        fails('m', 'expected int, got Map (value hidden)'),
      );
      expect(
        () => <String, dynamic>{'l': _ThrowingList()}.get<int>('l').required,
        fails('l', 'expected int, got List (value hidden)'),
      );
      // Its own toString is not called: the preview shows its entries.
      expect(
        () => <String, dynamic>{'m': _Unprintable()}.get<int>('m').required,
        fails('m', 'expected int, got Map `{a: 1}`'),
      );
    });

    test('a deeply nested list does not overflow the stack', () {
      Object deep = 1;
      for (int i = 0; i < 20000; i++) {
        deep = <Object>[deep];
      }
      final Map<String, dynamic> data = {'a': deep};
      final String preview = 'expected int, got List `${'[' * 59}…`';
      expect(() => data.get<int>('a').required, fails('a', preview));
      expect(
        () => data
            .get('a')
            .parse<int>((v) => UrdumeValue<int>(v).required)
            .required,
        fails('a', preview),
      );
      expect(
        () => data.get('a').where((v) {
          UrdumeValue<int>(v).required;
          return true;
        }).required,
        fails('a', 'failed validation'),
      );
    });

    test('unknown types get a hint to register them', () {
      expect(
        () => <String, dynamic>{'d': 1}.get<Duration>('d').required,
        fails(
          'd',
          'no converter registered for $Duration; see Urdume.register',
        ),
      );
      expect(
        () => <String, dynamic>{
          'd': 1,
        }.get<int>('d').where((_) => false).required,
        fails('d', isNot(contains('Urdume.register'))),
      );
    });

    test('converters that throw explain what they threw', () {
      Urdume.register<Money>(
        (raw) => throw const FormatException('bad money'),
        name: 'Money',
      );
      expect(
        () => UrdumeValue<Money>(5).required,
        fails(
          '',
          'expected Money, got int `5`, threw FormatException: bad money',
        ),
      );
      expect(UrdumeValue<Money>(5).orNull, isNull);
    });

    test('converters that throw an Error fail loudly, right away', () {
      Urdume.register<Money>((raw) => throw StateError('bug'));
      expect(() => UrdumeValue<Money>(5), throwsStateError);
    });

    test(
      'a TypeError, as from a cast in fromJson, makes the value invalid',
      () {
        Urdume.registerModel<Money>(
          (json) => Money(json['cents'] as int),
          name: 'Money',
        );
        final Map<String, dynamic> data = {
          'price': {'cents': 'x'},
          'prices': [
            {'cents': 1},
            {'cents': 'x'},
          ],
        };
        expect(data.get<Money>('price').orNull, isNull);
        expect(data.get<Money>('price').or(const Money(0)).cents, 0);
        expect(
          () => data.get<Money>('price').required,
          fails('price', 'expected Money, got Map `{cents: x}`, threw '),
        );
        expect(data.get('prices').items<Money>().required, hasLength(1));
        expect(
          () => data.get<List<Money>>('prices').required,
          fails('prices[1]', 'expected Money, got Map `{cents: x}`, threw '),
        );
        Urdume.redactValues = true;
        expect(
          () => data.get<Money>('price').required,
          fails(
            'price',
            allOf(contains('(value hidden), threw '), isNot(contains("'x'"))),
          ),
        );
      },
    );

    test('names given at registration are used in messages', () {
      Urdume.register<Money>((raw) => null, name: 'Cash');
      Urdume.registerModel<User>(User.fromJson, name: 'Person', replace: true);
      Urdume.registerEnum(Role.values, name: 'Kind', replace: true);
      final Map<String, dynamic> data = {'n': 5, 'l': 'x'};
      expect(
        () => data.get<Money>('n').required,
        fails('n', 'expected Cash, got int `5`'),
      );
      expect(
        () => data.get<User>('n').required,
        fails('n', 'expected Person, got int `5`'),
      );
      expect(
        () => data.get<List<Role?>?>('n').required,
        fails('n', 'expected List<Kind?>?, got int `5`'),
      );
      expect(
        () => data.get<Map<String, List<User>?>>('l').required,
        fails('l', 'expected Map<String, List<Person>?>, got String `x`'),
      );
      expect(
        () => data.get<Map<String, List<User>?>>('missing').required,
        fails('missing', 'is missing, expected Map<String, List<Person>?>'),
      );
    });

    test('built-in types and JSON values have the same names everywhere', () {
      final Map<String, dynamic> data = {
        'm': {'a': 1},
        'l': [1],
        'd': 1.5,
        'b': true,
      };
      expect(
        () => data.get<int>('m').required,
        fails('m', 'expected int, got Map `{a: 1}`'),
      );
      expect(
        () => data.get<DateTime>('l').required,
        fails('l', 'expected DateTime, got List `[1]`'),
      );
      expect(
        () => data.get<Map<String, List<int>?>>('b').required,
        fails('b', 'expected Map<String, List<int>?>, got bool `true`'),
      );
      expect(
        () => data.get<Uri>('d').required,
        fails('d', 'expected Uri, got double `1.5`'),
      );
      expect(
        () => data.get<Map<String, dynamic>>('l').required,
        fails('l', 'expected Map<String, dynamic>, got List `[1]`'),
      );
    });
  });

  group('nested causes', () {
    test('a broken model points at its own broken field', () {
      final Map<String, dynamic> data = {
        'owner': {'role': 'admin'},
      };
      expect(
        () => data.get<User>('owner').required,
        fails(
          'owner.name',
          'is missing, expected String (no key "name" in the object, '
              'which has "role")',
        ),
      );
      expect(
        () => data.get<User>('owner').optional,
        fails('owner.name', 'missing'),
      );
    });

    test('models inside models keep the full path', () {
      final Map<String, dynamic> data = {
        'team': {
          'owner': {'name': 'Ana'},
          'members': [
            {'name': 'Bia'},
            {'name': 42.5},
            {'role': 'admin'},
          ],
        },
      };
      expect(
        () => data.get<Team>('team').required,
        fails('team.members[2].name', 'is missing, expected String'),
      );
    });

    test('all-or-nothing lists point at the first broken item', () {
      final Map<String, dynamic> data = {
        'ids': [1, '2', 'x', 'y'],
        'holes': [1, null],
        'roles': ['admin', 'root'],
        'users': [
          {'name': 'Ana'},
          'Bia',
        ],
      };
      expect(
        () => data.get<List<int>>('ids').required,
        fails('ids[2]', 'expected int, got String `x`'),
      );
      expect(
        () => data.get<List<int>>('holes').required,
        fails('holes[1]', 'is null, expected int'),
      );
      expect(
        () => data.get<List<Role>>('roles').required,
        fails('roles[1]', 'expected Role, got String `root`'),
      );
      expect(
        () => data.get<List<User>>('users').required,
        fails('users[1]', 'expected User, got String `Bia`'),
      );
      expect(
        () => data.get<List<int>?>('ids').optional,
        fails('ids[2]', 'expected int'),
      );
    });

    test('a list that is not a list says so', () {
      expect(
        () => <String, dynamic>{'ids': 'nope'}.get<List<int>>('ids').required,
        fails('ids', 'expected List<int>, got String `nope`'),
      );
    });

    test('a model that is not an object says so', () {
      expect(
        () => <String, dynamic>{'owner': 'Ana'}.get<User>('owner').required,
        fails('owner', 'expected User, got String `Ana`'),
      );
      expect(
        () => <String, dynamic>{
          'owner': <dynamic, dynamic>{1: 'x'},
        }.get<User>('owner').required,
        fails('owner', 'expected User'),
      );
    });

    test('nested causes are only computed on failure', () {
      int calls = 0;
      Urdume.register<Money>((raw) {
        calls++;
        return raw is int ? Money(raw) : null;
      });
      expect(UrdumeValue<Money>(5).required.cents, 5);
      expect(calls, 1);
      expect(UrdumeValue<Money>('x').orNull, isNull);
      expect(calls, 2);
      expect(
        () => UrdumeValue<Money>('x').required,
        throwsA(isA<UrdumeException>()),
      );
      expect(calls, 3, reason: 'the explanation reuses the failed read');
    });

    test('a failed conversion is explained without converting again', () {
      int calls = 0;
      Urdume.registerModel<Money>((json) {
        calls++;
        return Money(json.get<int>('cents').required);
      }, name: 'Money');
      final Map<String, dynamic> data = {
        'one': {'cents': 'x'},
        'list': [
          {'cents': 1},
          {'cents': 'x'},
        ],
        'map': {
          'a': {'cents': 'x'},
        },
      };
      expect(
        () => data.get<Money>('one').required,
        fails('one.cents', 'expected int, got String `x`'),
      );
      expect(calls, 1);
      calls = 0;
      expect(
        () => data.get<List<Money>>('list').required,
        fails('list[1].cents', 'expected int, got String `x`'),
      );
      expect(calls, 2);
      calls = 0;
      expect(
        () => data.get<Map<String, Money>>('map').required,
        fails('map.a.cents', 'expected int, got String `x`'),
      );
      expect(calls, 1);
      calls = 0;
      expect(
        () => data.get<List<List<Money>>>('list').required,
        fails('list[0]', 'expected List<Money>, got Map'),
      );
    });

    test('a later failure does not change the explanation', () {
      Urdume.register<Money>(
        (raw) => throw FormatException('bad $raw'),
        name: 'Money',
      );
      final UrdumeValue<Money> first = UrdumeValue<Money>(1);
      final UrdumeValue<List<int>> second = UrdumeValue<List<int>>(['x']);
      expect(UrdumeValue<Money>(2).orNull, isNull);
      expect(UrdumeValue<List<int>>(['y']).orNull, isNull);
      expect(
        () => first.required,
        fails('', 'expected Money, got int `1`, threw FormatException: bad 1'),
      );
      expect(
        () => second.required,
        fails('[0]', 'expected int, got String `x`'),
      );
    });
  });

  group('nullable T', () {
    test(
      'required returns null for JSON null but throws when absent or invalid',
      () {
        expect(<String, dynamic>{'n': null}.get<int?>('n').required, isNull);
        expect(
          () => <String, dynamic>{}.get<int?>('n').required,
          fails('n', 'is missing, expected int? (no key "n" in the object'),
        );
        expect(
          () => <String, dynamic>{'n': 'abc'}.get<int?>('n').required,
          fails('n', 'expected int?, got String `abc`'),
        );
        expect(
          () => 'oops'.decode.get<int?>('n').required,
          fails('', 'invalid JSON'),
        );
      },
    );
  });

  group('failures travel down the chain', () {
    test('invalid JSON is reported from every value read from it', () {
      final UrdumeValue<dynamic> root = '{"name": '.decode;
      final List<UrdumeValue<Object?>> reads = <UrdumeValue<Object?>>[
        root,
        root.get<String>('name'),
        root.get('a').get('b').at(3),
        root.at<int>(0),
        root.getAny<String>(['a', 'b']),
        root.getAny<String>(const []),
        root.to<String>(),
        root.items<int>(),
        root.entries<int>(),
        root.get<int>('n').parse((n) => n * 2),
        root.get<int>('n').where((n) => n > 0),
      ];
      for (final UrdumeValue<Object?> read in reads) {
        expect(read.orNull, isNull);
        expect(() => read.required, fails('', 'invalid JSON'));
        expect(() => read.optional, fails('', 'invalid JSON'));
      }
      expect(root.get<int>('n').or(7), 7);
      expect(root.get('a').get('b').path, 'a.b');
    });

    test('a rejected parent does not leak its fields', () {
      final Map<String, dynamic> data = {
        'user': {'name': 'Ana', 'active': false},
      };
      final UrdumeValue<Map<String, dynamic>> active = data
          .get<Map<String, dynamic>>('user')
          .where((u) => u['active'] == true);
      expect(active.get<String>('name').orNull, isNull);
      expect(
        () => active.get<String>('name').required,
        fails('user', 'failed validation'),
      );
      expect(
        () => active.get<String>('nick').optional,
        fails('user', 'failed validation'),
      );
      expect(active.to<Map<String, dynamic>>().orNull, isNull);
      expect(active.items<int>().orNull, isNull);
      expect(active.entries<Object>().orNull, isNull);
    });

    test('a failed parse is reported from the values read after it', () {
      final UrdumeValue<String> failed = <String, dynamic>{
        'id': 'x',
      }.get<String>('id').parse<String>((_) => null);
      expect(
        () => failed.get('a').required,
        fails('id', 'could not be parsed into String'),
      );
      expect(
        () => failed.where((_) => true).required,
        fails('id', 'could not be parsed'),
      );
      expect(
        () => failed.parse((s) => s.length).required,
        fails('id', 'could not be parsed into String'),
      );
    });

    test('parse does not join the path of a read from the same JSON', () {
      final UrdumeValue<dynamic> root = '{"price":{"currency":"BRL"}}'
          .decodeJson(source: 'GET /price');
      final Matcher whole = throwsA(
        isA<UrdumeException>()
            .having((e) => e.path, 'path', 'price.currency')
            .having((e) => e.source, 'source', 'GET /price')
            .having(
              (e) => e.message,
              'message',
              startsWith(
                'could not be parsed into int, threw '
                'UrdumeException [GET /price] at price.amount: is missing',
              ),
            ),
      );
      UrdumeValue<int> parsed() => root
          .get('price')
          .get<String>('currency')
          .parse<int>((_) => root.get('price').get<int>('amount').required);
      expect(() => parsed().required, whole);
      // With a listener, parse runs quietly: the other path.
      Urdume.onFailure = (_) {};
      expect(() => parsed().required, whole);
    });

    test('parse joins the path of a read from inside its value', () {
      final Map<String, dynamic> data = {
        'a': {
          'a': {'b': 'x'},
        },
      };
      expect(
        () => data
            .get('a')
            .parse<int>((v) => (v as Map).get('a').get<int>('b').required)
            .required,
        fails('a.a.b', 'expected int, got String `x`'),
      );
      expect(
        () => data
            .get('a')
            .parse<int>((_) => throw const UrdumeException('b', 'bad'))
            .required,
        fails('a.b', 'bad'),
      );
    });

    test('parse keeps the path of an exception the parser throws', () {
      // No listener and no redactKeys: the fast path of parse.
      final Map<String, dynamic> data = {
        'a': {'b': 'x'},
      };
      expect(
        () => data
            .get('a')
            .parse<int>((v) => (v as Map).get<int>('b').required)
            .required,
        throwsA(
          isA<UrdumeException>()
              .having((e) => e.path, 'path', 'a.b')
              .having(
                (e) => e.message,
                'message',
                'expected int, got String `x`',
              ),
        ),
      );
    });

    test('missing values stay missing through parse and where', () {
      final UrdumeValue<int> missing = <String, dynamic>{}.get<int>('n');
      expect(missing.parse((n) => n * 2).optional, isNull);
      expect(missing.where((n) => n > 0).optional, isNull);
      expect(
        () => missing.parse((n) => n * 2).required,
        fails('n', 'is missing, expected int'),
      );
      expect(
        () => missing.where((n) => n > 0).required,
        fails('n', 'is missing, expected int'),
      );
    });

    test('an invalid value stays invalid through parse and where', () {
      final UrdumeValue<int> invalid = <String, dynamic>{
        'n': 'abc',
      }.get<int>('n');
      expect(
        () => invalid.parse((n) => n * 2).required,
        fails('n', 'expected int, got String `abc`'),
      );
      expect(
        () => invalid.where((n) => n > 0).optional,
        fails('n', 'expected int, got String `abc`'),
      );
      expect(
        () => invalid.parse<String>((n) => '$n').required,
        fails('n', 'expected int, got String `abc`'),
      );
    });
  });
}

/// A map that throws when its entries are read.
final class _ThrowingMap extends MapBase<String, dynamic> {
  @override
  dynamic operator [](Object? key) => throw const FormatException('boom');

  @override
  void operator []=(String key, dynamic value) {}

  @override
  void clear() {}

  @override
  Iterable<String> get keys => throw const FormatException('boom');

  @override
  dynamic remove(Object? key) => null;
}

/// A list that throws when its items are read.
final class _ThrowingList extends ListBase<dynamic> {
  @override
  int get length => 2;

  @override
  set length(int value) {}

  @override
  dynamic operator [](int index) => throw const FormatException('boom');

  @override
  void operator []=(int index, dynamic value) {}
}

/// A map whose toString throws.
final class _Unprintable extends MapView<String, dynamic> {
  _Unprintable() : super(const <String, dynamic>{'a': 1});

  @override
  String toString() => throw const FormatException('boom');
}
