import 'dart:convert';
import 'dart:typed_data';

import 'package:test/test.dart';
import 'package:urdume/urdume.dart';

Matcher invalidJson(Object message) => throwsA(
  isA<UrdumeException>()
      .having((e) => e.path, 'path', isEmpty)
      .having((e) => e.message, 'message', message),
);

void main() {
  setUp(Urdume.reset);
  tearDown(Urdume.reset);

  group('String.decode', () {
    test('decodes objects, arrays and every primitive', () {
      expect(
        '{"a": {"b": [1, "2"]}}'.decode.get('a').get('b').at<int>(1).required,
        2,
      );
      expect('[true, false]'.decode.at<bool>(1).required, isFalse);
      expect('"hi"'.decode.to<String>().required, 'hi');
      expect('3.5'.decode.to<double>().required, 3.5);
      expect('-7'.decode.to<int>().required, -7);
      expect('true'.decode.to<bool>().required, isTrue);
      expect('null'.decode.raw, isNull);
      expect('null'.decode.optional, isNull);
    });

    test('accepts surrounding whitespace and unicode', () {
      expect(
        '  \n {"name": "Jo\\u00e3o 🌳"} \t'.decode.get<String>('name').required,
        'João 🌳',
      );
    });

    test('keeps the decoded tree as raw', () {
      expect('{"a": 1}'.decode.raw, {'a': 1});
      expect('{"a": 1}'.decode.get<Map<String, dynamic>>('a').raw, 1);
    });

    test('invalid JSON never throws until required or optional', () {
      for (final String broken in <String>[
        '',
        ' ',
        '{',
        '{"a": }',
        "{'a': 1}",
        '[1, 2,]',
        'undefined',
        '{"a": 1} x',
      ]) {
        final UrdumeValue<dynamic> root = broken.decode;
        expect(root.orNull, isNull, reason: broken);
        expect(root.or('fallback'), 'fallback', reason: broken);
        expect(
          () => root.required,
          invalidJson(startsWith('invalid JSON: ')),
          reason: broken,
        );
        expect(
          () => root.optional,
          invalidJson(startsWith('invalid JSON: ')),
          reason: broken,
        );
      }
    });

    test('invalid JSON keeps the source string as raw', () {
      const String broken = '{"a": }';
      expect(broken.decode.raw, broken);
    });

    test(
      'invalid JSON reports the offset',
      () {
        expect(
          () => '{"a": }'.decode.required,
          invalidJson(contains('(offset 6)')),
        );
      },
      // Compiled to JavaScript, `jsonDecode` is the engine's `JSON.parse`,
      // which gives its own text and no offset.
      testOn: '!js',
    );

    test('each access decodes again, so results are independent', () {
      const String body = '{"n": 1}';
      expect(identical(body.decode.raw, body.decode.raw), isFalse);
    });
  });

  group('String.decodeJson', () {
    test('decodes like decode', () {
      expect('{"a": [1, "2"]}'.decodeJson().raw, '{"a": [1, "2"]}'.decode.raw);
      expect('{"a": [1, "2"]}'.decodeJson().get('a').at<int>(1).required, 2);
      expect('null'.decodeJson().optional, isNull);
    });

    test('invalid JSON fails like decode', () {
      for (final String broken in <String>['', '{', '{"a": }', '[1, 2,]']) {
        final UrdumeValue<dynamic> root = broken.decodeJson();
        expect(root.orNull, isNull, reason: broken);
        expect(root.raw, broken, reason: broken);
        final String error = _errorOf(() => root.get<int>('n').required);
        expect(error, startsWith('UrdumeException at <root>: invalid JSON'));
        expect(
          error,
          _errorOf(() => broken.decode.get<int>('n').required),
          reason: broken,
        );
      }
    });

    test('redactValues leaves the platform text out', () {
      Urdume.redactValues = true;
      expect(
        () => '{"email": jane@example.com}'.decodeJson().required,
        invalidJson(matches(RegExp(r'^invalid JSON( \(offset \d+\))?$'))),
      );
    });
  });

  group('Uint8List.decodeJson', () {
    Uint8List bytes(String text) => utf8.encode(text);

    test('decodes UTF-8 JSON bytes like String.decode', () {
      const String body =
          '{"a": {"b": [1, "2", null, true, 3.5]}, "c": "ã 🌳"}';
      final UrdumeValue<dynamic> root = bytes(body).decodeJson();
      expect(root.raw, body.decode.raw);
      expect(root.get<String>('c').required, 'ã 🌳');
      expect(root.getPath<int>('a.b[1]').required, 2);
      expect(bytes('null').decodeJson().optional, isNull);
    });

    test('invalid JSON or UTF-8 never throws until required', () {
      final List<Uint8List> broken = <Uint8List>[
        bytes(''),
        bytes('{'),
        bytes('{"a": }'),
        Uint8List.fromList(<int>[0x22, 0xC3, 0x28, 0x22]), // bad UTF-8
        Uint8List.fromList(<int>[0x7B, 0xFF, 0x7D]),
      ];
      for (final Uint8List source in broken) {
        final UrdumeValue<dynamic> root = source.decodeJson();
        expect(root.orNull, isNull, reason: '$source');
        expect(root.raw, same(source), reason: '$source');
        expect(
          () => root.get<int>('n').required,
          invalidJson(startsWith('invalid JSON: ')),
          reason: '$source',
        );
      }
    });

    test('redactValues leaves the platform text out', () {
      Urdume.redactValues = true;
      for (final String broken in <String>['{"email": jane@example.com}']) {
        expect(
          () => bytes(broken).decodeJson().required,
          invalidJson(matches(RegExp(r'^invalid JSON( \(offset \d+\))?$'))),
        );
      }
      expect(
        () => Uint8List.fromList(<int>[0x22, 0xFF, 0x22]).decodeJson().required,
        invalidJson(matches(RegExp(r'^invalid JSON( \(offset \d+\))?$'))),
      );
    });
  });

  group('String.decodeIsolated', () {
    test('decodes the same tree as decode', () async {
      const String body = '{"a": {"b": [1, "2", null, true, 3.5]}, "c": "ã"}';
      final UrdumeValue<dynamic> root = await body.decodeIsolated();
      expect(root.raw, body.decode.raw);
      expect(root.get('a').get('b').at<int>(1).required, 2);
      expect((await 'null'.decodeIsolated()).optional, isNull);
    });

    test('invalid JSON never throws until required or optional', () async {
      for (final String broken in <String>['', '{', '{"a": }', '[1, 2,]']) {
        final UrdumeValue<dynamic> root = await broken.decodeIsolated();
        expect(root.orNull, isNull, reason: broken);
        expect(root.raw, broken, reason: broken);
        expect(
          () => root.required,
          invalidJson(startsWith('invalid JSON: ')),
          reason: broken,
        );
        expect(
          () => root.get<int>('n').optional,
          invalidJson(startsWith('invalid JSON: ')),
          reason: broken,
        );
      }
    });

    test('invalid JSON reports the offset', () async {
      final UrdumeValue<dynamic> root = await '{"a": }'.decodeIsolated();
      expect(() => root.required, invalidJson(contains('(offset 6)')));
    }, testOn: '!js');

    test('redactValues leaves the platform text out', () async {
      Urdume.redactValues = true;
      final UrdumeValue<dynamic> root = await '{"email": jane@example.com}'
          .decodeIsolated();
      expect(
        () => root.required,
        invalidJson(matches(RegExp(r'^invalid JSON( \(offset \d+\))?$'))),
      );
    });
  });

  group('names and sources', () {
    test('staticDecode still works, as decodeJson', () {
      // ignore: deprecated_member_use_from_same_package
      expect('{"a": 1}'.staticDecode().get<int>('a').required, 1);
      // ignore: deprecated_member_use_from_same_package
      expect(utf8.encode('{"a": 1}').staticDecode().get<int>('a').required, 1);
    });

    test('bytes decode like strings, also in another isolate', () async {
      final Uint8List bytes = utf8.encode('{"a": [1, "2"]}');
      expect(bytes.decode.get('a').at<int>(1).required, 2);
      expect((await bytes.decodeIsolated()).get('a').at<int>(1).required, 2);
      final UrdumeValue<dynamic> broken = await Uint8List.fromList(<int>[
        0x7B,
      ]).decodeIsolated(source: 'GET /x');
      expect(
        _errorOf(() => broken.required),
        startsWith('UrdumeException [GET /x] at <root>: invalid JSON'),
      );
    });

    test('a source labels every exception read from the payload', () async {
      const String body = '{"user": {"age": "x"}, "ids": [1, "y"]}';
      for (final UrdumeValue<dynamic> root in <UrdumeValue<dynamic>>[
        body.decodeJson(source: 'GET /users'),
        utf8.encode(body).decodeJson(source: 'GET /users'),
        await body.decodeIsolated(source: 'GET /users'),
        UrdumeValue<dynamic>(jsonDecode(body), source: 'GET /users'),
      ]) {
        expect(
          _errorOf(() => root.get('user').get<int>('age').required),
          'UrdumeException [GET /users] at user.age: '
          'expected int, got String `x`',
        );
        expect(
          _errorOf(() => root.getPath<int>('user.name').required),
          startsWith('UrdumeException [GET /users] at user.name: is missing'),
        );
        expect(
          _errorOf(() => root.get<List<int>>('ids').required),
          startsWith('UrdumeException [GET /users] at ids[1]:'),
        );
      }
      expect(
        _errorOf(() => 'nope'.decodeJson(source: 'cache').required),
        startsWith('UrdumeException [cache] at <root>: invalid JSON'),
      );
      expect(
        _errorOf(() => body.decode.get('user').get<int>('age').required),
        startsWith('UrdumeException at user.age'),
      );
    });

    test('a source reaches a value read with getPath', () {
      final UrdumeValue<dynamic> root = UrdumeValue<dynamic>({
        'a': {'b': 'x'},
      }, source: 'GET /x');
      UrdumeException errorOf() {
        try {
          root.getPath<int>('a.b').required;
        } on UrdumeException catch (e) {
          return e;
        }
        fail('expected an UrdumeException');
      }

      final UrdumeException error = errorOf();
      expect(error.source, 'GET /x');
      expect(error.toString(), startsWith('UrdumeException [GET /x] at a.b:'));

      final List<UrdumeFailure> failures = <UrdumeFailure>[];
      Urdume.onFailure = failures.add;
      expect(errorOf().source, 'GET /x');
      expect(failures.single.source, 'GET /x');
      expect(failures.single.error.source, 'GET /x');
    });
  });
}

String _errorOf(Object? Function() read) {
  try {
    read();
  } on UrdumeException catch (e) {
    return e.toString();
  }
  return '';
}
