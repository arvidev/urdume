import 'dart:collection';

import 'package:test/test.dart';
import 'package:urdume/urdume.dart';

/// A map that cannot even say which keys it has.
final class OpaqueMap extends MapBase<dynamic, dynamic> {
  @override
  dynamic operator [](Object? key) => throw const FormatException('opaque');

  @override
  void operator []=(dynamic key, dynamic value) {}

  @override
  void clear() {}

  @override
  bool containsKey(Object? key) => throw const FormatException('opaque');

  @override
  Iterable<dynamic> get keys => throw const FormatException('opaque');

  @override
  dynamic remove(Object? key) => null;
}

final class User {
  const User(this.name);

  factory User.fromJson(Map<String, dynamic> json) =>
      User(json.get<String>('name').required);

  final String name;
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
    'name': 'Ana',
    'nothing': null,
    'owner': {
      'name': 'Bia',
      'address': null,
      'tags': ['a'],
    },
    'members': [
      {'name': 'Caio'},
      null,
      {'age': 3},
    ],
    'empty': <String, dynamic>{},
    'none': <dynamic>[],
    'one': [1],
    'text': 'hi',
    'count': 3,
    'flag': true,
  };

  group('null and missing are told apart', () {
    test('a key that holds null is null', () {
      expect(
        messageOf(() => data.get<String>('nothing').required),
        'is null, expected String',
      );
      expect(
        messageOf(() => data.getPath<String>('members[1]').required),
        'is null, expected String',
      );
      expect(
        messageOf(() => UrdumeValue<int>(null).required),
        'is null, expected int',
      );
      expect(
        messageOf(() => 'null'.decode.to<int>().required),
        'is null, expected int',
      );
    });

    test('a key that does not exist is missing, with the keys around it', () {
      expect(
        messageOf(() => data.get<int>('age').required),
        startsWith(
          'is missing, expected int (no key "age" in the object, '
          'which has "name", "nothing", "owner", ',
        ),
      );
      expect(
        messageOf(() => data.getPath<int>('owner.age').required),
        'is missing, expected int '
        '(no key "age" in owner, which has "name", "address", "tags")',
      );
      expect(
        messageOf(() => data.get('empty').get<int>('a').required),
        'is missing, expected int (no key "a" in empty, which is empty)',
      );
    });

    test('many keys are shortened', () {
      final Map<String, dynamic> wide = {
        for (int i = 0; i < 40; i++) 'field_$i': i,
      };
      final String message = messageOf(() => wide.get<int>('x').required);
      expect(message, contains('…'));
      expect(message.length, lessThan(140));
    });

    test('the keys shown are the first ones, however many there are', () {
      String preview(Map<String, dynamic> map) {
        final String all = map.keys.map((key) => '"$key"').join(', ');
        return all.length <= 60 ? all : '${all.substring(0, 59)}…';
      }

      for (final int count in <int>[1, 2, 5, 6, 7, 8, 40, 5000]) {
        final Map<String, dynamic> wide = {
          for (int i = 0; i < count; i++) 'field_$i': i,
        };
        expect(
          messageOf(() => wide.get<int>('x').required),
          'is missing, expected int '
          '(no key "x" in the object, which has ${preview(wide)})',
          reason: '$count keys',
        );
      }
      expect(
        messageOf(
          () => <dynamic, dynamic>{
            1: 'a',
            null: 'b',
            'c': 3,
          }.get<int>('x').required,
        ),
        'is missing, expected int '
        '(no key "x" in the object, which has 1, null, "c")',
      );
    });

    test('an index out of range is missing, with the list size', () {
      expect(
        messageOf(() => data.getPath<String>('members[5].name').required),
        'is missing, expected String '
        '(no index 5 in members, which has 3 items)',
      );
      expect(
        messageOf(() => data.get('one').at<int>(1).required),
        'is missing, expected int (no index 1 in one, which has 1 item)',
      );
      expect(
        messageOf(() => data.get('none').at<int>(0).required),
        'is missing, expected int (no index 0 in none, which is empty)',
      );
      expect(
        messageOf(() => UrdumeValue<dynamic>(<int>[1]).at<int>(-1).required),
        'is missing, expected int (no index -1 in the list, which has 1 item)',
      );
    });
  });

  group('a missing value says where its path stopped', () {
    test('at a null parent', () {
      expect(
        messageOf(() => data.getPath<String>('owner.address.city').required),
        'is missing, expected String (owner.address is null)',
      );
      expect(
        messageOf(
          () => data.get('owner').get('address').get<String>('city').required,
        ),
        'is missing, expected String (owner.address is null)',
      );
      expect(
        messageOf(() => data.getPath<String>('members[1].name').required),
        'is missing, expected String (members[1] is null)',
      );
    });

    test('at a missing parent', () {
      expect(
        messageOf(() => data.getPath<String>('nope.address.city').required),
        startsWith('is missing, expected String (no key "nope" in the object'),
      );
      expect(
        messageOf(() => data.getPath<String>('owner.nope.city').required),
        'is missing, expected String '
        '(no key "nope" in owner, which has "name", "address", "tags")',
      );
      expect(
        messageOf(() => data.getPath<String>('owner.tags[3].x').required),
        'is missing, expected String (no index 3 in owner.tags, '
        'which has 1 item)',
      );
    });

    test('at a parent of the wrong kind', () {
      expect(
        messageOf(() => data.getPath<String>('text.a').required),
        'is missing, expected String (text is a string, not a JSON object)',
      );
      expect(
        messageOf(() => data.getPath<String>('count[0]').required),
        'is missing, expected String (count is a number, not a JSON array)',
      );
      expect(
        messageOf(() => data.getPath<String>('flag.a.b').required),
        'is missing, expected String (flag is a boolean, not a JSON object)',
      );
      expect(
        messageOf(() => data.getPath<String>('owner[0]').required),
        'is missing, expected String '
        '(owner is a JSON object, not a JSON array)',
      );
      expect(
        messageOf(() => data.getPath<String>('members.name').required),
        'is missing, expected String '
        '(members is a JSON array, not a JSON object)',
      );
      expect(
        messageOf(() => UrdumeValue<dynamic>('x').get<int>('a').required),
        'is missing, expected int (the root is a string, not a JSON object)',
      );
      expect(
        messageOf(
          () => UrdumeValue<dynamic>(Duration.zero).at<int>(0).required,
        ),
        'is missing, expected int '
        '(the root is a ${Duration.zero.runtimeType}, not a JSON array)',
      );
    });

    test('at a null root', () {
      expect(
        messageOf(() => UrdumeValue<dynamic>(null).get<int>('a').required),
        'is missing, expected int (the root is null)',
      );
      expect(
        messageOf(() => 'null'.decode.getPath<int>('a[0].b').required),
        'is missing, expected int (the root is null)',
      );
    });

    test('at a map that cannot be read', () {
      expect(OpaqueMap().getPath<int>('a.b').orNull, isNull);
      expect(
        messageOf(() => OpaqueMap().getPath<int>('a.b').required),
        'is missing, expected int (could not read the key "a" from the object)',
      );
      expect(
        messageOf(() => OpaqueMap().get<int>('a').required),
        'is missing, expected int (could not read the key "a" from the object)',
      );
    });

    test('from any value, relative to where the read started', () {
      final UrdumeValue<dynamic> owner = data.get('owner');
      expect(
        messageOf(() => owner.getPath<String>('address.city').required),
        'is missing, expected String (owner.address is null)',
      );
      expect(owner.getPath<String>('address.city').path, 'owner.address.city');
    });

    test('inside models, relative to the model', () {
      Urdume.registerModel(User.fromJson);
      final Map<String, dynamic> broken = {
        'owner': {'age': 1},
        'users': [
          {'name': 'Ana'},
          {'age': 2},
        ],
      };
      expect(
        () => broken.get<User>('owner').required,
        throwsA(
          isA<UrdumeException>()
              .having((e) => e.path, 'path', 'owner.name')
              .having(
                (e) => e.message,
                'message',
                'is missing, expected String '
                    '(no key "name" in the object, which has "age")',
              ),
        ),
      );
      expect(
        () => broken.get<List<User>>('users').required,
        throwsA(
          isA<UrdumeException>().having((e) => e.path, 'path', 'users[1].name'),
        ),
      );
    });
  });

  group('hint', () {
    UrdumeException caught(Object? Function() read) {
      try {
        read();
      } on UrdumeException catch (e) {
        return e;
      }
      fail('expected an UrdumeException');
    }

    test(
      'required on a missing or null value suggests the lenient terminals',
      () {
        for (final UrdumeException e in [
          caught(() => data.get<int>('age').required),
          caught(() => data.get<int>('nothing').required),
          caught(() => data.getPath<int>('owner.address.x').required),
        ]) {
          expect(e.hint, contains('optional, orNull or or(...)'));
          expect(e.toString(), contains('\nHint: use optional'));
        }
      },
    );

    test('is kept when a model fails on a missing field', () {
      Urdume.registerModel(User.fromJson);
      final Map<String, dynamic> broken = {
        'owner': <String, dynamic>{},
        'users': [<String, dynamic>{}],
      };
      expect(caught(() => broken.get<User>('owner').required).hint, isNotNull);
      expect(
        caught(() => broken.get<List<User>>('users').required).hint,
        isNotNull,
      );
    });

    test('is not given for invalid values or by optional', () {
      expect(caught(() => data.get<int>('text').required).hint, isNull);
      expect(caught(() => data.get<int>('text').optional).hint, isNull);
      expect(
        caught(() => data.get<List<int>>('members').required).hint,
        isNull,
      );
    });

    test('toString without a hint is a single line', () {
      expect(
        const UrdumeException('a', 'oops').toString(),
        'UrdumeException at a: oops',
      );
      expect(
        const UrdumeException('a', 'oops', hint: 'do x').toString(),
        'UrdumeException at a: oops\nHint: do x',
      );
    });
  });

  test('the observer gets the same messages', () {
    final List<UrdumeFailure> failures = <UrdumeFailure>[];
    Urdume.onFailure = failures.add;
    data.get('members').items((m) => m.get<String>('name').required);
    expect(
      () => data.getPath<String>('owner.address.city').required,
      throwsA(isA<UrdumeException>()),
    );
    expect(failures.map((f) => '${f.path}: ${f.error.message}'), [
      'members[1]: is missing, expected String (members[1] is null)',
      'members[2]: is missing, expected String '
          '(no key "name" in members[2], which has "age")',
      'owner.address.city: is missing, expected String (owner.address is null)',
    ]);
  });
}
