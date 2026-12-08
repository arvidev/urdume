import 'dart:collection';

import 'package:test/test.dart';
import 'package:urdume/urdume.dart';

/// A map whose lookups fail, like a lazy or remote-backed map might.
final class ThrowingMap extends MapBase<dynamic, dynamic> {
  ThrowingMap(this.error);

  final Object error;

  @override
  dynamic operator [](Object? key) => throw error;

  @override
  void operator []=(dynamic key, dynamic value) {}

  @override
  void clear() {}

  @override
  Iterable<dynamic> get keys => const <dynamic>[];

  @override
  dynamic remove(Object? key) => null;
}

void main() {
  setUp(Urdume.reset);
  tearDown(Urdume.reset);

  final Map<String, dynamic> data = {
    'user': {
      'name': 'Ana',
      'tags': ['a', 'b'],
      'addresses': [
        {'zip': '01000-000'},
        {'city': 'Rio'},
      ],
    },
    'matrix': [
      [1, 2],
      [3, 4],
    ],
    'a.b': 'dotted',
    'empty': '',
  };

  group('get', () {
    test(
      'works on Map<String, dynamic>, Map<dynamic, dynamic> and Map<String, Object?>',
      () {
        expect(<String, dynamic>{'k': 1}.get<int>('k').orNull, 1);
        expect(<dynamic, dynamic>{'k': 1}.get<int>('k').orNull, 1);
        expect(<String, Object?>{'k': 1}.get<int>('k').orNull, 1);
      },
    );

    test('only matches String keys', () {
      expect(<dynamic, dynamic>{1: 'one'}.get<String>('1').orNull, isNull);
    });

    test('is missing on non-maps, missing keys and null values', () {
      expect(data.get('empty').get('x').raw, isNull);
      expect(data.get('user').get('tags').get('0').raw, isNull);
      expect(data.get('nope').get('deeper').get('deepest').raw, isNull);
      expect(UrdumeValue<dynamic>(null).get('x').raw, isNull);
    });

    test('keys with dots are plain keys', () {
      expect(data.get<String>('a.b').orNull, 'dotted');
      expect(data.get('user').get<String>('name').path, 'user.name');
    });

    test('lookups that throw an Exception read as missing', () {
      final UrdumeValue<int> read = UrdumeValue<dynamic>(
        ThrowingMap(const FormatException('lazy')),
      ).get<int>('k');
      expect(read.orNull, isNull);
      expect(read.optional, isNull);
    });

    test('lookups that throw an Error propagate', () {
      expect(
        () =>
            UrdumeValue<dynamic>(ThrowingMap(StateError('bug'))).get<int>('k'),
        throwsStateError,
      );
    });

    test('empty strings are valid strings, not missing', () {
      expect(data.get<String>('empty').required, '');
      expect(data.get<String>('empty').optional, '');
    });
  });

  group('at', () {
    test('reads list items and builds [i] paths', () {
      expect(data.get('matrix').at(1).at<int>(0).required, 3);
      expect(data.get('matrix').at(1).at<int>(0).path, 'matrix[1][0]');
      expect(UrdumeValue<dynamic>([10]).at<int>(0).path, '[0]');
      expect(
        UrdumeValue<dynamic>([
          {'n': 1},
        ]).at(0).get<int>('n').path,
        '[0].n',
      );
    });

    test('is missing out of range, for negative indexes and on non-lists', () {
      expect(data.get('matrix').at(2).raw, isNull);
      expect(data.get('matrix').at(-1).raw, isNull);
      expect(data.get('user').at(0).raw, isNull);
      expect(data.get('empty').at(0).raw, isNull);
      expect(data.get('matrix').at(-1).path, 'matrix[-1]');
    });
  });

  group('getAny', () {
    final Map<String, dynamic> payload = {
      'firstName': 'Ana',
      'first_name': null,
      'bad_age': 'abc',
      'age': '30',
    };

    test('returns the first key that holds a value, with its own path', () {
      final UrdumeValue<String> name = payload.getAny<String>([
        'first_name',
        'firstName',
      ]);
      expect(name.orNull, 'Ana');
      expect(name.path, 'firstName');
      expect(payload.getAny<int>(['bad_age', 'age']).path, 'bad_age');
    });

    test('falls back to the first key holding null, then the first key', () {
      expect(
        payload.getAny<int>(['nope', 'bad_age', 'firstName']).path,
        'bad_age',
      );
      expect(payload.getAny<int>(['nope', 'first_name']).path, 'first_name');
      expect(payload.getAny<int>(['nope', 'other']).path, 'nope');
    });

    test('with no keys, is missing at the parent path', () {
      final UrdumeValue<String> none = data
          .get('user')
          .getAny<String>(const []);
      expect(none.raw, isNull);
      expect(none.path, 'user');
      expect(none.optional, isNull);
    });

    test('works nested', () {
      expect(
        data.get('user').getAny<String>(['full_name', 'name']).path,
        'user.name',
      );
    });
  });

  group('to', () {
    test('re-reads the raw value as another type, keeping raw and path', () {
      final UrdumeValue<dynamic> age = <String, dynamic>{
        'u': {'age': '30'},
      }.get('u').get('age');
      expect(age.to<int>().required, 30);
      expect(age.to<String>().required, '30');
      expect(age.to<bool>().orNull, isNull);
      expect(age.to<int>().raw, '30');
      expect(age.to<int>().path, 'u.age');
    });

    test('ignores an earlier parse: it always reads the raw JSON', () {
      final UrdumeValue<int> doubled = <String, dynamic>{
        'n': 2,
      }.get<int>('n').parse((n) => n * 2);
      expect(doubled.required, 4);
      expect(doubled.to<int>().required, 2);
    });
  });

  group('raw and path', () {
    test('raw is the unconverted JSON', () {
      expect(<String, dynamic>{'n': '7'}.get<int>('n').raw, '7');
      expect(<String, dynamic>{'n': '7'}.get<int>('n').required, 7);
      expect(<String, dynamic>{}.get<int>('n').raw, isNull);
    });

    test('key is the last step: a String key, an int index or null', () {
      final UrdumeValue<String> zip = data
          .get('user')
          .get('addresses')
          .at(0)
          .get<String>('zip');
      expect(zip.key, 'zip');
      expect(data.get('user').get('addresses').at(1).key, 1);
      expect(UrdumeValue<dynamic>(data).key, isNull);
      expect(data.get('user').to<Object>().key, 'user');
      expect(data.get('user').getAny<String>(const []).key, isNull);
      expect(data.get('user').getAny<String>(const []).path, 'user');
      expect(
        data.get('user').get<String>('name').parse((n) => n.length).key,
        'name',
      );
    });

    test('root path is empty', () {
      expect(UrdumeValue<dynamic>(data).path, isEmpty);
      expect('{}'.decode.path, isEmpty);
    });
  });

  group('safety', () {
    test('reading never throws without required or optional', () {
      final UrdumeValue<dynamic> junk = UrdumeValue<dynamic>(Object());
      expect(
        junk.get<int>('a').at<int>(1).getAny<int>(['b']).to<String>().orNull,
        isNull,
      );
      expect(junk.items<int>().orNull, isNull);
      expect(junk.entries<int>().orNull, isNull);
    });
  });
}
