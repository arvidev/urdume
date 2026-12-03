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
    Urdume.registerEnum(Role.values);
    Urdume.registerModel(User.fromJson);
    Urdume.registerModel(Team.fromJson);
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
        // Only List<int> has a converter; the deeper ones say so.
        expect(
          messages[i],
          depth == 1
              ? 'expected $name, got String `x`'
              : 'expected $name, got String `x` '
                    '(no converter registered for $name; see Urdume.register)',
        );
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

    test('unknown types get a hint to register them', () {
      expect(
        () => <String, dynamic>{'d': 1}.get<Duration>('d').required,
        fails('d', 'no converter registered for Duration; see Urdume.register'),
      );
      expect(
        () => <String, dynamic>{
          'd': 1,
        }.get<int>('d').where((_) => false).required,
        fails('d', isNot(contains('Urdume.register'))),
      );
    });

    test('converters that throw explain what they threw', () {
      Urdume.register<Money>((raw) => throw const FormatException('bad money'));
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
      expect(calls, 4, reason: 'one read plus one explanation');
    });
  });

  group('nullable T', () {
    test(
      'required returns null when missing but still throws when invalid',
      () {
        expect(<String, dynamic>{}.get<int?>('n').required, isNull);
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
