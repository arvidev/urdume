import 'dart:collection';

import 'package:test/test.dart';
import 'package:urdume/urdume.dart';

void main() {
  setUp(Urdume.reset);
  tearDown(Urdume.reset);

  final Map<String, dynamic> data = {
    'a': 'x',
    'b': 5,
    'nick': null,
    'name': 'Ana',
    'user': {'id': 1},
  };

  test('picks the first key that holds a value, converted or not', () {
    expect(data.getAny<int>(['a', 'b']).path, 'a');
    expect(data.getAny<int>(['a', 'b']).orNull, isNull);
    expect(
      () => data.getAny<int>(['a', 'b']).required,
      throwsA(
        isA<UrdumeException>()
            .having((e) => e.path, 'path', 'a')
            .having(
              (e) => e.message,
              'message',
              'expected int, got String `x`',
            ),
      ),
    );
    expect(data.getAny<int>(['nope', 'nick', 'b']).required, 5);
  });

  test('else the first key that holds null', () {
    final UrdumeValue<String> nick = data.getAny<String>(['nope', 'nick']);
    expect(nick.path, 'nick');
    expect(nick.isAbsent, isFalse);
    expect(nick.optional, isNull);
    expect(data.getAny<String?>(['nope', 'nick']).required, isNull);
    expect(
      () => nick.required,
      throwsA(
        isA<UrdumeException>().having(
          (e) => e.message,
          'message',
          'is null, expected String',
        ),
      ),
    );
  });

  test('else it is absent at the first key, and the error lists them all', () {
    final UrdumeValue<int> none = data.get('user').getAny<int>(['a', 'b']);
    expect(none.isAbsent, isTrue);
    expect(none.path, 'user.a');
    expect(none.key, 'a');
    expect(none.orNull, isNull);
    expect(none.optional, isNull);
    expect(
      () => none.required,
      throwsA(
        isA<UrdumeException>()
            .having((e) => e.path, 'path', 'user.a')
            .having(
              (e) => e.message,
              'message',
              'is missing, expected int (none of "a", "b" in user, which has '
                  '"id")',
            ),
      ),
    );
    expect(
      () => data.getAny<int?>(['x', 'y']).required,
      throwsA(
        isA<UrdumeException>().having(
          (e) => e.message,
          'message',
          startsWith(
            'is missing, expected int? (none of "x", "y" in the '
            'object, which has',
          ),
        ),
      ),
    );
  });

  test('a read below an absent getAny lists the keys too', () {
    expect(
      () => <String, dynamic>{}.getAny(['a', 'b']).get<int>('c').required,
      throwsA(
        isA<UrdumeException>()
            .having((e) => e.path, 'path', 'a.c')
            .having(
              (e) => e.message,
              'message',
              'is missing, expected int (none of "a", "b" in the object, '
                  'which is empty)',
            ),
      ),
    );
  });

  test('a single key reads like get', () {
    expect(
      () => data.getAny<int>(['nope']).required,
      throwsA(
        isA<UrdumeException>().having(
          (e) => e.message,
          'message',
          contains('(no key "nope" in the object'),
        ),
      ),
    );
  });

  test('from a value that is not an object, it is absent at the first key', () {
    final UrdumeValue<int> none = data.get('name').getAny<int>(['a', 'b']);
    expect(none.isAbsent, isTrue);
    expect(none.path, 'name.a');
    expect(
      () => none.required,
      throwsA(
        isA<UrdumeException>().having(
          (e) => e.message,
          'message',
          contains('name is a string, not a JSON object'),
        ),
      ),
    );
  });

  test('a failed source keeps its failure', () {
    expect(
      () => '{oops'.decode.getAny<int>(['a', 'b']).required,
      throwsA(
        isA<UrdumeException>().having(
          (e) => e.message,
          'message',
          startsWith('invalid JSON'),
        ),
      ),
    );
  });

  test('a map whose lookups throw has none of the keys', () {
    final UrdumeValue<int> none = UrdumeValue<dynamic>(
      _Throwing(),
    ).getAny<int>(['a', 'b']);
    expect(none.isAbsent, isTrue);
    expect(() => none.required, throwsA(isA<UrdumeException>()));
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
