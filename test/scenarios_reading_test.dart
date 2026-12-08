import 'dart:typed_data';

import 'package:test/test.dart';
import 'package:urdume/urdume.dart';

/// Same on the VM and on the web, where an int and a double are one type.
const bool isWeb = identical(0, 0.0);

/// A type's name as the runtime prints it, so release web builds (which
/// minify class names) still match.
String name<T>() => '$T';

enum State { valid, missing, nil, invalid }

final class Person {
  const Person(this.age);

  factory Person.fromJson(Map<String, dynamic> json) =>
      Person(json['age'] as int);

  final int age;
}

final class Boom {
  const Boom();
}

final class Team {
  const Team(this.members);

  factory Team.fromJson(Map<String, dynamic> json) =>
      Team(json.get<List<Member>>('members').required);

  final List<Member> members;
}

final class Member {
  const Member(this.name);

  factory Member.fromJson(Map<String, dynamic> json) =>
      Member(json.get<String>('name').required);

  final String name;
}

/// The [UrdumeException] `read` throws, or `null` when it does not throw.
UrdumeException? failureOf(Object? Function() read) {
  try {
    read();
  } on UrdumeException catch (e) {
    return e;
  }
  return null;
}

/// Matches an [UrdumeException] with an exact [path] and [message].
Matcher fails(String path, Object message) => throwsA(
  isA<UrdumeException>()
      .having((e) => e.path, 'path', path)
      .having((e) => e.message, 'message', message),
);

const String secret = 'S3CR3T-value';
const String hiddenText = '(value hidden)';

const String absentHint =
    'use optional, orNull or or(...) if the value can be absent.';

final Map<String, dynamic> data = <String, dynamic>{
  'age': 30,
  'numStr': '42',
  'str': 'abc',
  'nil': null,
  'user': <String, dynamic>{
    'age': 'x',
    'nil': null,
    'n': 7,
    'list': <dynamic>[1, 'x', null],
  },
  'list': <dynamic>[
    <String, dynamic>{'n': 1},
    'x',
    null,
    <dynamic>[10, 20],
  ],
  'empty': <String, dynamic>{},
  'emptyList': <dynamic>[],
};

typedef Nav = ({
  String label,
  UrdumeValue<int> Function() chain,
  // The same read as one `getPath` (null when a path cannot say it).
  String? route,
  State state,
  String path,
  Object? key,
  Object? raw,
  // The start of `required`'s message.
  String message,
});

Nav nav(
  String label,
  UrdumeValue<int> Function() chain,
  String? route,
  State state, {
  required String path,
  Object? key,
  Object? raw,
  required String message,
}) => (
  label: label,
  chain: chain,
  route: route,
  state: state,
  path: path,
  key: key,
  raw: raw,
  message: message,
);

final List<Nav> navigation = <Nav>[
  nav(
    'top level',
    () => data.get<int>('age'),
    'age',
    State.valid,
    path: 'age',
    key: 'age',
    raw: 30,
    message: '',
  ),
  nav(
    'numeric string',
    () => data.get<int>('numStr'),
    'numStr',
    State.valid,
    path: 'numStr',
    key: 'numStr',
    raw: '42',
    message: '',
  ),
  nav(
    'nested key',
    () => data.get('user').get<int>('n'),
    'user.n',
    State.valid,
    path: 'user.n',
    key: 'n',
    raw: 7,
    message: '',
  ),
  nav(
    'list item inside a map',
    () => data.get('user').get('list').at<int>(0),
    'user.list[0]',
    State.valid,
    path: 'user.list[0]',
    key: 0,
    raw: 1,
    message: '',
  ),
  nav(
    'key in a list item',
    () => data.get('list').at(0).get<int>('n'),
    'list[0].n',
    State.valid,
    path: 'list[0].n',
    key: 'n',
    raw: 1,
    message: '',
  ),
  nav(
    'index in an index',
    () => data.get('list').at(3).at<int>(1),
    'list[3][1]',
    State.valid,
    path: 'list[3][1]',
    key: 1,
    raw: 20,
    message: '',
  ),
  nav(
    'missing top level key',
    () => data.get<int>('nope'),
    'nope',
    State.missing,
    path: 'nope',
    key: 'nope',
    message:
        'is missing, expected int (no key "nope" in the object, which has '
        '"age", "numStr"',
  ),
  nav(
    'missing nested key',
    () => data.get('user').get<int>('nope'),
    'user.nope',
    State.missing,
    path: 'user.nope',
    key: 'nope',
    message:
        'is missing, expected int (no key "nope" in user, which has '
        '"age", "nil", "n", "list")',
  ),
  nav(
    'key under a missing key',
    () => data.get('nope').get('deeper').get<int>('x'),
    'nope.deeper.x',
    State.missing,
    path: 'nope.deeper.x',
    key: 'x',
    message: 'is missing, expected int (no key "nope" in the object',
  ),
  nav(
    'key in an empty object',
    () => data.get('empty').get<int>('x'),
    'empty.x',
    State.missing,
    path: 'empty.x',
    key: 'x',
    message: 'is missing, expected int (no key "x" in empty, which is empty)',
  ),
  nav(
    'index in an empty list',
    () => data.get('emptyList').at<int>(0),
    'emptyList[0]',
    State.missing,
    path: 'emptyList[0]',
    key: 0,
    message:
        'is missing, expected int '
        '(no index 0 in emptyList, which is empty)',
  ),
  nav(
    'index past the end',
    () => data.get('list').at(9).get<int>('n'),
    'list[9].n',
    State.missing,
    path: 'list[9].n',
    key: 'n',
    message:
        'is missing, expected int '
        '(no index 9 in list, which has 4 items)',
  ),
  nav(
    'negative index',
    () => data.get('list').at<int>(-1),
    null,
    State.missing,
    path: 'list[-1]',
    key: -1,
    message:
        'is missing, expected int '
        '(no index -1 in list, which has 4 items)',
  ),
  nav(
    'index in a one item list',
    () => <String, dynamic>{
      'one': <dynamic>[1],
    }.get('one').at<int>(1),
    null,
    State.missing,
    path: 'one[1]',
    key: 1,
    message:
        'is missing, expected int '
        '(no index 1 in one, which has 1 item)',
  ),
  nav(
    'key through null',
    () => data.get('nil').get<int>('x'),
    'nil.x',
    State.missing,
    path: 'nil.x',
    key: 'x',
    message: 'is missing, expected int (nil is null)',
  ),
  nav(
    'index through a null item',
    () => data.get('list').at(2).get<int>('n'),
    'list[2].n',
    State.missing,
    path: 'list[2].n',
    key: 'n',
    message: 'is missing, expected int (list[2] is null)',
  ),
  nav(
    'key on a string',
    () => data.get('str').get<int>('x'),
    'str.x',
    State.missing,
    path: 'str.x',
    key: 'x',
    message: 'is missing, expected int (str is a string, not a JSON object)',
  ),
  nav(
    'key on a list item that is a string',
    () => data.get('list').at(1).get<int>('n'),
    'list[1].n',
    State.missing,
    path: 'list[1].n',
    key: 'n',
    message:
        'is missing, expected int '
        '(list[1] is a string, not a JSON object)',
  ),
  nav(
    'index on a string',
    () => data.get('user').get('age').at<int>(0),
    'user.age[0]',
    State.missing,
    path: 'user.age[0]',
    key: 0,
    message:
        'is missing, expected int '
        '(user.age is a string, not a JSON array)',
  ),
  nav(
    'index on an object',
    () => data.get('user').at<int>(0),
    'user[0]',
    State.missing,
    path: 'user[0]',
    key: 0,
    message:
        'is missing, expected int (user is a JSON object, not a JSON array)',
  ),
  nav(
    'key on a list',
    () => data.get('list').get<int>('n'),
    'list.n',
    State.missing,
    path: 'list.n',
    key: 'n',
    message:
        'is missing, expected int (list is a JSON array, not a JSON object)',
  ),
  nav(
    'key on a number',
    () => data.get('age').get<int>('n'),
    'age.n',
    State.missing,
    path: 'age.n',
    key: 'n',
    message: 'is missing, expected int (age is a number, not a JSON object)',
  ),
  nav(
    'null value',
    () => data.get<int>('nil'),
    'nil',
    State.nil,
    path: 'nil',
    key: 'nil',
    message: 'is null, expected int',
  ),
  nav(
    'null nested value',
    () => data.get('user').get<int>('nil'),
    'user.nil',
    State.nil,
    path: 'user.nil',
    key: 'nil',
    message: 'is null, expected int',
  ),
  nav(
    'null list item',
    () => data.get('user').get('list').at<int>(2),
    'user.list[2]',
    State.nil,
    path: 'user.list[2]',
    key: 2,
    message: 'is null, expected int',
  ),
  nav(
    'null top level list item',
    () => data.get('list').at<int>(2),
    'list[2]',
    State.nil,
    path: 'list[2]',
    key: 2,
    message: 'is null, expected int',
  ),
  nav(
    'wrong type',
    () => data.get<int>('str'),
    'str',
    State.invalid,
    path: 'str',
    key: 'str',
    raw: 'abc',
    message: 'expected int, got String `abc`',
  ),
  nav(
    'wrong type nested',
    () => data.get('user').get<int>('age'),
    'user.age',
    State.invalid,
    path: 'user.age',
    key: 'age',
    raw: 'x',
    message: 'expected int, got String `x`',
  ),
  nav(
    'wrong type in a list',
    () => data.get('user').get('list').at<int>(1),
    'user.list[1]',
    State.invalid,
    path: 'user.list[1]',
    key: 1,
    raw: 'x',
    message: 'expected int, got String `x`',
  ),
  nav(
    'an object read as int',
    () => data.get<int>('empty'),
    'empty',
    State.invalid,
    path: 'empty',
    key: 'empty',
    raw: <String, dynamic>{},
    message: 'expected int, got Map `{}`',
  ),
  nav(
    'a list read as int',
    () => data.get('list').at<int>(3),
    'list[3]',
    State.invalid,
    path: 'list[3]',
    key: 3,
    raw: <dynamic>[10, 20],
    message: 'expected int, got List `[10, 20]`',
  ),
];

/// Reads [read] through every terminal and checks it against [state].
void expectTerminals(
  UrdumeValue<int> Function() read,
  State state,
  String message,
) {
  final int? expected = state == State.valid ? read().orNull : null;
  switch (state) {
    case State.valid:
      expect(expected, isNotNull);
      expect(read().or(-1), expected);
      expect(read().orElse(() => -2), expected);
      expect(read().optional, expected);
      expect(read().required, expected);
    case State.missing || State.nil || State.invalid:
      expect(read().orNull, isNull);
      expect(read().or(-1), -1);
      expect(read().orElse(() => -2), -2);
      if (state == State.invalid) {
        final UrdumeException? error = failureOf(() => read().optional);
        expect(error, isNotNull);
        expect(error!.message, startsWith(message));
        expect(error.hint, isNull);
      } else {
        expect(read().optional, isNull);
      }
      final UrdumeException? error = failureOf(() => read().required);
      expect(error, isNotNull);
      expect(error!.message, startsWith(message));
      expect(
        error.hint,
        state == State.invalid ? isNull : absentHint,
        reason: 'only a value that is not there gets the hint',
      );
  }
}

