import 'dart:collection';

import 'package:test/test.dart';
import 'package:urdume/urdume.dart';

void main() {
  setUp(Urdume.reset);
  tearDown(Urdume.reset);

  final Map<String, dynamic> data = {
    'name': 'Ana',
    'nick': null,
    'user': null,
    'tags': ['a', null],
    'owner': {'city': null},
    'n': 7,
  };

  test('a key that is there, with a value or null, is not absent', () {
    expect(data.get('name').isAbsent, isFalse);
    expect(data.get('nick').isAbsent, isFalse);
    expect(data.get<int>('name').isAbsent, isFalse);
    expect(data.getPath('owner.city').isAbsent, isFalse);
    expect(data.get('owner').get('city').isAbsent, isFalse);
  });

  test('a key that is not there is absent', () {
    expect(data.get('age').isAbsent, isTrue);
    expect(data.getPath('owner.zip').isAbsent, isTrue);
    expect(data.get('owner').get('zip').isAbsent, isTrue);
    expect(data.getAny(['a', 'b']).isAbsent, isTrue);
  });

  test('below a step that is missing or null, everything is absent', () {
    expect(data.getPath('user.name').isAbsent, isTrue);
    expect(data.get('user').get('name').isAbsent, isTrue);
    expect(data.getPath('nope.a.b').isAbsent, isTrue);
    expect(data.get('nope').get('a').get('b').isAbsent, isTrue);
    expect(data.get('n').get('a').isAbsent, isTrue);
    expect(UrdumeValue<dynamic>(null).get('a').isAbsent, isTrue);
  });

  test('list indexes', () {
    expect(data.get('tags').at(0).isAbsent, isFalse);
    expect(data.get('tags').at(1).isAbsent, isFalse);
    expect(data.get('tags').at(2).isAbsent, isTrue);
    expect(data.get('tags').at(-1).isAbsent, isTrue);
    expect(data.getPath('tags[1]').isAbsent, isFalse);
    expect(data.getPath('tags[5]').isAbsent, isTrue);
    expect(data.get('name').at(0).isAbsent, isTrue);
  });

  test('the root is never absent', () {
    expect(UrdumeValue<dynamic>(null).isAbsent, isFalse);
    expect(UrdumeValue<dynamic>(data).isAbsent, isFalse);
    expect(data.getPath('').isAbsent, isFalse);
  });

  test('transforms keep the answer', () {
    expect(data.get('age').to<int>().isAbsent, isTrue);
    expect(data.get('nick').to<int>().isAbsent, isFalse);
    expect(data.get<int>('n').parse((n) => n * 2).isAbsent, isFalse);
  });

  test('a failed source is not absent', () {
    expect('{oops'.decode.isAbsent, isFalse);
    expect('{oops'.decode.get('name').isAbsent, isFalse);
    expect(data.get('owner').where((_) => false).get('zip').isAbsent, isFalse);
  });

  test('a map whose [] throws counts as not having the key', () {
    expect(UrdumeValue<dynamic>(_Throwing()).get('a').isAbsent, isTrue);
  });
}

/// A map whose lookups fail, like a lazy or remote-backed map might.
final class _Throwing extends MapBase<dynamic, dynamic> {
  @override
  dynamic operator [](Object? key) => throw const FormatException('broken');

  @override
  bool containsKey(Object? key) => throw const FormatException('broken');

  @override
  void operator []=(dynamic key, dynamic value) {}

  @override
  void clear() {}

  @override
  Iterable<dynamic> get keys => const <dynamic>[];

  @override
  dynamic remove(Object? key) => null;
}
