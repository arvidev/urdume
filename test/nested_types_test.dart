import 'dart:convert';

import 'package:test/test.dart';
import 'package:urdume/urdume.dart';

import 'support/same_name.dart' as other;

enum Role { admin, guest }

final class User {
  const User(this.name);

  factory User.fromJson(Map<String, dynamic> json) =>
      User(json.get<String>('name').required);

  final String name;

  @override
  bool operator ==(Object other) => other is User && other.name == name;

  @override
  int get hashCode => name.hashCode;
}

final class Unknown {
  const Unknown();
}

/// The message of the exception `read` throws, with its path.
String errorOf(Object? Function() read) {
  try {
    read();
  } on UrdumeException catch (e) {
    return '${e.path}: ${e.message}';
  }
  fail('expected an UrdumeException');
}

/// The name of [T] as messages show it: release web builds minify names.
String name<T>() => '$T';

Map<String, dynamic> decode(String json) =>
    jsonDecode(json) as Map<String, dynamic>;

void main() {
  setUp(() {
    Urdume.reset();
    Urdume.registerModel(User.fromJson);
    Urdume.registerEnum(Role.values);
  });
  tearDown(Urdume.reset);

  group('lists of lists', () {
    final Map<String, dynamic> data = decode(
      '{"a": [[1, "2"], []], "b": [[1, null], null], "c": [[[["x"]]]]}',
    );

    test('two levels', () {
      final List<List<int>> value = data.get<List<List<int>>>('a').required;
      expect(value, [
        [1, 2],
        <int>[],
      ]);
      expect(value, isA<List<List<int>>>());
      expect(value.first, isA<List<int>>());
    });

    test('nullable at each level', () {
      expect(data.get<List<List<int?>?>>('b').required, [
        [1, null],
        null,
      ]);
      expect(
        errorOf(() => data.get<List<List<int?>>>('b').required),
        'b[1]: is null, expected List<int?>',
      );
      expect(
        errorOf(() => data.get<List<List<int>?>>('b').required),
        'b[0][1]: is null, expected int',
      );
      expect(
        errorOf(() => data.get<List<List<int>>>('b').required),
        'b[0][1]: is null, expected int',
      );
      expect(data.get<List<List<int>>?>('nope').optional, isNull);
      expect(data.get<List<List<int?>?>?>('b').required, isNotNull);
    });

    test('four levels, and the error points at the item', () {
      expect(data.get<List<List<List<List<String>>>>>('c').required, [
        [
          [
            ['x'],
          ],
        ],
      ]);
      expect(
        errorOf(() => data.get<List<List<List<List<int>>>>>('c').required),
        'c[0][0][0][0]: expected int, got String `x`',
      );
    });

    test('very deep', () {
      final Map<String, dynamic> deep = decode('{"d": [[[[[[[1]]]]]]]}');
      expect(
        deep.get<List<List<List<List<List<List<List<int>>>>>>>>('d').required,
        [
          [
            [
              [
                [
                  [
                    [1],
                  ],
                ],
              ],
            ],
          ],
        ],
      );
    });
  });

  group('maps', () {
    test('of every built-in type', () {
      final Map<String, dynamic> data = decode('''{
        "int": {"a": 1, "b": "2"},
        "double": {"a": 1, "b": "2.5"},
        "num": {"a": 1, "b": "2.5"},
        "bool": {"a": true, "b": "false"},
        "string": {"a": "x", "b": 1},
        "date": {"a": "2026-11-27T10:00:00Z"},
        "uri": {"a": "https://dart.dev"},
        "enum": {"a": "admin"},
        "model": {"a": {"name": "Ana"}}
      }''');
      expect(data.get<Map<String, int>>('int').required, {'a': 1, 'b': 2});
      expect(data.get<Map<String, double>>('double').required, {
        'a': 1.0,
        'b': 2.5,
      });
      expect(data.get<Map<String, num>>('num').required, {'a': 1, 'b': 2.5});
      expect(data.get<Map<String, bool>>('bool').required, {
        'a': true,
        'b': false,
      });
      expect(data.get<Map<String, String>>('string').required, {
        'a': 'x',
        'b': '1',
      });
      expect(data.get<Map<String, DateTime>>('date').required, {
        'a': DateTime.utc(2026, 11, 27, 10),
      });
      expect(data.get<Map<String, Uri>>('uri').required, {
        'a': Uri.parse('https://dart.dev'),
      });
      expect(data.get<Map<String, Role>>('enum').required, {'a': Role.admin});
      expect(data.get<Map<String, User>>('model').required, {
        'a': const User('Ana'),
      });
      expect(
        data.get<Map<String, int>>('int').required,
        isA<Map<String, int>>(),
      );
    });

    test('nullable values', () {
      final Map<String, dynamic> data = decode('{"m": {"a": 1, "b": null}}');
      expect(data.get<Map<String, int?>>('m').required, {'a': 1, 'b': null});
      expect(
        errorOf(() => data.get<Map<String, int>>('m').required),
        'm.b: is null, expected int',
      );
      expect(data.get<Map<String, int?>?>('nope').optional, isNull);
    });

    test('keys of other types are converted', () {
      final Map<String, dynamic> data = decode(
        '{"byId": {"1": "Ana", "2": "Bia"}, "byRole": {"admin": 1}, '
        '"bad": {"1": "Ana", "x": "Bia"}}',
      );
      expect(data.get<Map<int, String>>('byId').required, {1: 'Ana', 2: 'Bia'});
      expect(data.get<Map<Role, int>>('byRole').required, {Role.admin: 1});
      expect(
        errorOf(() => data.get<Map<int, String>>('bad').required),
        'bad.x: the key is not a valid int',
      );
      expect(data.get<Map<Object, String>>('byId').required, {
        '1': 'Ana',
        '2': 'Bia',
      });
    });

    test('values that are not there keep the built-in readers', () {
      final Map<String, dynamic> data = decode('{"m": {"a": [1]}}');
      expect(
        data.get<Map<String, dynamic>>('m').required,
        isA<Map<String, dynamic>>(),
      );
      expect(
        data.get<Map<String, Object?>>('m').required,
        isA<Map<String, Object?>>(),
      );
      expect(data.get<Map<String, dynamic>>('nope').orNull, isNull);
    });

    test('not a map', () {
      final Map<String, dynamic> data = decode('{"l": [1], "s": "x"}');
      expect(
        errorOf(() => data.get<Map<String, int>>('l').required),
        'l: expected Map<String, int>, got List `[1]`',
      );
      expect(data.get<Map<String, int>>('s').orNull, isNull);
    });
  });

  group('sets', () {
    final Map<String, dynamic> data = decode('''{
      "tags": ["a", "b", "a"],
      "ids": [1, "2", 2],
      "roles": ["admin", null, "admin"],
      "users": [{"name": "Ana"}, {"name": "Ana"}],
      "nested": {"x": [1, 1], "y": []},
      "bad": [1, "x"],
      "text": "a"
    }''');

    test('read from a JSON array, repeated items kept once', () {
      final Set<String> tags = data.get<Set<String>>('tags').required;
      expect(tags, {'a', 'b'});
      expect(tags.toList(), ['a', 'b']);
      expect(data.get<Set<int>>('ids').required, {1, 2});
      expect(data.get<Set<Role?>>('roles').required, {Role.admin, null});
      expect(data.get<Set<User>>('users').required, {const User('Ana')});
      expect(data.get<Map<String, Set<int>>>('nested').required, {
        'x': {1},
        'y': <int>{},
      });
      expect(data.get<List<Set<int>>?>('nope').orNull, isNull);
      expect(Urdume.canConvert<Set<int>>(), isTrue);
    });

    test('all or nothing, and the error points at the item', () {
      expect(data.get<Set<int>>('bad').orNull, isNull);
      expect(data.get<Set<Role>>('roles').orNull, isNull);
      expect(
        errorOf(() => data.get<Set<int>>('bad').required),
        'bad[1]: expected int, got String `x`',
      );
      expect(
        errorOf(() => data.get<Set<String>>('text').required),
        'text: expected Set<String>, got String `a`',
      );
    });
  });

  group('lists and maps inside each other', () {
    final Map<String, dynamic> data = decode('''{
      "ml": {"a": [1, 2], "b": []},
      "lm": [{"a": 1.5}, {"b": "2"}],
      "mlu": {"team": [{"name": "Ana"}, {"name": "Bia"}]},
      "lmr": [{"x": "admin"}, {"y": null}],
      "mml": {"a": {"b": [true]}},
      "bad": {"team": [{"name": "Ana"}, {"nome": "Bia"}]}
    }''');

    test('read', () {
      expect(data.get<Map<String, List<int>>>('ml').required, {
        'a': [1, 2],
        'b': <int>[],
      });
      expect(data.get<List<Map<String, double>>>('lm').required, [
        {'a': 1.5},
        {'b': 2.0},
      ]);
      expect(data.get<Map<String, List<User>>>('mlu').required, {
        'team': [const User('Ana'), const User('Bia')],
      });
      expect(data.get<List<Map<String, Role?>>>('lmr').required, [
        {'x': Role.admin},
        {'y': null},
      ]);
      expect(data.get<Map<String, Map<String, List<bool>>>>('mml').required, {
        'a': {
          'b': [true],
        },
      });
    });

    test('the error points at the field that broke, at any depth', () {
      expect(
        errorOf(() => data.get<Map<String, List<User>>>('bad').required),
        startsWith('bad.team[1].name: is missing, expected String'),
      );
      expect(
        errorOf(() => data.get<List<Map<String, Role>>>('lmr').required),
        'lmr[1].y: is null, expected ${name<Role>()}',
      );
    });

    test('with getPath, at, items, entries and mapOf', () {
      expect(data.getPath<List<User>>('mlu.team').required.length, 2);
      expect(
        UrdumeValue<dynamic>(
          data,
        ).get('lm').at<Map<String, double>>(0).required,
        {'a': 1.5},
      );
      expect(data.get('lm').items<Map<String, double>>().required, [
        {'a': 1.5},
        {'b': 2.0},
      ]);
      expect(data.get('ml').entries<List<int>>().required, {
        'a': [1, 2],
        'b': <int>[],
      });
      expect(
        data.get('mml').mapOf<String, Map<String, List<bool>>>().required,
        {
          'a': {
            'b': [true],
          },
        },
      );
    });

    test('items skips the elements that do not convert, and reports them', () {
      final List<UrdumeFailure> failures = <UrdumeFailure>[];
      Urdume.onFailure = failures.add;
      final Map<String, dynamic> mixed = decode('{"l": [[1], ["x"], [3]]}');
      expect(mixed.get('l').items<List<int>>().required, [
        [1],
        [3],
      ]);
      expect(failures.single.path, 'l[1]');
      expect(failures.single.error.path, 'l[1][0]');
    });
  });

  group('the built types are remembered', () {
    test('a second read gives the same, and canConvert knows them', () {
      final Map<String, dynamic> data = decode('{"a": [[1]]}');
      expect(Urdume.canConvert<List<List<int>>>(), isTrue);
      for (int i = 0; i < 3; i++) {
        expect(data.get<List<List<int>>>('a').required, [
          [1],
        ]);
      }
    });

    test('a type of an unknown class is not built, now or later', () {
      expect(Urdume.canConvert<List<List<Unknown>>>(), isFalse);
      expect(Urdume.canConvert<List<List<Unknown>>>(), isFalse);
      expect(Urdume.canConvert<Map<String, Unknown>>(), isFalse);
      expect(Urdume.canConvert<Set<Unknown>>(), isFalse);
      expect(Urdume.canConvert<List<Set<Unknown>>>(), isFalse);
      expect(
        errorOf(
          () => decode('{"a": [[1]]}').get<List<List<Unknown>>>('a').required,
        ),
        contains('no converter registered for ${name<List<List<Unknown>>>()}'),
      );
    });

    test('registering the class later makes its nested types work', () {
      expect(Urdume.canConvert<Map<String, List<Unknown>>>(), isFalse);
      Urdume.register<Unknown>((raw) => raw == 1 ? const Unknown() : null);
      expect(Urdume.canConvert<Map<String, List<Unknown>>>(), isTrue);
      expect(
        decode(
          '{"a": {"b": [1]}}',
        ).get<Map<String, List<Unknown>>>('a').required,
        {
          'b': [const Unknown()],
        },
      );
    });

    test('unregister and reset forget the types built from it', () {
      expect(Urdume.canConvert<List<List<User>>>(), isTrue);
      Urdume.unregister<User>();
      expect(Urdume.canConvert<List<List<User>>>(), isFalse);
      Urdume.registerModel(User.fromJson);
      expect(Urdume.canConvert<List<List<User>>>(), isTrue);
      Urdume.reset();
      expect(Urdume.canConvert<List<List<User>>>(), isFalse);
      expect(Urdume.canConvert<List<List<int>>>(), isTrue);
    });

    test(
      'a nested type can be registered on its own, replacing the built one',
      () {
        final Map<String, dynamic> data = decode('{"a": [[1]]}');
        expect(data.get<List<List<int>>>('a').required, [
          [1],
        ]);
        Urdume.register<List<List<int>>>(
          (raw) => const <List<int>>[
            [42],
          ],
        );
        expect(data.get<List<List<int>>>('a').required, [
          [42],
        ]);
      },
    );

    test('replacing a converter changes the types built from it', () {
      final Map<String, dynamic> data = decode('{"a": [{"name": "Ana"}]}');
      expect(data.get<List<List<User>>>('x').orNull, isNull);
      expect(data.get<Map<String, List<User>>>('').orNull, isNull);
      Urdume.registerModel(
        (Map<String, dynamic> json) => const User('replaced'),
        replace: true,
      );
      expect(
        decode('{"m": {"a": [{}]}}').get<Map<String, List<User>>>('m').required,
        {
          'a': [const User('replaced')],
        },
      );
    });
  });

  test('two classes with the same name: the nested type is registered', () {
    Urdume.register<other.User>((raw) => const other.User());
    final Map<String, dynamic> data = decode('{"a": [[{"name": "Ana"}]]}');
    // Built from the name, which now points at the other class. Release web
    // builds give the two classes different names, so there it just works.
    if (name<User>() == name<other.User>()) {
      expect(data.get<List<List<User>>>('a').orNull, isNull);
    }
    Urdume.register<List<List<User>>>(
      (raw) => data.get('a').items((row) => row.items<User>().orNull).orNull,
    );
    expect(data.get<List<List<User>>>('a').required, [
      [const User('Ana')],
    ]);
  });

  test('values hidden by redactValues stay hidden at any depth', () {
    Urdume.redactValues = true;
    expect(
      errorOf(
        () => decode(
          '{"m": {"a": [1, "secret"]}}',
        ).get<Map<String, List<int>>>('m').required,
      ),
      'm.a[1]: expected int, got String (value hidden)',
    );
  });

  test('types that are not lists or maps are left alone', () {
    expect(Urdume.canConvert<List<(int, int)>>(), isFalse);
    expect(Urdume.canConvert<List<int Function()>>(), isFalse);
    expect(Urdume.canConvert<Iterable<int>>(), isFalse);
    expect(Urdume.canConvert<Future<int>>(), isFalse);
  });

  group('registered generic types', () {
    test('nest even when their type argument is not registered', () {
      Urdume.register<Box<Unknown>>((raw) => Box<Unknown>(raw), name: 'Box');
      expect(Urdume.canConvert<Set<Box<Unknown>>>(), isTrue);
      expect(Urdume.canConvert<Map<String, Box<Unknown>?>>(), isTrue);
      expect(Urdume.canConvert<List<List<Box<Unknown>>>>(), isTrue);
      final Map<String, dynamic> data = {
        'set': [1, 1, 2],
        'map': {'a': 10, 'b': null},
        'grid': [
          [5],
        ],
      };
      expect(data.get<Set<Box<Unknown>>>('set').required, {
        const Box<Unknown>(1),
        const Box<Unknown>(2),
      });
      expect(data.get<Map<String, Box<Unknown>?>>('map').required, {
        'a': const Box<Unknown>(10),
        'b': null,
      });
      expect(data.get<List<List<Box<Unknown>>>>('grid').required, [
        [const Box<Unknown>(5)],
      ]);
    });
  });

  group('map keys', () {
    test('String keys are never made from numbers', () {
      expect(
        UrdumeValue<Map<String, int>>(<dynamic, dynamic>{1: 2}).orNull,
        isNull,
      );
      expect(
        UrdumeValue<Map<String, dynamic>>(<dynamic, dynamic>{1: 2}).orNull,
        isNull,
      );
      expect(
        errorOf(
          () =>
              UrdumeValue<Map<String, int>>(<dynamic, dynamic>{1: 2}).required,
        ),
        '1: the key is not a valid String',
      );
    });

    test('a null key is kept when the key type is nullable', () {
      expect(
        UrdumeValue<Map<int?, String>>(<Object?, dynamic>{
          null: 'a',
          '2': 'b',
        }).required,
        <int?, String>{null: 'a', 2: 'b'},
      );
      expect(
        UrdumeValue<Map<int, String>>(<Object?, dynamic>{null: 'a'}).orNull,
        isNull,
      );
    });
  });
}

final class Box<X> {
  const Box(this.item);

  final Object? item;

  @override
  bool operator ==(Object other) => other is Box<X> && other.item == item;

  @override
  int get hashCode => item.hashCode;
}