void main() {
  setUp(Urdume.reset);
  tearDown(Urdume.reset);

  group('navigation matrix', () {
    for (final Nav c in navigation) {
      group(c.label, () {
        test('metadata', () {
          final UrdumeValue<int> v = c.chain();
          expect(v.path, c.path);
          expect(v.key, c.key);
          expect(v.raw, c.raw);
          expect(
            v.isAbsent,
            c.state == State.missing,
            reason: 'only a value that is not there is absent',
          );
        });

        test('every terminal', () {
          expectTerminals(c.chain, c.state, c.message);
        });

        test('required reports the exact path', () {
          if (c.state == State.valid) return;
          expect(failureOf(() => c.chain().required)!.path, c.path);
        });

        if (c.route case final String route) {
          test('getPath gives the same read', () {
            UrdumeValue<int> viaPath() => data.getPath<int>(route);
            final UrdumeValue<int> a = c.chain();
            final UrdumeValue<int> b = viaPath();
            expect(b.path, a.path);
            expect(b.key, a.key);
            expect(b.raw, a.raw);
            expect(b.isAbsent, a.isAbsent);
            expectTerminals(viaPath, c.state, c.message);
            if (c.state != State.valid) {
              expect(
                failureOf(() => b.required)!.toString(),
                failureOf(() => a.required)!.toString(),
              );
            }
          });
        }
      });
    }

    test('the root has an empty path, no key and is not absent', () {
      final UrdumeValue<dynamic> root = UrdumeValue<dynamic>(data);
      expect(root.path, '');
      expect(root.key, isNull);
      expect(root.isAbsent, isFalse);
      expect(root.raw, same(data));
    });

    test('a null root reads as null, not as missing', () {
      final UrdumeValue<int> root = UrdumeValue<int>(null);
      expect(root.isAbsent, isFalse);
      expect(root.optional, isNull);
      expect(failureOf(() => root.required)!.message, 'is null, expected int');
      expect(failureOf(() => root.required)!.path, '');
    });

    test('a primitive root navigates to nothing', () {
      final UrdumeValue<dynamic> root = UrdumeValue<dynamic>(5);
      expect(root.get<int>('a').isAbsent, isTrue);
      expect(root.at<int>(0).isAbsent, isTrue);
      expect(root.getPath<int>('a.b[0]').isAbsent, isTrue);
      expect(
        failureOf(() => root.get<int>('a').required)!.message,
        'is missing, expected int (the root is a number, not a JSON object)',
      );
      expect(
        failureOf(() => root.at<int>(0).required)!.message,
        'is missing, expected int (the root is a number, not a JSON array)',
      );
    });

    test('a list root reads by index', () {
      final UrdumeValue<dynamic> root = UrdumeValue<dynamic>(<dynamic>[
        <String, dynamic>{'a': 1},
        2,
      ]);
      expect(root.at<int>(1).required, 2);
      expect(root.at(0).get<int>('a').path, '[0].a');
      expect(root.getPath<int>('[0].a').required, 1);
      expect(root.getPath<int>('[1]').required, 2);
      expect(
        failureOf(() => root.at<int>(5).required)!.message,
        'is missing, expected int (no index 5 in the list, which has 2 items)',
      );
      expect(
        failureOf(() => root.get<int>('a').required)!.message,
        'is missing, expected int (the root is a JSON array, not a JSON object)',
      );
    });

    test('a null root is missing for every step below', () {
      final UrdumeValue<dynamic> root = UrdumeValue<dynamic>(null);
      expect(root.get<int>('a').isAbsent, isTrue);
      expect(
        failureOf(() => root.get<int>('a').required)!.message,
        'is missing, expected int (the root is null)',
      );
    });
  });

  group('get', () {
    test('keys are exact, including dots and brackets', () {
      final Map<String, dynamic> m = <String, dynamic>{
        'a.b': 1,
        'a': <String, dynamic>{'b': 2},
        'x[0]': 3,
      };
      expect(m.get<int>('a.b').required, 1);
      expect(m.get('a').get<int>('b').required, 2);
      expect(m.get<int>('x[0]').required, 3);
      expect(m.get<int>('A').orNull, isNull);
    });

    test('non-string keys are never seen', () {
      final Map<dynamic, dynamic> m = <dynamic, dynamic>{1: 'x', 'a': 1};
      expect(m.get<int>('1').isAbsent, isTrue);
      expect(m.get<int>('a').required, 1);
    });

    test('a map whose [] throws reads as missing', () {
      final Map<dynamic, dynamic> m = _Throwing();
      expect(m.get<int>('a').isAbsent, isTrue);
      expect(m.get<int>('a').orNull, isNull);
      expect(m.get('a').get<int>('b').orNull, isNull);
      expect(m.getPath<int>('a.b').orNull, isNull);
    });
  });

  group('getAny', () {
    final Map<String, dynamic> m = <String, dynamic>{
      'a': 'x',
      'b': 5,
      'n1': null,
      'n2': null,
      'user': <String, dynamic>{'id': 1, 'z': null},
    };

    test('the first key that holds a value wins, even when it is invalid', () {
      final UrdumeValue<int> v = m.getAny<int>(['a', 'b']);
      expect(v.path, 'a');
      expect(v.key, 'a');
      expect(v.raw, 'x');
      expect(v.orNull, isNull);
      expect(v.or(0), 0);
    });

    test('an invalid first value throws on required and optional', () {
      final UrdumeValue<int> v = m.getAny<int>(['a', 'b']);
      expect(() => v.required, fails('a', 'expected int, got String `x`'));
      expect(() => v.optional, fails('a', 'expected int, got String `x`'));
    });

    test('a value beats an earlier null', () {
      final UrdumeValue<int> v = m.getAny<int>(['n1', 'nope', 'b']);
      expect(v.path, 'b');
      expect(v.required, 5);
    });

    test('when only nulls are there, the first null is picked', () {
      for (final List<String> keys in <List<String>>[
        ['nope', 'n2', 'n1'],
        ['n2', 'n1'],
      ]) {
        final UrdumeValue<int> v = m.getAny<int>(keys);
        expect(v.path, keys.contains('n2') ? 'n2' : 'n1');
        expect(v.isAbsent, isFalse);
        expect(v.optional, isNull);
        expect(v.orNull, isNull);
        expect(failureOf(() => v.required)!.message, 'is null, expected int');
        expect(failureOf(() => v.required)!.hint, absentHint);
      }
    });

    test('absent everywhere: the first key is the path, all are listed', () {
      final UrdumeValue<int> v = m.getAny<int>(['nope', 'nada']);
      expect(v.path, 'nope');
      expect(v.key, 'nope');
      expect(v.isAbsent, isTrue);
      expect(v.optional, isNull);
      expect(v.or(3), 3);
      final UrdumeException e = failureOf(() => v.required)!;
      expect(e.path, 'nope');
      expect(
        e.message,
        startsWith(
          'is missing, expected int '
          '(none of "nope", "nada" in the object, which has "a"',
        ),
      );
      expect(e.hint, absentHint);
    });

    test('one absent key reads like get', () {
      final UrdumeValue<int> v = m.getAny<int>(['nope']);
      expect(
        failureOf(() => v.required)!.message,
        startsWith('is missing, expected int (no key "nope" in the object'),
      );
    });

    test('absent in a nested object lists the keys of that object', () {
      final UrdumeValue<int> v = m.get('user').getAny<int>(['a', 'b']);
      expect(v.path, 'user.a');
      expect(
        failureOf(() => v.required)!.message,
        'is missing, expected int '
        '(none of "a", "b" in user, which has "id", "z")',
      );
    });

    test('a nested null beats a missing sibling', () {
      final UrdumeValue<int> v = m.get('user').getAny<int>(['q', 'z']);
      expect(v.path, 'user.z');
      expect(failureOf(() => v.required)!.message, 'is null, expected int');
    });

    test('an empty list of keys never throws and gives nothing', () {
      final UrdumeValue<int> onMap = m.getAny<int>([]);
      expect(onMap.orNull, isNull);
      expect(onMap.or(7), 7);
      expect(onMap.optional, isNull);
      expect(() => onMap.required, throwsA(isA<UrdumeException>()));
      final UrdumeValue<int> below = m.get('user').getAny<int>([]);
      expect(below.orNull, isNull);
      expect(() => below.required, throwsA(isA<UrdumeException>()));
    });

    test('on a value that is not an object it is missing at the first key', () {
      final UrdumeValue<int> onString = m.get('a').getAny<int>(['p', 'q']);
      expect(onString.path, 'a.p');
      expect(onString.isAbsent, isTrue);
      expect(
        failureOf(() => onString.required)!.message,
        'is missing, expected int (a is a string, not a JSON object)',
      );
      final UrdumeValue<int> onMissing = m.get('nope').getAny<int>(['p', 'q']);
      expect(onMissing.path, 'nope.p');
      expect(onMissing.isAbsent, isTrue);
      expect(onMissing.orNull, isNull);
    });

    test('on invalid JSON required and optional report the JSON', () {
      for (final List<String> keys in <List<String>>[
        ['a'],
        ['a', 'b'],
        [],
      ]) {
        final UrdumeValue<int> v = '{oops'.decode.getAny<int>(keys);
        expect(v.orNull, isNull);
        expect(v.isAbsent, isFalse);
        expect(
          failureOf(() => v.required)!.message,
          startsWith('invalid JSON'),
        );
        expect(
          failureOf(() => v.optional)!.message,
          startsWith('invalid JSON'),
        );
      }
    });

    test('keys that hold a Map or List read as such', () {
      final UrdumeValue<Map<String, dynamic>> v = m
          .getAny<Map<String, dynamic>>(['nope', 'user']);
      expect(v.required['id'], 1);
      expect(m.getAny<int>(['user']).raw, isA<Map<dynamic, dynamic>>());
    });

    test('chains on after the pick', () {
      expect(m.getAny(['nope', 'user']).get<int>('id').required, 1);
      expect(m.getAny(['nope', 'user']).get<int>('id').path, 'user.id');
      expect(m.getAny(['nope', 'nada']).get<int>('id').isAbsent, isTrue);
    });
  });

  group('getPath', () {
    test('the empty path is the value itself, converted', () {
      expect(data.getPath<Map<String, dynamic>>('').required, same(data));
      expect(data.getPath<Map<String, dynamic>>('').path, '');
      final UrdumeValue<dynamic> user = data.get('user');
      expect(user.getPath<Map<String, dynamic>>('').path, 'user');
      expect(user.getPath<int>('').orNull, isNull);
      expect(failureOf(() => user.getPath<int>('').required)!.path, 'user');
      expect(data.get('numStr').getPath<int>('').required, 42);
    });

    test('dots, indexes and nested indexes', () {
      expect(data.getPath<int>('user.n').required, 7);
      expect(data.getPath<int>('user.list[0]').required, 1);
      expect(data.getPath<int>('list[0].n').required, 1);
      expect(data.getPath<int>('list[3][0]').required, 10);
      expect(data.getPath<int>('list[3][1]').path, 'list[3][1]');
    });

    test('relative to any value, with the full path in errors', () {
      final UrdumeValue<dynamic> user = data.get('user');
      expect(user.getPath<int>('list[0]').required, 1);
      expect(user.getPath<int>('list[0]').path, 'user.list[0]');
      expect(
        () => user.getPath<int>('list[1]').required,
        fails('user.list[1]', 'expected int, got String `x`'),
      );
      expect(
        () => data.get('list').getPath<int>('[0].q').required,
        fails('list[0].q', startsWith('is missing, expected int')),
      );
    });

    test('out of range and through wrong types it is just missing', () {
      for (final String route in <String>[
        'list[4]',
        'list[99].n',
        'list[1].n',
        'list[2].n',
        'str.a',
        'str[0]',
        'user[0]',
        'list.a',
        'nope.a.b[0]',
        'age.x',
        'emptyList[0]',
      ]) {
        final UrdumeValue<int> v = data.getPath<int>(route);
        expect(v.isAbsent, isTrue, reason: route);
        expect(v.orNull, isNull, reason: route);
        expect(v.optional, isNull, reason: route);
        expect(v.or(9), 9, reason: route);
        expect(failureOf(() => v.required)!.path, route, reason: route);
      }
    });

    test('a huge index is missing, not an error', () {
      expect(data.getPath<int>('list[999999999]').isAbsent, isTrue);
      expect(data.getPath<int>('list[999999999999999]').isAbsent, isTrue);
    });

    test('malformed paths are programming errors on every receiver', () {
      const List<String> bad = <String>[
        'a..b',
        '.a',
        'a.',
        '.',
        'a[',
        'a[1',
        '[x]',
        'a[x]',
        'a[]',
        'a[-1]',
        'a[01]',
        'a[1.5]',
        'a]',
        ']',
        'a[1]b',
        'a.[0]',
        'a[0]]',
        '[0',
      ];
      final UrdumeValue<dynamic> value = UrdumeValue<dynamic>(data);
      for (final String path in bad) {
        expect(
          () => data.getPath<int>(path),
          throwsA(isA<ArgumentError>()),
          reason: 'Map: $path',
        );
        expect(
          () => value.getPath<int>(path),
          throwsA(isA<ArgumentError>()),
          reason: 'value: $path',
        );
        expect(
          () => data.get('user').getPath<int>(path),
          throwsA(isA<ArgumentError>()),
          reason: 'child: $path',
        );
      }
    });

    test('a path that failed once still fails the next time', () {
      for (int i = 0; i < 3; i++) {
        expect(() => data.getPath<int>('a..b'), throwsArgumentError);
      }
    });

    test('a malformed path throws even on a failed or missing value', () {
      expect(
        () => '{oops'.decode.getPath<int>('a..b'),
        throwsA(isA<ArgumentError>()),
      );
      expect(
        () => data.get('nope').getPath<int>('a['),
        throwsA(isA<ArgumentError>()),
      );
    });

    test('a path that is one key reads like get', () {
      expect(data.getPath<int>('age').key, 'age');
      expect(data.getPath<int>('age').path, 'age');
      expect(data.getPath<int>('list[0]').key, 0);
    });

    test('more than 64 different paths still read right', () {
      final Map<String, dynamic> m = <String, dynamic>{
        for (int i = 0; i < 200; i++) 'k$i': <String, dynamic>{'v': i},
      };
      for (int round = 0; round < 2; round++) {
        for (int i = 0; i < 200; i++) {
          expect(m.getPath<int>('k$i.v').required, i);
        }
      }
    });

    test('through a failed source it fails the same way', () {
      final UrdumeValue<dynamic> bad = '{oops'.decode;
      final UrdumeValue<int> v = bad.getPath<int>('a.b[0]');
      expect(v.orNull, isNull);
      expect(v.isAbsent, isFalse);
      expect(failureOf(() => v.required)!.message, startsWith('invalid JSON'));
      expect(v.path, 'a.b[0]');
    });
  });

  group('at', () {
    test('every index kind', () {
      final UrdumeValue<dynamic> list = data.get('list');
      expect(list.at<int>(-5).isAbsent, isTrue);
      expect(list.at<int>(4).isAbsent, isTrue);
      expect(list.at<int>(0).isAbsent, isFalse);
      expect(list.at<Map<String, dynamic>>(0).required['n'], 1);
      expect(list.at<int>(2).isAbsent, isFalse, reason: 'null item is there');
      expect(list.at<int>(2).optional, isNull);
    });

    test('on an object or a scalar it is missing', () {
      expect(data.get('user').at<int>(0).isAbsent, isTrue);
      expect(data.get('age').at<int>(0).isAbsent, isTrue);
      expect(data.get('nope').at<int>(0).isAbsent, isTrue);
    });
  });

  group('failures follow the chain', () {
    final UrdumeValue<dynamic> bad = '{"a": [1,'.decode;

    test('every step below invalid JSON reports invalid JSON', () {
      final List<UrdumeValue<int> Function()> reads =
          <UrdumeValue<int> Function()>[
            () => bad.get<int>('a'),
            () => bad.get('a').get<int>('b'),
            () => bad.get('a').at<int>(0),
            () => bad.getPath<int>('a[0].b'),
            () => bad.getAny<int>(['a', 'b']),
            () => bad.to<int>(),
            () => bad.get('a').at(0).get('x').get<int>('y'),
          ];
      for (final UrdumeValue<int> Function() read in reads) {
        final UrdumeValue<int> v = read();
        expect(v.orNull, isNull);
        expect(v.or(5), 5);
        expect(v.orElse(() => 6), 6);
        expect(v.isAbsent, isFalse);
        expect(v.raw, v.path == '' ? isNotNull : isNull);
        for (final Object? Function() terminal in <Object? Function()>[
          () => v.optional,
          () => v.required,
        ]) {
          final UrdumeException e = failureOf(terminal)!;
          expect(e.path, '');
          expect(e.message, startsWith('invalid JSON'));
          expect(e.hint, isNull);
          expect(e.toString(), startsWith('UrdumeException at <root>: '));
        }
      }
    });

    test('the root keeps the source text as raw', () {
      expect(bad.raw, '{"a": [1,');
      expect(bad.path, '');
    });

    test('invalid JSON is not rescued by parse or where', () {
      expect(bad.get<int>('a').parse((v) => v + 1).orNull, isNull);
      expect(
        failureOf(
          () => bad.get<int>('a').parse((v) => v + 1).required,
        )!.message,
        startsWith('invalid JSON'),
      );
      expect(
        failureOf(() => bad.get<int>('a').where((v) => true).required)!.message,
        startsWith('invalid JSON'),
      );
      expect(
        failureOf(() => bad.items<int>().required)!.message,
        startsWith('invalid JSON'),
      );
      expect(
        failureOf(() => bad.entries<int>().required)!.message,
        startsWith('invalid JSON'),
      );
      expect(
        failureOf(() => bad.mapOf<int, int>().required)!.message,
        startsWith('invalid JSON'),
      );
    });

    test('valid JSON that is a scalar is just a value', () {
      expect('null'.decode.isAbsent, isFalse);
      expect('null'.decode.orNull, isNull);
      expect('5'.decode.to<int>().required, 5);
      expect('"x"'.decode.to<String>().required, 'x');
      expect('[1,2]'.decode.at<int>(1).required, 2);
    });
  });

  group('parse', () {
    test('turns the value into another type, keeping the path', () {
      final UrdumeValue<String> v = data.get<int>('age').parse((a) => 'age $a');
      expect(v.required, 'age 30');
      expect(v.path, 'age');
      expect(v.key, 'age');
      expect(v.raw, 30);
    });

    test('a parser that returns null makes it invalid', () {
      final UrdumeValue<String> v = data
          .get<int>('age')
          .parse<String>((a) => null);
      expect(v.orNull, isNull);
      expect(v.or('x'), 'x');
      expect(v.orElse(() => 'y'), 'y');
    });

    test('a parser that returns null throws on optional and required', () {
      final UrdumeValue<String> v = data
          .get<int>('age')
          .parse<String>((a) => null);
      expect(() => v.optional, fails('age', 'could not be parsed into String'));
      expect(() => v.required, fails('age', 'could not be parsed into String'));
      expect(v.isAbsent, isFalse);
    });

    test('a parser that throws an Exception names what it threw', () {
      final UrdumeValue<String> v = data
          .get<int>('age')
          .parse<String>((a) => throw const FormatException('nope'));
      expect(v.orNull, isNull);
      expect(
        () => v.required,
        fails(
          'age',
          'could not be parsed into String, threw FormatException: nope',
        ),
      );
      expect(() => v.optional, throwsA(isA<UrdumeException>()));
    });

    test('a parser that throws a TypeError counts the same', () {
      final UrdumeValue<String> v = data
          .get<int>('age')
          .parse<String>((a) => (a as dynamic) as String);
      expect(v.orNull, isNull);
      expect(v.or('d'), 'd');
      final UrdumeException e = failureOf(() => v.required)!;
      expect(e.path, 'age');
      expect(e.message, startsWith('could not be parsed into String, threw '));
    });

    test('a parser that throws StateError, RangeError or Error escapes', () {
      for (final Object Function() make in <Object Function()>[
        () => StateError('bug'),
        () => RangeError('bug'),
        () => ArgumentError('bug'),
        () => UnsupportedError('bug'),
        () => AssertionError('bug'),
      ]) {
        expect(
          () => data.get<int>('age').parse<String>((a) => throw make()),
          throwsA(isA<Error>()),
        );
      }
    });

    test('a parser is never called for a missing or invalid value', () {
      int calls = 0;
      String parser(int a) {
        calls++;
        return '$a';
      }

      expect(data.get<int>('nope').parse(parser).orNull, isNull);
      expect(data.get<int>('nil').parse(parser).orNull, isNull);
      expect(data.get<int>('str').parse(parser).orNull, isNull);
      expect(calls, 0);
    });

    test('missing stays missing and invalid stays invalid after parse', () {
      final UrdumeValue<String> missing = data
          .get<int>('nope')
          .parse((a) => '$a');
      expect(missing.isAbsent, isTrue);
      expect(missing.optional, isNull);
      expect(
        failureOf(() => missing.required)!.message,
        startsWith('is missing, expected String (no key "nope"'),
      );
      final UrdumeValue<String> nil = data.get<int>('nil').parse((a) => '$a');
      expect(nil.optional, isNull);
      expect(
        failureOf(() => nil.required)!.message,
        'is null, expected String',
      );
      final UrdumeValue<String> invalid = data
          .get<int>('str')
          .parse((a) => '$a');
      expect(
        failureOf(() => invalid.required)!.message,
        'expected int, got String `abc`',
      );
      expect(failureOf(() => invalid.optional)!.path, 'str');
    });

    test('parse can chain and the result keeps navigating', () {
      final UrdumeValue<int> v = data
          .get<int>('age')
          .parse((a) => a * 2)
          .parse((a) => a + 1);
      expect(v.required, 61);
      final UrdumeValue<Map<String, dynamic>> m = data
          .get('user')
          .parse<Map<String, dynamic>>((u) => u as Map<String, dynamic>);
      expect(m.required['n'], 7);
    });

    test('to reads the raw value again, ignoring an earlier parse', () {
      final UrdumeValue<String> parsed = data
          .get<int>('age')
          .parse((a) => 'v$a');
      expect(parsed.to<int>().required, 30);
      expect(parsed.to<String>().required, '30');
      expect(parsed.to<int>().path, 'age');
      expect(data.get('numStr').to<int>().required, 42);
      expect(data.get('numStr').to<double>().required, 42.0);
      expect(data.get('str').to<int>().orNull, isNull);
      expect(
        () => data.get('str').to<int>().required,
        fails('str', 'expected int, got String `abc`'),
      );
      expect(data.get('nope').to<int>().isAbsent, isTrue);
    });

    test('to on a rejected where is still a failure', () {
      final UrdumeValue<int> rejected = data
          .get<int>('age')
          .where((a) => a < 0, reason: 'negative');
      expect(rejected.to<int>().orNull, isNull);
      expect(
        failureOf(() => rejected.to<int>().required)!.message,
        'failed validation: negative',
      );
    });
  });

  group('where', () {
    test('a passing test returns the same value', () {
      expect(data.get<int>('age').where((a) => a > 0).required, 30);
      expect(data.get<int>('age').where((a) => a > 0).path, 'age');
    });

    test('a failing test is invalid, with or without a reason', () {
      final UrdumeValue<int> plain = data.get<int>('age').where((a) => a < 0);
      final UrdumeValue<int> reasoned = data
          .get<int>('age')
          .where((a) => a < 0, reason: 'must be negative');
      expect(plain.orNull, isNull);
      expect(plain.or(-1), -1);
      expect(plain.orElse(() => -2), -2);
      expect(plain.isAbsent, isFalse);
      expect(plain.raw, 30);
      expect(() => plain.optional, fails('age', 'failed validation'));
      expect(() => plain.required, fails('age', 'failed validation'));
      expect(
        () => reasoned.optional,
        fails('age', 'failed validation: must be negative'),
      );
      expect(
        () => reasoned.required,
        fails('age', 'failed validation: must be negative'),
      );
      expect(failureOf(() => plain.required)!.hint, isNull);
    });

    test('a test that throws an Exception or TypeError rejects the value', () {
      final List<bool Function(int)> tests = <bool Function(int)>[
        (a) => throw const FormatException('x'),
        (a) => (a as dynamic) as String == 'x',
      ];
      for (final bool Function(int) test in tests) {
        final UrdumeValue<int> v = data.get<int>('age').where(test);
        expect(v.orNull, isNull);
        expect(() => v.required, fails('age', 'failed validation'));
      }
    });

    test('a test that throws an Error escapes', () {
      expect(
        () => data.get<int>('age').where((a) => throw StateError('bug')),
        throwsStateError,
      );
      expect(
        () => data.get<int>('age').where((a) => throw RangeError('bug')),
        throwsA(isA<RangeError>()),
      );
    });

    test('a test is not run for a missing or invalid value', () {
      int calls = 0;
      bool test(int a) {
        calls++;
        return true;
      }

      data.get<int>('nope').where(test).orNull;
      data.get<int>('nil').where(test).orNull;
      data.get<int>('str').where(test).orNull;
      expect(calls, 0);
    });

    test('missing and invalid keep their own message through where', () {
      expect(
        failureOf(
          () => data.get<int>('nope').where((a) => true).required,
        )!.message,
        startsWith('is missing, expected int (no key "nope"'),
      );
      expect(
        failureOf(
          () => data.get<int>('nil').where((a) => true).required,
        )!.message,
        'is null, expected int',
      );
      expect(
        failureOf(
          () => data.get<int>('str').where((a) => true).required,
        )!.message,
        'expected int, got String `abc`',
      );
    });

    test('everything read from a rejected value is invalid too', () {
      final UrdumeValue<Map<String, dynamic>> rejected = data
          .get<Map<String, dynamic>>('user')
          .where((u) => false, reason: 'no users');
      final UrdumeValue<int> child = rejected.get<int>('n');
      expect(child.orNull, isNull);
      expect(child.isAbsent, isFalse);
      expect(child.raw, isNull, reason: 'a rejected object leaks nothing');
      expect(
        failureOf(() => child.required)!.message,
        'failed validation: no users',
      );
      expect(failureOf(() => child.required)!.path, 'user');
      expect(failureOf(() => rejected.at<int>(0).required)!.path, 'user');
      expect(rejected.getPath<int>('list[0]').orNull, isNull);
      expect(
        failureOf(() => rejected.getPath<int>('list[0]').optional)!.message,
        'failed validation: no users',
      );
      expect(rejected.getAny<int>(['n']).orNull, isNull);
    });

    test('where after where keeps the first reason', () {
      final UrdumeValue<int> v = data
          .get<int>('age')
          .where((a) => a < 0, reason: 'first')
          .where((a) => a < 0, reason: 'second');
      expect(failureOf(() => v.required)!.message, 'failed validation: first');
    });

    test('where and parse compose in any order', () {
      expect(
        data.get<int>('age').where((a) => a > 10).parse((a) => '$a!').required,
        '30!',
      );
      expect(
        data.get<int>('age').parse((a) => a - 100).where((a) => a > 0).orNull,
        isNull,
      );
    });
  });

  group('items', () {
    test('skips what does not convert, keeps order', () {
      expect(data.get('user').get('list').items<int>().required, <int>[1]);
    });

    test('numeric strings convert, the rest is skipped', () {
      final List<int> got = UrdumeValue<dynamic>(<dynamic>[
        1,
        '2',
        'x',
        ' 3',
        3.5,
        null,
        <dynamic>[],
        4,
      ]).items<int>().required;
      expect(got, <int>[1, 2, 3, 4]);
    });

    test('nullable element types keep null', () {
      final UrdumeValue<dynamic> v = UrdumeValue<dynamic>(<dynamic>[
        1,
        null,
        'x',
        null,
        '3',
      ]);
      expect(v.items<int?>().required, <int?>[1, null, null, 3]);
      expect(v.items<dynamic>().required, <dynamic>[1, null, 'x', null, '3']);
      expect(v.items<Object?>().required.length, 5);
      expect(v.items<String?>().required, <String?>['1', null, 'x', null, '3']);
    });

    test('non nullable element types drop null', () {
      final UrdumeValue<dynamic> v = UrdumeValue<dynamic>(<dynamic>[
        null,
        'a',
        null,
      ]);
      expect(v.items<String>().required, <String>['a']);
    });

    test('an empty list is a valid, empty result', () {
      expect(data.get('emptyList').items<int>().required, isEmpty);
      expect(data.get('emptyList').items<int>().isAbsent, isFalse);
    });

    test('a value that is not a list is invalid, null is missing', () {
      expect(data.get('user').items<int>().orNull, isNull);
      expect(data.get('user').items<int>().or(<int>[9]), <int>[9]);
      expect(
        () => data.get('user').items<int>().required,
        fails('user', startsWith('expected a JSON array, got Map `{age: x')),
      );
      expect(
        () => data.get('str').items<int>().optional,
        fails('str', 'expected a JSON array, got String `abc`'),
      );
      expect(data.get('nope').items<int>().isAbsent, isTrue);
      expect(data.get('nope').items<int>().optional, isNull);
      expect(
        failureOf(() => data.get('nope').items<int>().required)!.message,
        startsWith('is missing, expected List<int>'),
      );
      expect(
        failureOf(() => data.get('nil').items<int>().required)!.message,
        'is null, expected List<int>',
      );
    });

    test('keeps the path and raw of the list', () {
      final UrdumeValue<List<int>> v = data.get('list').items<int>();
      expect(v.path, 'list');
      expect(v.key, 'list');
      expect(v.raw, same(data['list']));
    });

    test('items of items through a reader', () {
      final List<List<int>> rows = UrdumeValue<dynamic>(<dynamic>[
        <dynamic>[1, 2],
        'x',
        <dynamic>['3', 'y'],
      ]).items<List<int>>((row) => row.items<int>().orNull).required;
      expect(rows, <List<int>>[
        <int>[1, 2],
        <int>[3],
      ]);
    });

    group('with a reader', () {
      final UrdumeValue<dynamic> cards = UrdumeValue<dynamic>(<dynamic>[
        <String, dynamic>{'title': 'a'},
        <String, dynamic>{'title': 5},
        <String, dynamic>{'x': 1},
        'bad',
        null,
        <String, dynamic>{'title': 'z'},
      ]);

      test('a reader returning null skips the element', () {
        final List<String> got = cards
            .items<String>((c) => c.get<String>('title').orNull)
            .required;
        expect(got, <String>['a', '5', 'z']);
      });

      test('a reader calling required skips what throws UrdumeException', () {
        final List<String> got = cards
            .items<String>((c) => c.get<String>('title').required)
            .required;
        expect(got, <String>['a', '5', 'z']);
      });

      test('a reader throwing an Exception or TypeError skips the element', () {
        final List<int> viaException = UrdumeValue<dynamic>(<dynamic>[
          1,
          2,
          3,
        ]).items<int>((e) => e.get<int>('n').required).required;
        expect(viaException, isEmpty);
        final List<int> viaFormat = UrdumeValue<dynamic>(<dynamic>[1, 2, 3])
            .items<int>(
              (e) => e.raw == 2 ? throw const FormatException('2') : 7,
            )
            .required;
        expect(viaFormat, <int>[7, 7]);
        final List<int> viaType = UrdumeValue<dynamic>(<dynamic>[
          1,
          'x',
          3,
        ]).items<int>((e) => (e.raw as int) + 1).required;
        expect(viaType, <int>[2, 4]);
      });

      test('a reader throwing another Error escapes', () {
        expect(
          () => UrdumeValue<dynamic>(<dynamic>[
            1,
          ]).items<int>((e) => throw StateError('bug')),
          throwsStateError,
        );
        Urdume.onFailure = (_) {};
        expect(
          () => UrdumeValue<dynamic>(<dynamic>[
            1,
          ]).items<int>((e) => throw StateError('bug')),
          throwsStateError,
          reason: 'also with a listener',
        );
      });

      test('each element knows its own path', () {
        final List<String> paths = <String>[];
        cards.items<int>((c) {
          paths.add(c.path);
          return null;
        }).orNull;
        expect(paths, <String>['[0]', '[1]', '[2]', '[3]', '[4]', '[5]']);
        final List<String> nested = <String>[];
        data.get('list').items<int>((c) {
          nested.add(c.path);
          return null;
        }).orNull;
        expect(nested, <String>['list[0]', 'list[1]', 'list[2]', 'list[3]']);
      });

      test('the reader sees null items', () {
        final List<bool> nulls = <bool>[];
        cards.items<int>((c) {
          nulls.add(c.raw == null);
          return null;
        }).orNull;
        expect(nulls, <bool>[false, false, false, false, true, false]);
      });

      test('a reader can read the element with a nullable type', () {
        final List<int?> got = UrdumeValue<dynamic>(<dynamic>[
          1,
          2,
        ]).items<int?>((e) => e.get<int>('n').orNull).required;
        expect(got, isEmpty, reason: 'null from a reader is still skipped');
      });

      test('a reader on a non list is invalid, without being called', () {
        int calls = 0;
        final UrdumeValue<List<int>> v = data.get('user').items<int>((e) {
          calls++;
          return 1;
        });
        expect(v.orNull, isNull);
        expect(calls, 0);
      });
    });
  });

  group('entries', () {
    final UrdumeValue<dynamic> scores = UrdumeValue<dynamic>(<String, dynamic>{
      'a': 1,
      'b': '2',
      'c': 'x',
      'd': null,
      'e': '5',
    });

    test('skips what does not convert', () {
      expect(scores.entries<int>().required, <String, int>{
        'a': 1,
        'b': 2,
        'e': 5,
      });
    });

    test('nullable value types keep null', () {
      expect(scores.entries<int?>().required, <String, int?>{
        'a': 1,
        'b': 2,
        'd': null,
        'e': 5,
      });
      expect(scores.entries<dynamic>().required.length, 5);
    });

    test('non string keys are skipped', () {
      final Map<dynamic, dynamic> m = <dynamic, dynamic>{1: 1, 'a': 2};
      expect(UrdumeValue<dynamic>(m).entries<int>().required, <String, int>{
        'a': 2,
      });
    });

    test('a value that is not an object is invalid, null is missing', () {
      expect(data.get('list').entries<int>().orNull, isNull);
      expect(
        () => data.get('list').entries<int>().required,
        fails('list', startsWith('expected a JSON object, got List')),
      );
      expect(data.get('nope').entries<int>().isAbsent, isTrue);
      expect(
        failureOf(() => data.get('nope').entries<int>().required)!.message,
        startsWith('is missing, expected Map<String, int>'),
      );
    });

    test('an empty object is a valid, empty result', () {
      expect(data.get('empty').entries<int>().required, isEmpty);
    });

    test('a reader decides per entry', () {
      final Map<String, String> got = UrdumeValue<dynamic>(<String, dynamic>{
        'u1': <String, dynamic>{'name': 'Ana'},
        'u2': <String, dynamic>{'age': 3},
        'u3': 'x',
        'u4': <String, dynamic>{'name': 'Bia'},
      }).entries<String>((u) => u.get<String>('name').orNull).required;
      expect(got, <String, String>{'u1': 'Ana', 'u4': 'Bia'});
    });

    test('a reader throwing Exception or TypeError skips, Error escapes', () {
      final UrdumeValue<dynamic> v = UrdumeValue<dynamic>(<String, dynamic>{
        'a': 1,
        'b': 2,
      });
      expect(
        v
            .entries<int>(
              (e) => e.raw == 1 ? throw const FormatException('x') : 9,
            )
            .required,
        <String, int>{'b': 9},
      );
      expect(v.entries<int>((e) => (e.raw as String).length).required, isEmpty);
      expect(
        () => v.entries<int>((e) => throw StateError('bug')),
        throwsStateError,
      );
    });

    test('each entry knows its own path', () {
      final List<String> paths = <String>[];
      data.get('user').entries<int>((e) {
        paths.add(e.path);
        return null;
      }).orNull;
      expect(paths, <String>['user.age', 'user.nil', 'user.n', 'user.list']);
    });
  });

  group('mapOf', () {
    final UrdumeValue<dynamic> byId = UrdumeValue<dynamic>(<String, dynamic>{
      '1': 'a',
      '2': 5,
      'x': 'skipped key',
      '4': null,
      ' 5 ': 'padded',
      '6': <String, dynamic>{},
    });

    test('converts the keys and skips what does not convert', () {
      expect(byId.mapOf<int, String>().required, <int, String>{
        1: 'a',
        2: '5',
        5: 'padded',
      });
    });

    test('nullable values keep null', () {
      expect(byId.mapOf<int, String?>().required, <int, String?>{
        1: 'a',
        2: '5',
        4: null,
        5: 'padded',
      });
    });

    test('the later key wins when two convert to the same one', () {
      final Map<int, String> got = UrdumeValue<dynamic>(<String, dynamic>{
        '1': 'first',
        '01': 'second',
        ' 1': 'third',
      }).mapOf<int, String>().required;
      expect(got, <int, String>{1: 'third'});
    });

    test('with a reader, skips null, Exception and TypeError', () {
      final UrdumeValue<dynamic> v = UrdumeValue<dynamic>(<String, dynamic>{
        '1': <String, dynamic>{'n': 'a'},
        '2': <String, dynamic>{'n': 5},
        '3': 'x',
        '4': <String, dynamic>{'m': 1},
        'zz': <String, dynamic>{'n': 'skipped by key'},
      });
      expect(
        v.mapOf<int, String>((e) => e.get<String>('n').orNull).required,
        <int, String>{1: 'a', 2: '5'},
      );
      expect(
        v.mapOf<int, String>((e) => e.get<String>('n').required).required,
        <int, String>{1: 'a', 2: '5'},
      );
      expect(
        v
            .mapOf<int, int>((e) => (e.raw as Map<String, dynamic>)['n'] as int)
            .required,
        <int, int>{2: 5},
      );
      expect(
        () => v.mapOf<int, int>((e) => throw RangeError('bug')),
        throwsA(isA<RangeError>()),
      );
    });

    test('a value that is not an object is invalid, null is missing', () {
      expect(data.get('list').mapOf<int, int>().orNull, isNull);
      expect(
        () => data.get('list').mapOf<int, int>().required,
        fails('list', startsWith('expected a JSON object, got List')),
      );
      expect(data.get('nope').mapOf<int, int>().isAbsent, isTrue);
    });

    test('keeps the path and raw', () {
      final UrdumeValue<Map<int, int>> v = data.get('user').mapOf<int, int>();
      expect(v.path, 'user');
      expect(v.raw, same(data['user']));
    });

    test('enum keys work with registerEnum', () {
      Urdume.registerEnum(_Role.values);
      final Map<_Role, bool> got = UrdumeValue<dynamic>(<String, dynamic>{
        'admin': true,
        'guest': false,
        'member': 'true',
      }).mapOf<_Role, bool>().required;
      expect(got, <_Role, bool>{_Role.admin: true, _Role.member: true});
    });
  });

  group('errors', () {
    setUp(() {
      Urdume.registerModel<Member>(Member.fromJson, name: 'Member');
      Urdume.registerModel<Team>(Team.fromJson, name: 'Team');
    });

    test('missing: exact path, message and hint', () {
      final UrdumeException e = failureOf(
        () => <String, dynamic>{'a': 1}.get<String>('b').required,
      )!;
      expect(e.path, 'b');
      expect(
        e.message,
        'is missing, expected String (no key "b" in the object, which has "a")',
      );
      expect(e.hint, absentHint);
      expect(
        e.toString(),
        'UrdumeException at b: is missing, expected String '
        '(no key "b" in the object, which has "a")\nHint: $absentHint',
      );
    });

    test('null: exact path, message and hint', () {
      final UrdumeException e = failureOf(
        () => <String, dynamic>{'a': null}.get<String>('a').required,
      )!;
      expect(e.path, 'a');
      expect(e.message, 'is null, expected String');
      expect(e.hint, absentHint);
    });

    test('invalid: exact path and message, no hint', () {
      final UrdumeException e = failureOf(
        () => <String, dynamic>{'a': true}.get<String>('a').required,
      )!;
      expect(e.path, 'a');
      expect(e.message, 'expected String, got bool `true`');
      expect(e.hint, isNull);
      expect(e.toString(), 'UrdumeException at a: ${e.message}');
    });

    test('the message names every kind of JSON value', () {
      final Map<String, Object> kinds = <String, Object>{
        'String': 'abc',
        'bool': false,
        'List': <dynamic>[1],
        'Map': <String, dynamic>{'a': 1},
      };
      for (final MapEntry<String, Object> kind in kinds.entries) {
        expect(
          failureOf(() => UrdumeValue<int>(kind.value).required)!.message,
          'expected int, got ${kind.key} `${kind.value}`',
        );
      }
      expect(
        failureOf(() => UrdumeValue<String>(<dynamic>[]).required)!.message,
        'expected String, got List `[]`',
      );
      expect(
        failureOf(() => UrdumeValue<bool>(1.5).required)!.message,
        'expected bool, got double `1.5`',
      );
    });

    test('a long value is shortened to 60 characters', () {
      final String long = 'x' * 100;
      final String message = failureOf(
        () => <String, dynamic>{'a': long}.get<int>('a').required,
      )!.message;
      expect(message, 'expected int, got String `${'x' * 59}…`');
      final String list = failureOf(
        () => <String, dynamic>{
          'a': List<int>.generate(100, (i) => i),
        }.get<int>('a').required,
      )!.message;
      expect(list, startsWith('expected int, got List `[0, 1, 2, 3'));
      expect(list, endsWith('…`'));
      expect(list.length, lessThan(100));
    });

    test('a value of exactly 60 characters is not shortened', () {
      final String sixty = 'y' * 60;
      expect(
        failureOf(() => UrdumeValue<int>(sixty).required)!.message,
        'expected int, got String `$sixty`',
      );
      expect(
        failureOf(() => UrdumeValue<int>('${sixty}z').required)!.message,
        'expected int, got String `${'y' * 59}…`',
      );
    });

    test('a long key list is shortened too', () {
      final Map<String, dynamic> wide = <String, dynamic>{
        for (int i = 0; i < 50; i++) 'key$i': i,
      };
      final String message = failureOf(
        () => wide.get<int>('nope').required,
      )!.message;
      expect(message, contains('which has "key0", "key1"'));
      expect(message, endsWith('…)'));
    });

    test('a non-finite number is called out', () {
      final Map<String, dynamic> m = <String, dynamic>{
        'nan': double.nan,
        'inf': double.infinity,
      };
      expect(
        failureOf(() => m.get<double>('nan').required)!.message,
        'expected double, got double `NaN` (not a finite number)',
      );
      expect(
        failureOf(() => m.get<int>('inf').required)!.message,
        'expected int, got ${isWeb ? 'int' : 'double'} `Infinity` '
        '(not a finite number)',
      );
    });

    test('an unregistered type says how to register it', () {
      expect(
        failureOf(() => UrdumeValue<Boom>(1).required)!.message,
        'expected ${name<Boom>()}, got int `1` '
        '(no converter registered for ${name<Boom>()}; see Urdume.register)',
      );
    });

    test('a model failure points at the field inside it', () {
      final Map<String, dynamic> m = <String, dynamic>{
        'team': <String, dynamic>{
          'members': <dynamic>[
            <String, dynamic>{'name': 'Ana'},
            <String, dynamic>{'name': 5.5, 'x': 1},
            <String, dynamic>{'name': 'Cid'},
          ],
        },
        'noName': <String, dynamic>{
          'members': <dynamic>[
            <String, dynamic>{'name': 'Ana'},
            <String, dynamic>{'age': 1},
          ],
        },
        'nullName': <String, dynamic>{
          'members': <dynamic>[
            <String, dynamic>{'name': null},
          ],
        },
        'notList': <String, dynamic>{'members': 'x'},
        'noMembers': <String, dynamic>{},
        'badItem': <String, dynamic>{
          'members': <dynamic>[1],
        },
      };
      // 5.5 is a number, so a String accepts it.
      expect(m.get<Team>('team').required.members.length, 3);
      expect(
        () => m.get<Team>('noName').required,
        fails(
          'noName.members[1].name',
          startsWith(
            'is missing, expected String (no key "name" in the object, '
            'which has "age")',
          ),
        ),
      );
      expect(
        () => m.get<Team>('nullName').required,
        fails('nullName.members[0].name', 'is null, expected String'),
      );
      expect(
        () => m.get<Team>('notList').required,
        fails(
          'notList.members',
          startsWith('expected List<Member>, got String'),
        ),
      );
      expect(
        () => m.get<Team>('noMembers').required,
        fails(
          'noMembers.members',
          startsWith('is missing, expected List<Member>'),
        ),
      );
      expect(
        () => m.get<Team>('badItem').required,
        fails('badItem.members[0]', startsWith('expected Member, got int `1`')),
      );
    });

    test('a failed list names the first broken item', () {
      final Map<String, dynamic> m = <String, dynamic>{
        'members': <dynamic>[
          <String, dynamic>{'name': 'Ana'},
          <String, dynamic>{'age': 1},
          <String, dynamic>{'age': 2},
        ],
      };
      final UrdumeException e = failureOf(
        () => m.get<List<Member>>('members').required,
      )!;
      expect(e.path, 'members[1].name');
      expect(e.message, startsWith('is missing, expected String'));
    });

    test('optional on an invalid model throws the same exception', () {
      final Map<String, dynamic> m = <String, dynamic>{
        'members': <dynamic>[
          <String, dynamic>{'age': 1},
        ],
      };
      final UrdumeException viaRequired = failureOf(
        () => m.get<List<Member>>('members').required,
      )!;
      final UrdumeException viaOptional = failureOf(
        () => m.get<List<Member>>('members').optional,
      )!;
      expect(viaOptional.path, viaRequired.path);
      expect(viaOptional.message, viaRequired.message);
      expect(viaOptional.path, 'members[0].name');
    });

    test('a nested failure through items names the inner field', () {
      final Map<String, dynamic> m = <String, dynamic>{
        'members': <dynamic>[
          <String, dynamic>{'name': 'Ana'},
          <String, dynamic>{'age': 1},
        ],
      };
      final List<UrdumeFailure> seen = <UrdumeFailure>[];
      Urdume.onFailure = seen.add;
      expect(
        m.get('members').items<Member>().required.map((x) => x.name),
        <String>['Ana'],
      );
      expect(seen.single.path, 'members[1]');
      expect(seen.single.error.path, 'members[1].name');
      expect(seen.single.key, 1);
      expect(seen.single.operation, UrdumeOperation.items);
    });

    test('maps and nested lists keep the full path', () {
      final Map<String, dynamic> m = <String, dynamic>{
        'byTeam': <String, dynamic>{
          't1': <dynamic>[
            <String, dynamic>{'name': 'a'},
            <String, dynamic>{'name': null},
          ],
        },
        'grid': <dynamic>[
          <dynamic>[1, 2],
          <dynamic>[3, 'x'],
        ],
      };
      expect(
        () => m.get<Map<String, List<Member>>>('byTeam').required,
        fails('byTeam.t1[1].name', 'is null, expected String'),
      );
      expect(
        () => m.get<List<List<int>>>('grid').required,
        fails('grid[1][1]', 'expected int, got String `x`'),
      );
      expect(
        () => m.get<List<List<int>>>('byTeam').required,
        fails('byTeam', startsWith('expected List<List<int>>, got Map')),
      );
    });

    test('invalid JSON is at the root with the offset', () {
      final UrdumeException e = failureOf(
        () => '{"a":'.decode.get<int>('a').required,
      )!;
      expect(e.path, '');
      expect(e.message, startsWith('invalid JSON: '));
      if (!isWeb) expect(e.message, contains('(offset '));
      expect(
        e.toString(),
        startsWith('UrdumeException at <root>: invalid JSON'),
      );
    });

    test('invalid JSON from bytes follows the chain too', () {
      final Uint8List bytes = Uint8List.fromList(<int>[0x7B, 0x22]);
      final UrdumeException e = failureOf(
        () => bytes.decodeJson().get<int>('a').required,
      )!;
      expect(e.message, startsWith('invalid JSON'));
    });
  });

  group('TypeError from a model', () {
    setUp(() => Urdume.registerModel<Person>(Person.fromJson, name: 'Person'));

    final Map<String, dynamic> m = <String, dynamic>{
      'ok': <String, dynamic>{'age': 3},
      'bad': <String, dynamic>{'age': 'x'},
      'missing': <String, dynamic>{},
      'list': <dynamic>[
        <String, dynamic>{'age': 1},
        <String, dynamic>{'age': 'x'},
        <String, dynamic>{'age': 3},
      ],
      'map': <String, dynamic>{
        'a': <String, dynamic>{'age': 1},
        'b': <String, dynamic>{'age': 'x'},
      },
    };

    test('never escapes orNull, or and orElse', () {
      expect(m.get<Person>('bad').orNull, isNull);
      expect(m.get<Person>('bad').or(const Person(0)).age, 0);
      expect(m.get<Person>('bad').orElse(() => const Person(1)).age, 1);
      expect(m.get<Person>('missing').orNull, isNull);
      expect(m.get<Person>('ok').orNull!.age, 3);
    });

    test('never escapes the lists and maps of it', () {
      expect(m.get<List<Person>>('list').orNull, isNull);
      expect(m.get<List<Person>>('list').or(const <Person>[]), isEmpty);
      expect(m.get<Map<String, Person>>('map').orNull, isNull);
      expect(m.get('list').items<Person>().required.map((p) => p.age), [1, 3]);
      expect(m.get('map').entries<Person>().required.keys, ['a']);
      expect(m.get('map').mapOf<String, Person>().required.keys, ['a']);
      expect(m.get<Person?>('bad').orNull, isNull);
    });

    test('becomes an UrdumeException on required and optional', () {
      for (final Object? Function() read in <Object? Function()>[
        () => m.get<Person>('bad').required,
        () => m.get<Person>('bad').optional,
      ]) {
        final UrdumeException e = failureOf(read)!;
        expect(e.path, 'bad');
        expect(
          e.message,
          startsWith('expected Person, got Map `{age: x}`, threw '),
        );
        expect(e.hint, isNull);
      }
    });

    test('a missing field behind a model is still just invalid', () {
      final UrdumeException e = failureOf(
        () => m.get<Person>('missing').required,
      )!;
      expect(e.path, 'missing');
      expect(e.message, startsWith('expected Person, got Map `{}`, threw '));
    });

    test('in a list, required says which item broke', () {
      final UrdumeException e = failureOf(
        () => m.get<List<Person>>('list').required,
      )!;
      expect(e.path, 'list[1]');
      expect(
        e.message,
        startsWith('expected Person, got Map `{age: x}`, threw '),
      );
      final UrdumeException inMap = failureOf(
        () => m.get<Map<String, Person>>('map').required,
      )!;
      expect(inMap.path, 'map.b');
    });

    test('parse keeps working after a failed model', () {
      expect(m.get<Person>('bad').parse((p) => p.age).orNull, isNull);
      expect(
        failureOf(
          () => m.get<Person>('bad').parse((p) => p.age).required,
        )!.message,
        startsWith('expected Person, got Map'),
      );
    });

    test('other Errors escape every read', () {
      Urdume.registerModel<Boom>(
        (json) => throw StateError('broken fromJson'),
        name: 'Boom',
      );
      final Map<String, dynamic> raw = <String, dynamic>{
        'b': <String, dynamic>{},
        'l': <dynamic>[<String, dynamic>{}],
        'e': <String, dynamic>{'x': <String, dynamic>{}},
      };
      expect(() => raw.get<Boom>('b'), throwsStateError);
      expect(() => raw.get<Boom>('b').orNull, throwsStateError);
      expect(() => raw.get<List<Boom>>('l'), throwsStateError);
      expect(() => raw.get('l').items<Boom>(), throwsStateError);
      expect(() => raw.get('e').entries<Boom>(), throwsStateError);
      expect(() => raw.get('b').to<Boom>(), throwsStateError);
      expect(() => UrdumeValue<Boom>(<String, dynamic>{}), throwsStateError);
    });

    test('other Errors escape with a listener too', () {
      Urdume.onFailure = (_) {};
      Urdume.registerModel<Boom>(
        (json) => throw RangeError('broken fromJson'),
        name: 'Boom',
        replace: true,
      );
      expect(
        () => <String, dynamic>{'b': <String, dynamic>{}}.get<Boom>('b'),
        throwsA(isA<RangeError>()),
      );
    });

    test('a converter that throws an Exception reads as invalid', () {
      Urdume.register<Boom>(
        (raw) => throw const FormatException('nope'),
        name: 'Boom',
      );
      expect(UrdumeValue<Boom>(1).orNull, isNull);
      expect(
        failureOf(() => UrdumeValue<Boom>(1).required)!.message,
        'expected Boom, got int `1`, threw FormatException: nope',
      );
    });
  });

  group('a failed conversion runs the converter once', () {
    late int calls;
    final Map<String, dynamic> m = <String, dynamic>{
      'bad': 'x',
      'ok': 1,
      'list': <dynamic>[1, 'x', 'y'],
      'map': <String, dynamic>{'a': 'x', 'b': 1},
    };

    // Each source of failure: returning null, throwing an Exception, and
    // throwing a TypeError.
    final Map<String, Counted? Function(Object raw)> failing =
        <String, Counted? Function(Object raw)>{
          'null': (raw) => raw == 1 ? Counted(1) : null,
          'exception': (raw) =>
              raw == 1 ? Counted(1) : throw const FormatException('bad'),
          'type error': (raw) => Counted(raw as int),
        };

    for (final MapEntry<String, Counted? Function(Object)> source
        in failing.entries) {
      for (final bool listening in <bool>[false, true]) {
        group('${source.key}, listener: $listening', () {
          setUp(() {
            calls = 0;
            Urdume.register<Counted>((raw) {
              calls++;
              return source.value(raw);
            }, name: 'Counted');
            if (listening) Urdume.onFailure = (_) {};
          });

          test('required', () {
            expect(
              () => m.get<Counted>('bad').required,
              throwsA(isA<UrdumeException>()),
            );
            expect(calls, 1);
          });

          test('optional', () {
            expect(
              () => m.get<Counted>('bad').optional,
              throwsA(isA<UrdumeException>()),
            );
            expect(calls, 1);
          });

          test('orNull, or and orElse', () {
            expect(m.get<Counted>('bad').orNull, isNull);
            expect(calls, 1);
            expect(m.get<Counted>('bad').or(Counted(0)).n, 0);
            expect(calls, 2);
            expect(m.get<Counted>('bad').orElse(() => Counted(0)).n, 0);
            expect(calls, 3);
          });

          test('a valid value is converted once', () {
            expect(m.get<Counted>('ok').required.n, 1);
            expect(calls, 1);
            expect(m.get<Counted>('ok').orNull!.n, 1);
            expect(calls, 2);
          });

          test('items', () {
            expect(m.get('list').items<Counted>().required.length, 1);
            expect(calls, 3, reason: 'one per item');
          });

          test('entries and mapOf', () {
            expect(m.get('map').entries<Counted>().required.length, 1);
            expect(calls, 2, reason: 'one per entry');
            calls = 0;
            expect(m.get('map').mapOf<String, Counted>().required.length, 1);
            expect(calls, 2);
          });

          test('all-or-nothing list and map', () {
            expect(
              () => m.get<List<Counted>>('list').required,
              throwsA(isA<UrdumeException>()),
            );
            expect(calls, 2, reason: 'stops at the first broken item');
            calls = 0;
            expect(m.get<List<Counted>>('list').orNull, isNull);
            expect(calls, 2);
          });
        });
      }
    }

    test('the same holds for a model whose fromJson throws a TypeError', () {
      int fromJsonCalls = 0;
      Urdume.onFailure = (_) {};
      Urdume.registerModel<Person>((json) {
        fromJsonCalls++;
        return Person.fromJson(json);
      }, name: 'Person');
      final Map<String, dynamic> p = <String, dynamic>{
        'bad': <String, dynamic>{'age': 'x'},
        'list': <dynamic>[
          <String, dynamic>{'age': 'x'},
          <String, dynamic>{'age': 'y'},
        ],
      };
      expect(p.get<Person>('bad').orNull, isNull);
      expect(fromJsonCalls, 1);
      expect(
        () => p.get<Person>('bad').required,
        throwsA(isA<UrdumeException>()),
      );
      expect(fromJsonCalls, 2);
      expect(p.get('list').items<Person>().required, isEmpty);
      expect(fromJsonCalls, 4);
    });

    test('a model that reads with required inside runs once', () {
      int fromJsonCalls = 0;
      Urdume.onFailure = (_) {};
      Urdume.registerModel<Member>((json) {
        fromJsonCalls++;
        return Member.fromJson(json);
      }, name: 'Member');
      final Map<String, dynamic> t = <String, dynamic>{
        'm': <String, dynamic>{'age': 1},
      };
      expect(
        () => t.get<Member>('m').required,
        fails('m.name', startsWith('is missing, expected String')),
      );
      expect(fromJsonCalls, 1);
    });
  });

  group('observer', () {
    late List<UrdumeFailure> seen;

    setUp(() {
      seen = <UrdumeFailure>[];
      Urdume.onFailure = seen.add;
    });

    // The five terminals, each as (name, operation, fallback it returns).
    final List<
      ({
        String name,
        UrdumeOperation operation,
        Object? fallback,
        Object? Function(UrdumeValue<int> v) read,
      })
    >
    terminals =
        <
          ({
            String name,
            UrdumeOperation operation,
            Object? fallback,
            Object? Function(UrdumeValue<int> v) read,
          })
        >[
          (
            name: 'orNull',
            operation: UrdumeOperation.orNull,
            fallback: null,
            read: (v) => v.orNull,
          ),
          (
            name: 'or',
            operation: UrdumeOperation.or,
            fallback: 7,
            read: (v) => v.or(7),
          ),
          (
            name: 'orElse',
            operation: UrdumeOperation.orElse,
            fallback: 8,
            read: (v) => v.orElse(() => 8),
          ),
          (
            name: 'optional',
            operation: UrdumeOperation.optional,
            fallback: null,
            read: (v) => v.optional,
          ),
          (
            name: 'required',
            operation: UrdumeOperation.required,
            fallback: null,
            read: (v) => v.required,
          ),
        ];

    final List<
      ({
        String label,
        UrdumeValue<int> Function() read,
        String path,
        Object? key,
        Object? raw,
        bool present,
        String message,
      })
    >
    reads =
        <
          ({
            String label,
            UrdumeValue<int> Function() read,
            String path,
            Object? key,
            Object? raw,
            bool present,
            String message,
          })
        >[
          (
            label: 'invalid',
            read: () => data.get<int>('str'),
            path: 'str',
            key: 'str',
            raw: 'abc',
            present: true,
            message: 'expected int, got String `abc`',
          ),
          (
            label: 'invalid nested',
            read: () => data.get('user').get<int>('age'),
            path: 'user.age',
            key: 'age',
            raw: 'x',
            present: true,
            message: 'expected int, got String `x`',
          ),
          (
            label: 'invalid in a list',
            read: () => data.get('user').get('list').at<int>(1),
            path: 'user.list[1]',
            key: 1,
            raw: 'x',
            present: true,
            message: 'expected int, got String `x`',
          ),
          (
            label: 'invalid by getPath',
            read: () => data.getPath<int>('user.list[1]'),
            path: 'user.list[1]',
            key: 1,
            raw: 'x',
            present: true,
            message: 'expected int, got String `x`',
          ),
          (
            label: 'missing',
            read: () => data.get<int>('nope'),
            path: 'nope',
            key: 'nope',
            raw: null,
            present: false,
            message: 'is missing, expected int (no key "nope" in the object',
          ),
          (
            label: 'missing deep',
            read: () => data.get('user').at(3).get<int>('q'),
            path: 'user[3].q',
            key: 'q',
            raw: null,
            present: false,
            message:
                'is missing, expected int '
                '(user is a JSON object, not a JSON array)',
          ),
          (
            label: 'null',
            read: () => data.get<int>('nil'),
            path: 'nil',
            key: 'nil',
            raw: null,
            present: false,
            message: 'is null, expected int',
          ),
        ];

    for (final read in reads) {
      for (final terminal in terminals) {
        final bool reported = read.present || terminal.name == 'required';
        test('${read.label} read with ${terminal.name}', () {
          try {
            terminal.read(read.read());
          } on UrdumeException {
            // required and optional throw.
          }
          if (!reported) {
            expect(seen, isEmpty);
            return;
          }
          expect(seen, hasLength(1));
          final UrdumeFailure f = seen.single;
          expect(f.operation, terminal.operation);
          expect(f.path, read.path);
          expect(f.key, read.key);
          expect(f.raw, read.raw);
          expect(f.type, int);
          expect(f.error.path, read.path);
          expect(f.error.message, startsWith(read.message));
          expect(f.fallback, terminal.fallback);
          expect(
            f.willThrow,
            terminal.name == 'optional' || terminal.name == 'required',
          );
          expect(
            f.error.hint,
            read.present ? isNull : absentHint,
            reason: 'only required on a missing value sets the hint',
          );
        });
      }
    }

    test('what is reported is what required throws', () {
      for (final read in reads) {
        seen.clear();
        final UrdumeException thrown = failureOf(() => read.read().required)!;
        expect(seen.single.error.toString(), thrown.toString());
      }
    });

    test('a nullable required on JSON null reports nothing', () {
      expect(data.get<int?>('nil').required, isNull);
      expect(seen, isEmpty);
    });

    test('the root reports an empty path and a null key', () {
      UrdumeValue<int>('x').orNull;
      expect(seen.single.path, '');
      expect(seen.single.key, isNull);
      expect(seen.single.raw, 'x');
      expect(
        seen.single.toString(),
        startsWith('UrdumeFailure(orNull) at <root>'),
      );
    });

    test('values from a failed source report the invalid JSON', () {
      final UrdumeValue<dynamic> bad = '{oops'.decode;
      bad.get<int>('a').orNull;
      bad.get('a').at<int>(0).or(1);
      bad.getPath<int>('a.b').orElse(() => 2);
      expect(seen.map((f) => f.operation), <UrdumeOperation>[
        UrdumeOperation.orNull,
        UrdumeOperation.or,
        UrdumeOperation.orElse,
      ]);
      expect(seen.map((f) => f.path), <String>['a', 'a[0]', 'a.b']);
      expect(seen.map((f) => f.raw), everyElement(isNull));
      expect(
        seen.map((f) => f.error.message),
        everyElement(startsWith('invalid JSON')),
      );
      expect(seen.map((f) => f.error.path), everyElement(''));
      expect(seen.map((f) => f.fallback), <Object?>[null, 1, 2]);
    });

    test('a failed parse and a rejected where are reported', () {
      data.get<int>('age').parse<String>((a) => null).orNull;
      data
          .get<int>('age')
          .parse<String>((a) => throw const FormatException('x'))
          .or('d');
      data.get<int>('age').where((a) => false, reason: 'no').orNull;
      expect(seen.map((f) => f.path), everyElement('age'));
      expect(seen.map((f) => f.raw), everyElement(30));
      expect(seen.map((f) => f.type), <Type>[String, String, int]);
      expect(seen[0].error.message, 'could not be parsed into String');
      expect(
        seen[1].error.message,
        'could not be parsed into String, threw FormatException: x',
      );
      expect(seen[1].fallback, 'd');
      expect(seen[2].error.message, 'failed validation: no');
    });

    test('a read that is never finished reports nothing', () {
      data.get<int>('str');
      data.get('user').get<int>('age').to<String>();
      data.get<int>('nope').where((a) => true);
      expect(seen, isEmpty);
    });

    test('items reports each skipped element', () {
      final List<int> got = data.get('user').get('list').items<int>().required;
      expect(got, <int>[1]);
      expect(seen, hasLength(2));
      expect(seen[0].operation, UrdumeOperation.items);
      expect(seen[0].path, 'user.list[1]');
      expect(seen[0].key, 1);
      expect(seen[0].raw, 'x');
      expect(seen[0].type, int);
      expect(seen[0].error.message, 'expected int, got String `x`');
      expect(seen[0].error.hint, isNull);
      expect(seen[0].willThrow, isFalse);
      expect(seen[0].fallback, isNull);
      expect(seen[1].path, 'user.list[2]');
      expect(seen[1].raw, isNull);
      expect(seen[1].error.message, 'is null, expected int');
    });

    test('items of a nullable type reports only what really failed', () {
      expect(data.get('user').get('list').items<int?>().required, <int?>[
        1,
        null,
      ]);
      expect(seen.map((f) => f.path), <String>['user.list[1]']);
    });

    test('entries and mapOf report entries and keys they skip', () {
      final UrdumeValue<dynamic> m = UrdumeValue<dynamic>(<String, dynamic>{
        '1': 'a',
        'x': 'b',
        '3': null,
        '4': <dynamic>[],
      }).get('m');
      expect(m.orNull, isNull);
      seen.clear();
      final UrdumeValue<dynamic> root = UrdumeValue<dynamic>(<String, dynamic>{
        'm': <String, dynamic>{'1': 5, 'x': 6, '3': null, '4': <dynamic>[]},
      });
      expect(root.get('m').entries<int>().required, <String, int>{
        '1': 5,
        'x': 6,
      });
      expect(
        seen.map((f) => f.operation),
        everyElement(UrdumeOperation.entries),
      );
      expect(seen.map((f) => f.path), <String>['m.3', 'm.4']);
      expect(seen.map((f) => f.key), <String>['3', '4']);
      seen.clear();
      expect(root.get('m').mapOf<int, int>().required, <int, int>{1: 5});
      expect(seen.map((f) => f.operation), everyElement(UrdumeOperation.mapOf));
      expect(seen.map((f) => f.path), <String>['m.x', 'm.3', 'm.4']);
      expect(seen[0].type, int);
      expect(seen[0].raw, 6);
      expect(seen[0].error.message, 'skipped, the key is not a valid int');
      expect(seen[1].error.message, 'is null, expected int');
      expect(seen[2].error.message, startsWith('expected int, got List'));
    });

    test('readers report why they skipped', () {
      final UrdumeValue<dynamic> v = UrdumeValue<dynamic>(<dynamic>[
        <String, dynamic>{'n': 1},
        <String, dynamic>{'n': 'x'},
        <String, dynamic>{'m': 1},
        'oops',
        2,
      ]);
      final List<int> got = v.items<int>((e) {
        if (e.raw == 2) throw const FormatException('two');
        if (e.raw == 'oops') return null;
        return e.get<int>('n').required;
      }).required;
      expect(got, <int>[1]);
      expect(seen.map((f) => f.path), <String>['[1]', '[2]', '[3]', '[4]']);
      expect(seen.map((f) => f.operation), everyElement(UrdumeOperation.items));
      expect(seen.map((f) => f.key), <Object>[1, 2, 3, 4]);
      expect(seen.map((f) => f.error.path), <String>[
        '[1].n',
        '[2].n',
        '[3]',
        '[4]',
      ]);
      expect(seen[0].error.message, 'expected int, got String `x`');
      expect(seen[1].error.message, startsWith('is missing, expected int'));
      expect(seen[2].error.message, 'skipped, the reader returned null');
      expect(
        seen[3].error.message,
        'skipped, the reader threw FormatException: two',
      );
      expect(seen.map((f) => f.type), everyElement(int));
    });

    test('reads inside a reader are not reported on their own', () {
      UrdumeValue<dynamic>(<dynamic>[<String, dynamic>{}]).items<String>((e) {
        e.get<int>('a').orNull;
        e.get<int>('b').or(1);
        return e.get<String>('c').required;
      }).orNull;
      expect(seen, hasLength(1));
      expect(seen.single.operation, UrdumeOperation.items);
    });

    test('reads inside fromJson are reported once, by the outer read', () {
      Urdume.registerModel<Member>(Member.fromJson, name: 'Member');
      expect(
        <String, dynamic>{'m': <String, dynamic>{}}.get<Member>('m').orNull,
        isNull,
      );
      expect(seen, hasLength(1));
      expect(seen.single.operation, UrdumeOperation.orNull);
      expect(seen.single.path, 'm');
      expect(seen.single.type, Member);
      expect(seen.single.error.path, 'm.name');
      seen.clear();
      expect(
        () => <String, dynamic>{
          'm': <String, dynamic>{},
        }.get<Member>('m').required,
        throwsA(isA<UrdumeException>()),
      );
      expect(seen, hasLength(1));
      expect(seen.single.operation, UrdumeOperation.required);
    });

    test('a TypeError in a model is reported with what it threw', () {
      Urdume.registerModel<Person>(Person.fromJson, name: 'Person');
      expect(
        <String, dynamic>{
          'p': <String, dynamic>{'age': 'x'},
        }.get<Person>('p').orNull,
        isNull,
      );
      expect(
        seen.single.error.message,
        startsWith('expected Person, got Map `{age: x}`, threw '),
      );
      expect(seen.single.raw, <String, dynamic>{'age': 'x'});
      expect(seen.single.type, Person);
    });

    test('a listener that throws reaches the read', () {
      Urdume.onFailure = (_) => throw StateError('listener');
      expect(() => data.get<int>('str').orNull, throwsStateError);
      expect(() => data.get<int>('str').required, throwsStateError);
      expect(() => data.get('user').get('list').items<int>(), throwsStateError);
      expect(data.get<int>('nope').orNull, isNull, reason: 'nothing to report');
    });

    test('without a listener nothing is built or reported', () {
      Urdume.onFailure = null;
      expect(data.get<int>('str').orNull, isNull);
      expect(data.get('user').get('list').items<int>().required, <int>[1]);
      expect(seen, isEmpty);
    });

    test('a listener that reads values does not report recursively', () {
      Urdume.onFailure = (f) {
        seen.add(f);
        data.get<int>('str').orNull;
      };
      data.get<int>('str').orNull;
      expect(seen, hasLength(1));
    });
  });

  group('redactValues', () {
    setUp(() => Urdume.redactValues = true);

    test('every message hides the value and keeps path and type', () {
      final Map<String, dynamic> m = <String, dynamic>{
        'email': secret,
        'list': <dynamic>[secret],
        'user': <String, dynamic>{'email': secret, 'name': secret},
      };
      expect(
        failureOf(() => m.get<int>('email').required)!.toString(),
        'UrdumeException at email: expected int, got String $hiddenText',
      );
      expect(
        failureOf(() => m.get<int>('user').required)!.message,
        'expected int, got Map $hiddenText',
      );
      expect(
        failureOf(() => m.get('list').at<int>(0).required)!.message,
        'expected int, got String $hiddenText',
      );
      expect(
        failureOf(() => m.get<List<int>>('list').required)!.message,
        'expected int, got String $hiddenText',
      );
      expect(
        failureOf(() => m.get('user').get<int>('zz').required)!.message,
        'is missing, expected int (no key "zz" in user, which has 2 keys)',
      );
      expect(
        failureOf(() => m.get<int>('zz').required)!.message,
        'is missing, expected int (no key "zz" in the object, which has 3 keys)',
      );
      expect(
        failureOf(
          () => <String, dynamic>{'a': 1}.get<int>('zz').required,
        )!.message,
        'is missing, expected int (no key "zz" in the object, which has 1 key)',
      );
      expect(
        failureOf(() => m.getAny<int>(['p', 'q']).required)!.message,
        'is missing, expected int (none of "p", "q" in the object, which has 3 keys)',
      );
    });

    test('null, missing and index messages are unchanged', () {
      expect(
        failureOf(
          () => <String, dynamic>{'a': null}.get<int>('a').required,
        )!.message,
        'is null, expected int',
      );
      expect(
        failureOf(() => data.get('list').at<int>(9).required)!.message,
        'is missing, expected int (no index 9 in list, which has 4 items)',
      );
      expect(
        failureOf(() => data.get('str').get<int>('x').required)!.message,
        'is missing, expected int (str is a string, not a JSON object)',
      );
    });

    test('long values need no shortening, they are hidden', () {
      expect(
        failureOf(() => UrdumeValue<int>('x' * 100).required)!.message,
        'expected int, got String $hiddenText',
      );
    });

    test('text written by other code is left out', () {
      final UrdumeValue<int> parsed = <String, dynamic>{
        'a': secret,
      }.get<String>('a').parse<int>((v) => throw FormatException(v));
      final String message = failureOf(() => parsed.required)!.message;
      expect(message, startsWith('could not be parsed into int, threw '));
      expect(message, isNot(contains(secret)));
      Urdume.register<Boom>(
        (raw) => throw FormatException('bad $raw'),
        name: 'Boom',
      );
      final String viaConverter = failureOf(
        () => UrdumeValue<Boom>(secret).required,
      )!.message;
      expect(
        viaConverter,
        startsWith('expected Boom, got String $hiddenText, threw '),
      );
      expect(viaConverter, isNot(contains(secret)));
    });

    test('invalid JSON keeps only the offset', () {
      final UrdumeException e = failureOf(
        () => '{"a": $secret}'.decode.get<int>('a').required,
      )!;
      expect(e.message, matches(RegExp(r'^invalid JSON( \(offset \d+\))?$')));
      expect(e.message, isNot(contains(secret)));
    });

    test('a decimal read as int only hides the number', () {
      final String message = failureOf(
        () => <String, dynamic>{'q': 4.9}.get<int>('q').required,
      )!.message;
      expect(
        message,
        'expected int, got double $hiddenText (use truncated or rounded)',
      );
    });

    test('a nested failure keeps its path and hides its value', () {
      Urdume.registerModel<Member>(Member.fromJson, name: 'Member');
      final UrdumeException e = failureOf(
        () => <String, dynamic>{
          'members': <dynamic>[
            <String, dynamic>{
              'name': <dynamic>[secret],
            },
          ],
        }.get<List<Member>>('members').required,
      )!;
      expect(e.path, 'members[0].name');
      expect(e.message, 'expected String, got List $hiddenText');
    });

    test('the listener still gets the raw value', () {
      final List<UrdumeFailure> seen = <UrdumeFailure>[];
      Urdume.onFailure = seen.add;
      <String, dynamic>{'a': secret}.get<int>('a').orNull;
      expect(seen.single.raw, secret);
      expect(seen.single.error.message, isNot(contains(secret)));
    });

    test('where reasons and registered names are yours, so they stay', () {
      expect(
        failureOf(
          () => data
              .get<int>('age')
              .where((a) => false, reason: 'too old')
              .required,
        )!.message,
        'failed validation: too old',
      );
    });

    test('turning it off shows values again', () {
      Urdume.redactValues = false;
      expect(
        failureOf(() => UrdumeValue<int>(secret).required)!.message,
        'expected int, got String `$secret`',
      );
    });
  });

  group('redactKeys', () {
    final List<({String label, RedactKey rule, String hit, String miss})>
    rules = <({String label, RedactKey rule, String hit, String miss})>[
      (label: 'exact', rule: RedactKey('cpf'), hit: 'CPF', miss: 'cpfs'),
      (
        label: 'exact, case sensitive',
        rule: RedactKey('cpf', ignoreCase: false),
        hit: 'cpf',
        miss: 'CPF',
      ),
      (
        label: 'contains',
        rule: RedactKey.contains('mail'),
        hit: 'userEmail',
        miss: 'name',
      ),
      (
        label: 'contains, case sensitive',
        rule: RedactKey.contains('mail', ignoreCase: false),
        hit: 'e_mail',
        miss: 'EMAIL',
      ),
      (
        label: 'startsWith',
        rule: RedactKey.startsWith('card'),
        hit: 'CardNumber',
        miss: 'mycard',
      ),
      (
        label: 'startsWith, case sensitive',
        rule: RedactKey.startsWith('card', ignoreCase: false),
        hit: 'cardNumber',
        miss: 'CardNumber',
      ),
      (
        label: 'endsWith',
        rule: RedactKey.endsWith('token'),
        hit: 'accessTOKEN',
        miss: 'tokens',
      ),
      (
        label: 'endsWith, case sensitive',
        rule: RedactKey.endsWith('token', ignoreCase: false),
        hit: 'accesstoken',
        miss: 'accessTOKEN',
      ),
      (
        label: 'regex',
        rule: RedactKey.regex(r'^(cpf|cnpj)$'),
        hit: 'CNPJ',
        miss: 'cnpjs',
      ),
      (
        label: 'regex, case sensitive',
        rule: RedactKey.regex(r'^(cpf|cnpj)$', ignoreCase: false),
        hit: 'cnpj',
        miss: 'CNPJ',
      ),
      (
        label: 'regex anywhere',
        rule: RedactKey.regex('doc'),
        hit: 'myDocument',
        miss: 'dco',
      ),
      (
        label: 'where',
        rule: RedactKey.where((key) => key.length == 11),
        hit: 'elevenchars',
        miss: 'tenchars10',
      ),
    ];

    // Each way of reading `secret` through key `k`: whether the message
    // quotes the value when it is not hidden, and whether it shows the
    // marker when it is.
    final Map<
      String,
      ({String Function(String k) run, bool quotes, bool marks})
    >
    kinds =
        <String, ({String Function(String k) run, bool quotes, bool marks})>{
          'mismatch': (
            run: (k) => failureOf(
              () => <String, dynamic>{k: secret}.get<int>(k).required,
            )!.toString(),
            quotes: true,
            marks: true,
          ),
          'nested key': (
            run: (k) => failureOf(
              () => <String, dynamic>{
                'outer': <String, dynamic>{k: secret},
              }.get('outer').get<int>(k).required,
            )!.toString(),
            quotes: true,
            marks: true,
          ),
          'getPath': (
            run: (k) => failureOf(
              () => <String, dynamic>{
                'outer': <String, dynamic>{k: secret},
              }.getPath<int>('outer.$k').required,
            )!.toString(),
            quotes: true,
            marks: true,
          ),
          'child of the key': (
            run: (k) => failureOf(
              () => <String, dynamic>{
                k: <String, dynamic>{'inner': secret},
              }.get(k).get<int>('inner').required,
            )!.toString(),
            quotes: true,
            marks: true,
          ),
          'index under the key': (
            run: (k) => failureOf(
              () => <String, dynamic>{
                k: <dynamic>[secret],
              }.get(k).at<int>(0).required,
            )!.toString(),
            quotes: true,
            marks: true,
          ),
          'all-or-nothing list': (
            run: (k) => failureOf(
              () => <String, dynamic>{
                k: <dynamic>[secret],
              }.get<List<int>>(k).required,
            )!.toString(),
            quotes: true,
            marks: true,
          ),
          'thrown text': (
            run: (k) => failureOf(
              () => <String, dynamic>{k: secret}
                  .get<String>(k)
                  .parse<int>((v) => throw FormatException(v))
                  .required,
            )!.toString(),
            quotes: false,
            marks: false,
          ),
        };

    for (final rule in rules) {
      group(rule.label, () {
        setUp(() => Urdume.redactKeys = <RedactKey>[rule.rule]);

        for (final MapEntry<
              String,
              ({String Function(String) run, bool quotes, bool marks})
            >
            kind
            in kinds.entries) {
          test('${kind.key}: a picked key hides the value', () {
            final String text = kind.value.run(rule.hit);
            expect(text, isNot(contains(secret)));
            if (kind.value.marks) expect(text, contains(hiddenText));
          });

          test('${kind.key}: another key keeps it', () {
            final String text = kind.value.run(rule.miss);
            expect(text.contains(secret), kind.value.quotes);
            expect(text, isNot(contains(hiddenText)));
          });
        }

        test('what an object or list holds is hidden in its preview', () {
          final String hiddenPreview = failureOf(
            () => <String, dynamic>{
              'user': <String, dynamic>{rule.hit: secret},
            }.get<int>('user').required,
          )!.message;
          expect(hiddenPreview, 'expected int, got Map $hiddenText');
          final String listPreview = failureOf(
            () => <String, dynamic>{
              'users': <dynamic>[
                <String, dynamic>{rule.hit: secret},
              ],
            }.get<int>('users').required,
          )!.message;
          expect(listPreview, 'expected int, got List $hiddenText');
          final String shownPreview = failureOf(
            () => <String, dynamic>{
              'user': <String, dynamic>{rule.miss: secret},
            }.get<int>('user').required,
          )!.message;
          expect(shownPreview, contains(secret));
        });

        test('the keys of a missing value are only counted under a pick', () {
          final String hidden = failureOf(
            () => <String, dynamic>{
              rule.hit: <String, dynamic>{'a': 1, 'b': 2},
            }.get(rule.hit).get<int>('zz').required,
          )!.message;
          expect(hidden, endsWith('which has 2 keys)'));
          final String shown = failureOf(
            () => <String, dynamic>{
              rule.miss: <String, dynamic>{'a': 1, 'b': 2},
            }.get(rule.miss).get<int>('zz').required,
          )!.message;
          expect(shown, endsWith('which has "a", "b")'));
        });

        test('the listener still gets the raw value', () {
          final List<UrdumeFailure> seen = <UrdumeFailure>[];
          Urdume.onFailure = seen.add;
          <String, dynamic>{rule.hit: secret}.get<int>(rule.hit).orNull;
          expect(seen.single.raw, secret);
          expect(seen.single.error.message, isNot(contains(secret)));
        });
      });
    }

    test('an invalid regex picks every key', () {
      Urdume.redactKeys = <RedactKey>[RedactKey.regex('(')];
      for (final String key in <String>['a', 'email', 'whatever', 'x y']) {
        for (final kind in kinds.values) {
          expect(kind.run(key), isNot(contains(secret)), reason: key);
        }
      }
    });

    test('a where that throws picks every key', () {
      Urdume.redactKeys = <RedactKey>[
        RedactKey.where((key) => throw const FormatException('boom')),
      ];
      for (final String key in <String>['a', 'email', 'whatever']) {
        for (final kind in kinds.values) {
          expect(kind.run(key), isNot(contains(secret)), reason: key);
        }
      }
    });

    test('several rules: any of them picks', () {
      Urdume.redactKeys = <RedactKey>[
        RedactKey('cpf'),
        RedactKey.contains('mail'),
        RedactKey.where((key) => key == 'zip'),
      ];
      for (final String key in <String>['cpf', 'userMail', 'zip']) {
        expect(
          kinds['mismatch']!.run(key),
          isNot(contains(secret)),
          reason: key,
        );
      }
      expect(kinds['mismatch']!.run('city'), contains(secret));
    });

    test('an empty set hides nothing and shows thrown text', () {
      Urdume.redactKeys = <RedactKey>[];
      expect(kinds['mismatch']!.run('email'), contains(secret));
      expect(kinds['thrown text']!.run('email'), contains(secret));
    });

    test('every rule is checked at every depth of the path', () {
      Urdume.redactKeys = <RedactKey>[RedactKey('card')];
      final Map<String, dynamic> order = <String, dynamic>{
        'order': <String, dynamic>{
          'card': <String, dynamic>{
            'number': secret,
            'history': <dynamic>[
              <String, dynamic>{'n': secret},
            ],
          },
          'total': 'abc',
        },
      };
      expect(
        failureOf(
          () => order.getPath<int>('order.card.number').required,
        )!.message,
        'expected int, got String $hiddenText',
      );
      expect(
        failureOf(
          () => order.getPath<int>('order.card.history[0].n').required,
        )!.message,
        'expected int, got String $hiddenText',
      );
      expect(
        failureOf(() => order.getPath<int>('order.total').required)!.message,
        'expected int, got String `abc`',
      );
    });

    test('a model reading under a picked key hides what it reads', () {
      Urdume.registerModel<Member>(Member.fromJson, name: 'Member');
      Urdume.redactKeys = <RedactKey>[RedactKey('card')];
      final UrdumeException e = failureOf(
        () => <String, dynamic>{
          'card': <String, dynamic>{
            'name': <dynamic>[secret],
          },
        }.get<Member>('card').required,
      )!;
      expect(e.path, 'card.name');
      expect(e.message, isNot(contains(secret)));
    });

    test('a reader under a picked key hides what it reads', () {
      Urdume.redactKeys = <RedactKey>[RedactKey('card')];
      final List<UrdumeFailure> seen = <UrdumeFailure>[];
      Urdume.onFailure = seen.add;
      UrdumeValue<dynamic>(<String, dynamic>{
        'card': <dynamic>[secret],
      }).get('card').items<int>((e) => e.get<int>('x').required).orNull;
      expect(seen.single.error.message, isNot(contains(secret)));
      expect(seen.single.raw, secret);
    });

    test('redactValues and redactKeys together hide everything', () {
      Urdume.redactValues = true;
      Urdume.redactKeys = <RedactKey>[RedactKey('card')];
      for (final String key in <String>['card', 'other']) {
        expect(
          kinds['mismatch']!.run(key),
          isNot(contains(secret)),
          reason: key,
        );
      }
    });

    test('invalid JSON loses the platform text under any rule', () {
      Urdume.redactKeys = <RedactKey>[RedactKey('card')];
      final UrdumeException e = failureOf(
        () => '{"a": $secret}'.decode.get<int>('a').required,
      )!;
      expect(e.message, matches(RegExp(r'^invalid JSON( \(offset \d+\))?$')));
    });

    test('reset puts everything back', () {
      Urdume.redactKeys = <RedactKey>[RedactKey('email')];
      Urdume.redactValues = true;
      Urdume.reset();
      expect(Urdume.redactKeys, isEmpty);
      expect(Urdume.redactValues, isFalse);
      expect(kinds['mismatch']!.run('email'), contains(secret));
    });

    test('toString names the rule', () {
      expect(RedactKey('cpf').toString(), 'RedactKey("cpf")');
      expect(
        RedactKey.contains('a', ignoreCase: false).toString(),
        'RedactKey.contains("a", ignoreCase: false)',
      );
      expect(RedactKey.where((key) => true).toString(), 'RedactKey.where');
    });

    test('matches tells the same as the messages do', () {
      for (final rule in rules) {
        expect(rule.rule.matches(rule.hit), isTrue, reason: rule.label);
        expect(rule.rule.matches(rule.miss), isFalse, reason: rule.label);
      }
      expect(RedactKey.regex('(').matches('anything'), isTrue);
    });
  });
}

enum _Role { admin, member }

final class Counted {
  const Counted(this.n);

  final int n;
}

/// A map whose lookups throw an [Exception].
final class _Throwing implements Map<dynamic, dynamic> {
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw const FormatException('no');
}
