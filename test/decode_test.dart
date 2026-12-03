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
}
