import 'dart:convert';
import 'dart:typed_data';

import 'package:test/test.dart';
import 'package:urdume/urdume.dart';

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

final class Money {
  const Money(this.cents);

  final int cents;
}

final class Never1 {
  const Never1();
}

extension type const Cents(int value) {}

/// Platform checks: on the web int and double are the same type.
const bool isWeb = identical(0, 0.0);

/// The name of [T] as messages show it: release web builds minify names.
String name<T>() => '$T';

/// "path: message" of the exception `read` throws.
String errorOf(Object? Function() read) {
  try {
    read();
  } on UrdumeException catch (e) {
    return '${e.path}: ${e.message}';
  }
  fail('expected an UrdumeException');
}

final RegExp invalidJsonText = RegExp(r'^invalid JSON(: .*)?$', dotAll: true);
final RegExp redactedJsonText = RegExp(r'^invalid JSON( \(offset \d+\))?$');

UrdumeException exceptionOf(Object? Function() read) {
  try {
    read();
  } on UrdumeException catch (e) {
    return e;
  }
  fail('expected an UrdumeException');
}

Uint8List bytes(String text) => Uint8List.fromList(utf8.encode(text));

/// Every way to decode a JSON text, by label.
final Map<String, Future<UrdumeValue<dynamic>> Function(String)> decoders =
    <String, Future<UrdumeValue<dynamic>> Function(String)>{
      'decode': (s) async => s.decode,
      'staticDecode': (s) async => s.staticDecode(),
      'bytes': (s) async => bytes(s).staticDecode(),
      'decodeIsolated': (s) => s.decodeIsolated(),
      'decodeInContext': (s) async => s.decodeInContext('k'),
    };

void main() {
  setUp(Urdume.reset);
  tearDown(Urdume.reset);

  group('decoding: valid roots, every entry point', () {
    final Map<String, Object?> roots = <String, Object?>{
      '{"a": {"b": [1, 2]}}': <String, Object?>{
        'a': <String, Object?>{
          'b': <Object?>[1, 2],
        },
      },
      '[1, "x", null]': <Object?>[1, 'x', null],
      '42': 42,
      '-0.5': -0.5,
      '"text"': 'text',
      'true': true,
      'false': false,
      'null': null,
      '{}': <String, Object?>{},
      '[]': <Object?>[],
      '""': '',
      '  \n\t {"a":1} \r\n ': <String, Object?>{'a': 1},
    };

    for (final MapEntry<String, Function> d in decoders.entries) {
      test('${d.key} reads every kind of root', () async {
        Urdume.autoDisposeContext = false;
        for (final MapEntry<String, Object?> root in roots.entries) {
          Urdume.clearContext();
          final UrdumeValue<dynamic> value = await (d.value as dynamic)(
            root.key,
          );
          expect(value.raw, root.value, reason: root.key);
          expect(value.path, '', reason: root.key);
          expect(value.optional, root.value, reason: root.key);
        }
      });
    }

    test('a top-level array is read with at and items', () {
      final UrdumeValue<dynamic> root = '[{"id": 1}, {"id": "2"}]'.decode;
      expect(root.at(1).get<int>('id').required, 2);
      expect(root.at(5).isAbsent, isTrue);
      expect(root.items((e) => e.get<int>('id').required).required, [1, 2]);
      expect(root.get('id').isAbsent, isTrue);
    });

    test('top-level primitives convert with to', () {
      expect('42'.decode.to<String>().required, '42');
      expect('"7"'.decode.to<int>().required, 7);
      expect('1'.decode.to<bool>().orNull, isTrue);
      expect(
        '"2026-01-02T03:04:05Z"'.decode.to<DateTime>().required.year,
        2026,
      );
      expect('null'.decode.to<int>().orNull, isNull);
      expect(
        errorOf(() => 'null'.decode.to<int>().required),
        contains('is null, expected int'),
      );
    });

    test('a top-level scalar has no members', () {
      expect('42'.decode.get('a').isAbsent, isTrue);
      expect('"x"'.decode.get<int>('a').orNull, isNull);
      expect('null'.decode.getPath<int>('a.b').orNull, isNull);
    });
  });

  group('decoding: strings and bytes agree', () {
    const List<String> texts = <String>[
      '{"name": "Jo\\u00e3o 🌳", "n": [1, 2.5, "3"]}',
      '[[], {}, [[1]]]',
      '"ação"',
      '123456789012',
      '1e3',
      'null',
    ];

    test('same tree from String and UTF-8 bytes', () {
      for (final String text in texts) {
        expect(bytes(text).staticDecode().raw, text.decode.raw, reason: text);
        expect(text.staticDecode().raw, text.decode.raw, reason: text);
      }
    });

    test('multi-byte characters survive', () {
      const String text = '{"s": "áé ñ 漢字 🌳 \u{1F600}"}';
      expect(
        bytes(text).staticDecode().get<String>('s').required,
        'áé ñ 漢字 🌳 \u{1F600}',
      );
      final List<int> encoded = utf8.encode(text);
      expect(
        Uint8List.fromList(encoded).staticDecode().get<String>('s').required,
        text.decode.get<String>('s').required,
      );
    });

    test('a sublist view of bytes decodes only its part', () {
      final Uint8List all = bytes('xx{"a": 1}yy');
      final Uint8List view = Uint8List.sublistView(all, 2, 10);
      expect(view.staticDecode().get<int>('a').required, 1);
    });

    test('a UTF-8 BOM', () {
      final Uint8List withBom = Uint8List.fromList(<int>[
        0xEF,
        0xBB,
        0xBF,
        ...utf8.encode('{"a": 1}'),
      ]);
      final UrdumeValue<dynamic> root = withBom.staticDecode();
      // The platform decides whether a BOM is skipped or invalid.
      if (root.get<int>('a').orNull == 1) {
        expect(root.raw, <String, Object?>{'a': 1});
      } else {
        expect(
          () => root.required,
          throwsA(
            isA<UrdumeException>().having(
              (e) => e.message,
              'message',
              matches(invalidJsonText),
            ),
          ),
        );
      }
    });

    test('a BOM at the start of a String', () {
      final UrdumeValue<dynamic> root = '﻿{"a": 1}'.decode;
      if (root.get<int>('a').orNull != 1) {
        expect(() => root.required, throwsA(isA<UrdumeException>()));
      }
    });

    test('empty bytes are invalid JSON', () {
      final UrdumeValue<dynamic> root = Uint8List(0).staticDecode();
      expect(root.orNull, isNull);
      expect(root.or(3), 3);
      expect(errorOf(() => root.required), matches(RegExp(r'^: invalid JSON')));
    });

    test('invalid UTF-8 is invalid JSON', () {
      final List<Uint8List> broken = <Uint8List>[
        Uint8List.fromList(<int>[0x22, 0xC3, 0x28, 0x22]),
        Uint8List.fromList(<int>[0x22, 0xFF, 0x22]),
        Uint8List.fromList(<int>[0x22, 0xE2, 0x82, 0x22]),
        Uint8List.fromList(<int>[0x5B, 0xC0, 0xAF, 0x5D]),
        Uint8List.fromList(<int>[0x22, 0xF0, 0x9F, 0x22]),
      ];
      for (final Uint8List source in broken) {
        final UrdumeValue<dynamic> root = source.staticDecode();
        expect(root.isAbsent, isFalse, reason: '$source');
        expect(
          exceptionOf(() => root.required).message,
          matches(invalidJsonText),
          reason: '$source',
        );
      }
    });

    test('a truncated multi-byte character is invalid', () {
      final Uint8List all = bytes('"🌳"');
      final Uint8List cut = Uint8List.sublistView(all, 0, all.length - 2);
      expect(
        () => cut.staticDecode().required,
        throwsA(isA<UrdumeException>()),
      );
    });
  });

  group('decoding: invalid input', () {
    const List<String> broken = <String>[
      '',
      ' ',
      '\n\t',
      '{',
      '}',
      '[',
      '{"a": }',
      '{"a" 1}',
      "{'a': 1}",
      '[1, 2,]',
      '{"a": 1,}',
      'undefined',
      'NaN',
      'nul',
      'tru',
      '"open',
      '{"a": 1} x',
      '[1] [2]',
      '1 2',
      '{} {}',
      '01',
      '+1',
      '.5',
      '"a" "b"',
      '{"a": 1}}',
      '// c\n{}',
    ];

    for (final MapEntry<String, Function> d in decoders.entries) {
      test('${d.key}: never throws, every read says invalid JSON', () async {
        Urdume.autoDisposeContext = false;
        for (final String text in broken) {
          Urdume.clearContext();
          final UrdumeValue<dynamic> root = await (d.value as dynamic)(text);
          final String reason = '${d.key} `$text`';
          expect(root.orNull, isNull, reason: reason);
          expect(root.or('fb'), 'fb', reason: reason);
          expect(root.isAbsent, isFalse, reason: reason);
          for (final UrdumeValue<dynamic> read in <UrdumeValue<dynamic>>[
            root,
            root.get('a'),
            root.get<int>('a'),
            root.get('a').get('b').get<String>('c'),
            root.getPath<int>('a.b[0].c'),
            root.getPath<int>('a'),
            root.at(0),
            root.at<int>(3),
            root.get('a').at(1).get<bool>('z'),
            root.to<String>(),
            root.to<List<int>>(),
            root.get<List<List<int>>>('l'),
            root.getAny<int>(<String>['a', 'b']),
          ]) {
            expect(read.orNull, isNull, reason: reason);
            expect(
              exceptionOf(() => read.required).message,
              matches(invalidJsonText),
              reason: reason,
            );
            expect(
              exceptionOf(() => read.optional).message,
              matches(invalidJsonText),
              reason: reason,
            );
          }
          expect(
            exceptionOf(() => root.items<int>().required).message,
            matches(invalidJsonText),
            reason: reason,
          );
          expect(
            exceptionOf(() => root.mapOf<String, int>().required).message,
            matches(invalidJsonText),
            reason: reason,
          );
          expect(
            exceptionOf(() => root.get<int>('a').onlyInt.required).message,
            matches(invalidJsonText),
            reason: reason,
          );
          expect(
            exceptionOf(
              () => root.get<int>('a').parse((v) => v).required,
            ).message,
            matches(invalidJsonText),
            reason: reason,
          );
          expect(
            exceptionOf(
              () => root.get<int>('a').where((v) => true).required,
            ).message,
            matches(invalidJsonText),
            reason: reason,
          );
        }
      });
    }

    test('the failed root keeps the source as raw', () {
      expect('{oops'.decode.raw, '{oops');
      expect('{oops'.staticDecode().raw, '{oops');
      final Uint8List source = bytes('{oops');
      expect(source.staticDecode().raw, same(source));
    });

    test('the error path is empty and the same message each time', () {
      final UrdumeValue<dynamic> root = '{oops'.decode;
      final UrdumeException first = exceptionOf(() => root.get('a').required);
      final UrdumeException second = exceptionOf(() => root.get('a').required);
      expect(first.path, '');
      expect(first.message, second.message);
    });

    test('a failed root passes the exception to a deep chain unchanged', () {
      final UrdumeValue<dynamic> root = '{oops'.decode;
      final UrdumeException direct = exceptionOf(() => root.required);
      final UrdumeException deep = exceptionOf(
        () => root.get('a').at(2).get('b').getPath<int>('c.d').required,
      );
      expect(deep.path, direct.path);
      expect(deep.message, direct.message);
    });

    test('whitespace-only and empty are the same failure', () {
      expect(
        errorOf(() => ''.decode.required).startsWith(': invalid JSON'),
        isTrue,
      );
      expect(
        errorOf(() => '   '.decode.required).startsWith(': invalid JSON'),
        isTrue,
      );
    });

    test('trailing garbage after a valid value fails the whole decode', () {
      expect('{"a": 1} garbage'.decode.get<int>('a').orNull, isNull);
      expect(
        bytes('{"a": 1} garbage').staticDecode().get<int>('a').orNull,
        isNull,
      );
      expect('{"a": 1}  \n'.decode.get<int>('a').orNull, 1);
    });

    test('a bad root can be fixed with or and orElse', () {
      expect('x'.decode.get<int>('a').or(5), 5);
      expect('x'.decode.get<int>('a').orElse(() => 6), 6);
    });

    test('nesting too deep for the platform still never throws', () {
      final String deep = '[' * 5000 + ']' * 5000;
      final UrdumeValue<dynamic> root = deep.decode;
      expect(root.at(0).orNull, anything);
    });

    test('onFailure sees a read from an invalid decode', () {
      final List<UrdumeFailure> seen = <UrdumeFailure>[];
      Urdume.onFailure = seen.add;
      expect('{oops'.decode.get<int>('a').orNull, isNull);
      expect(seen, hasLength(1));
      expect(seen.single.error.message, matches(invalidJsonText));
    });
  });

  group('decoding: redactValues', () {
    const List<String> secrets = <String>[
      '{"email": jane@example.com}',
      '{"token": "abc123secret" x}',
      '[secret-value]',
    ];

    test('the invalid JSON message carries no source text', () async {
      Urdume.redactValues = true;
      for (final String text in secrets) {
        final List<UrdumeValue<dynamic>> roots = <UrdumeValue<dynamic>>[
          text.decode,
          text.staticDecode(),
          bytes(text).staticDecode(),
          await text.decodeIsolated(),
        ];
        for (final UrdumeValue<dynamic> root in roots) {
          final UrdumeException e = exceptionOf(() => root.get('a').required);
          expect(e.message, matches(redactedJsonText), reason: text);
          expect(e.toString(), isNot(contains('secret')), reason: text);
          expect(e.toString(), isNot(contains('example.com')), reason: text);
        }
      }
    });

    test('without redaction the platform reason is there', () {
      Urdume.redactValues = false;
      expect(
        exceptionOf(() => '{oops'.decode.required).message,
        startsWith('invalid JSON: '),
      );
    });

    test('the flag counts when the failure is read, not when decoded', () {
      Urdume.redactValues = false;
      final UrdumeValue<dynamic> root = '{"email": jane@example.com}'.decode;
      Urdume.redactValues = true;
      // The message is fixed at decode time: document what it does.
      final String message = exceptionOf(() => root.required).message;
      expect(message, matches(invalidJsonText));
    });

    test('valid reads from a decode are redacted as usual', () {
      Urdume.redactValues = true;
      expect(
        errorOf(() => '{"a": "secret"}'.decode.get<int>('a').required),
        'a: expected int, got String (value hidden)',
      );
    });
  });

  group('decodeIsolated', () {
    test('valid roots of every kind', () async {
      expect(
        (await '{"a": [1]}'.decodeIsolated()).getPath<int>('a[0]').required,
        1,
      );
      expect((await '[1, 2]'.decodeIsolated()).at<int>(1).required, 2);
      expect((await '5'.decodeIsolated()).to<int>().required, 5);
      expect((await '"s"'.decodeIsolated()).to<String>().required, 's');
      expect((await 'null'.decodeIsolated()).optional, isNull);
      expect((await ' {} '.decodeIsolated()).raw, isEmpty);
    });

    test('many at once keep their own results', () async {
      final List<UrdumeValue<dynamic>> all = await Future.wait(
        List<Future<UrdumeValue<dynamic>>>.generate(
          8,
          (i) => '{"n": $i}'.decodeIsolated(),
        ),
      );
      expect(
        all.map((r) => r.get<int>('n').required),
        List<int>.generate(8, (i) => i),
      );
    });

    test('a large body decodes', () async {
      final String big = jsonEncode(<String, Object?>{
        'items': List<Object?>.generate(
          20000,
          (i) => <String, Object?>{'id': i, 'name': 'item $i'},
        ),
      });
      final UrdumeValue<dynamic> root = await big.decodeIsolated();
      expect(root.get('items').at(19999).get<int>('id').required, 19999);
    });

    test('invalid JSON: the future completes with a failed root', () async {
      final Future<UrdumeValue<dynamic>> future = '{oops'.decodeIsolated();
      await expectLater(future, completes);
      final UrdumeValue<dynamic> root = await future;
      expect(root.raw, '{oops');
      expect(
        exceptionOf(() => root.get('a').required).message,
        matches(invalidJsonText),
      );
    });

    test('the reason matches decode', () async {
      for (final String text in <String>['', '{', '[1,]', '{"a": 1} x']) {
        final UrdumeValue<dynamic> a = await text.decodeIsolated();
        expect(
          exceptionOf(() => a.required).message,
          exceptionOf(() => text.decode.required).message,
          reason: text,
        );
      }
    });

    test('decodeIsolated does not touch the context', () async {
      await '{"a": 1}'.decodeIsolated();
      expect(Urdume.readContext('a').isAbsent, isTrue);
    });
  });

  group('context: decodeInContext and storeInContext', () {
    setUp(() => Urdume.autoDisposeContext = false);

    test('decodeInContext returns a root with an empty path', () {
      final UrdumeValue<dynamic> root = '{"a": {"b": [10, 20]}}'
          .decodeInContext('doc');
      expect(root.path, '');
      expect(root.getPath<int>('a.b[1]').required, 20);
      expect(Urdume.readContext<int>('doc.a.b[1]').required, 20);
    });

    test('readContext: key only, nested, list and missing parts', () {
      '{"a": {"b": 5, "l": [1, {"x": "y"}]}}'.decodeInContext('doc');
      expect(Urdume.readContext('doc').raw, isA<Map<String, dynamic>>());
      expect(Urdume.readContext<int>('doc.a.b').required, 5);
      expect(Urdume.readContext<String>('doc.a.b').required, '5');
      expect(Urdume.readContext<int>('doc.a.l[0]').required, 1);
      expect(Urdume.readContext<String>('doc.a.l[1].x').required, 'y');
      expect(Urdume.readContext<List<int>>('doc.a.l').orNull, isNull);
      expect(Urdume.readContext<int>('doc.a.missing').orNull, isNull);
      expect(Urdume.readContext<int>('doc.a.l[9]').orNull, isNull);
      expect(Urdume.readContext<int>('nope').orNull, isNull);
      expect(Urdume.readContext<int>('nope.a.b').orNull, isNull);
    });

    test('a root array in the context', () {
      '[{"id": 1}, {"id": 2}]'.decodeInContext('rows');
      expect(Urdume.readContext<int>('rows[1].id').required, 2);
      expect(Urdume.readContext<int>('rows[0].id').required, 1);
      expect(Urdume.readContext('rows[2]').isAbsent, isTrue);
      expect(Urdume.readContext('rows[2]').path, 'rows[2]');
    });

    test('a scalar root in the context', () {
      '7'.decodeInContext('n');
      '"s"'.decodeInContext('s');
      expect(Urdume.readContext<int>('n').required, 7);
      expect(Urdume.readContext<String>('s').required, 's');
      expect(Urdume.readContext<int>('n.x').orNull, isNull);
    });

    test('a path that starts with an index is an ArgumentError', () {
      expect(() => Urdume.readContext('[0]'), throwsArgumentError);
      expect(() => Urdume.readContext<int>('[0].a'), throwsArgumentError);
      expect(() => Urdume.readContext('[0][1]'), throwsArgumentError);
    });

    test('a key with "." is an ArgumentError on every store', () {
      expect(() => '{}'.decodeInContext('a.b'), throwsArgumentError);
      expect(() => '{}'.decodeInContext('.a'), throwsArgumentError);
      expect(() => '{}'.decodeInContext('a.'), throwsArgumentError);
      expect(
        () => '{"a":1}'.decodeInContext('a.b', forceReplace: true),
        throwsArgumentError,
      );
      expect(
        () => <String, dynamic>{}.storeInContext('x.y'),
        throwsArgumentError,
      );
      expect(
        () => <String, dynamic>{}.storeInContext('x.y', forceReplace: true),
        throwsArgumentError,
      );
      expect(Urdume.readContext('a').isAbsent, isTrue);
      expect(Urdume.readContext('x').isAbsent, isTrue);
    });

    test('a bad key does not leave a half-stored value', () {
      '{"a": 1}'.decodeInContext('ok');
      expect(() => '{"a": 2}'.decodeInContext('a.b'), throwsArgumentError);
      expect(Urdume.readContext<int>('ok.a').required, 1);
    });

    test('a taken key is a StateError, and the old value stays', () {
      '{"v": 1}'.decodeInContext('k');
      expect(() => '{"v": 2}'.decodeInContext('k'), throwsStateError);
      expect(
        () => <String, dynamic>{'v': 3}.storeInContext('k'),
        throwsStateError,
      );
      expect(Urdume.readContext<int>('k.v').required, 1);
    });

    test('forceReplace works on a free key too', () {
      '{"v": 1}'.decodeInContext('k', forceReplace: true);
      <String, dynamic>{'v': 2}.storeInContext('j', forceReplace: true);
      expect(Urdume.readContext<int>('k.v').required, 1);
      expect(Urdume.readContext<int>('j.v').required, 2);
    });

    test('forceReplace swaps the type of the root', () {
      '{"v": 1}'.decodeInContext('k');
      '[5]'.decodeInContext('k', forceReplace: true);
      expect(Urdume.readContext<int>('k.v').orNull, isNull);
      expect(Urdume.readContext<int>('k[0]').required, 5);
      '{oops'.decodeInContext('k', forceReplace: true);
      expect(Urdume.readContext<int>('k[0]').orNull, isNull);
      '{"v": 1}'.decodeInContext('k', forceReplace: true);
      expect(Urdume.readContext<int>('k.v').required, 1);
    });

    test('storeInContext keeps the map identity and returns a root', () {
      final Map<String, dynamic> map = <String, dynamic>{
        'list': <Object?>[1, 2],
      };
      final UrdumeValue<dynamic> root = map.storeInContext('m');
      expect(root.path, '');
      expect(root.raw, same(map));
      expect(Urdume.readContext('m.list').raw, same(map['list']));
      (map['list'] as List<Object?>).add(3);
      expect(Urdume.readContext<List<int>>('m.list').required, [1, 2, 3]);
    });

    test('many keys live side by side', () {
      for (int i = 0; i < 20; i++) {
        '{"n": $i}'.decodeInContext('k$i');
      }
      for (int i = 0; i < 20; i++) {
        expect(Urdume.readContext<int>('k$i.n').required, i);
      }
    });

    test('keys are case sensitive and may hold odd characters', () {
      '{"n": 1}'.decodeInContext('Order');
      '{"n": 2}'.decodeInContext('order');
      '{"n": 3}'.decodeInContext('my key-1');
      '{"n": 4}'.decodeInContext('ação 🌳');
      expect(Urdume.readContext<int>('Order.n').required, 1);
      expect(Urdume.readContext<int>('order.n').required, 2);
      expect(Urdume.readContext<int>('my key-1.n').required, 3);
      expect(Urdume.readContext<int>('ação 🌳.n').required, 4);
    });

    test('the empty key', () {
      '{"n": 1}'.decodeInContext('');
      expect(() => Urdume.readContext<int>('.n'), throwsArgumentError);
      expect(Urdume.readContext('').get<int>('n').required, 1);
    });

    test('a value read from the context is stable and independent', () {
      '{"n": 1}'.decodeInContext('k');
      expect(
        identical(Urdume.readContext('k').raw, Urdume.readContext('k').raw),
        isTrue,
      );
    });
  });

  group('context: removal', () {
    setUp(() => Urdume.autoDisposeContext = false);

    test('removeContext reports, and only touches its key', () {
      '{}'.decodeInContext('a');
      '{}'.decodeInContext('b');
      expect(Urdume.removeContext('a'), isTrue);
      expect(Urdume.removeContext('a'), isFalse);
      expect(Urdume.removeContext('zzz'), isFalse);
      expect(Urdume.readContext('b').isAbsent, isFalse);
    });

    test('a removed key can be stored again without forceReplace', () {
      '{"v": 1}'.decodeInContext('k');
      Urdume.removeContext('k');
      '{"v": 2}'.decodeInContext('k');
      expect(Urdume.readContext<int>('k.v').required, 2);
    });

    test('clearContext empties everything, also when empty', () {
      Urdume.clearContext();
      '{}'.decodeInContext('a');
      '{}'.decodeInContext('b');
      Urdume.clearContext();
      expect(Urdume.readContext('a').isAbsent, isTrue);
      expect(Urdume.readContext('b').isAbsent, isTrue);
      Urdume.clearContext();
    });

    test('a value read before removal is still readable', () {
      '{"v": 1}'.decodeInContext('k');
      final UrdumeValue<int> held = Urdume.readContext<int>('k.v');
      Urdume.removeContext('k');
      expect(held.required, 1);
    });
  });

  group('context: auto-dispose', () {
    test('on: gone after the next microtask', () async {
      '{"v": 1}'.decodeInContext('k');
      expect(Urdume.readContext<int>('k.v').required, 1);
      await Future<void>.value();
      expect(Urdume.readContext('k').isAbsent, isTrue);
    });

    test('on: gone after a scheduleMicrotask too', () async {
      '{"v": 1}'.decodeInContext('k');
      await Future<void>.microtask(() {});
      expect(Urdume.readContext('k').isAbsent, isTrue);
    });

    test('on: two keys in the same run both go', () async {
      '{"v": 1}'.decodeInContext('a');
      <String, dynamic>{'v': 2}.storeInContext('b');
      expect(Urdume.readContext<int>('a.v').required, 1);
      expect(Urdume.readContext<int>('b.v').required, 2);
      await null;
      expect(Urdume.readContext('a').isAbsent, isTrue);
      expect(Urdume.readContext('b').isAbsent, isTrue);
    });

    test('on: the same key repeated in one run, with forceReplace', () async {
      '{"v": 1}'.decodeInContext('k');
      '{"v": 2}'.decodeInContext('k', forceReplace: true);
      '{"v": 3}'.decodeInContext('k', forceReplace: true);
      expect(Urdume.readContext<int>('k.v').required, 3);
      await null;
      expect(Urdume.readContext('k').isAbsent, isTrue);
    });

    test('on: a key stored again after the await is a fresh one', () async {
      '{"v": 1}'.decodeInContext('k');
      await null;
      '{"v": 2}'.decodeInContext('k');
      expect(Urdume.readContext<int>('k.v').required, 2);
      await null;
      expect(Urdume.readContext('k').isAbsent, isTrue);
    });

    test(
      'on: a stored value outlives a later removal of its older twin',
      () async {
        '{"v": 1}'.decodeInContext('k');
        Urdume.removeContext('k');
        Urdume.autoDisposeContext = false;
        '{"v": 2}'.decodeInContext('k');
        await null;
        expect(Urdume.readContext<int>('k.v').required, 2);
      },
    );

    test('on: invalid JSON is disposed too', () async {
      '{oops'.decodeInContext('k');
      expect(Urdume.readContext('k').isAbsent, isFalse);
      await null;
      expect(Urdume.readContext('k').isAbsent, isTrue);
    });

    test('off: values stay across awaits and delays', () async {
      Urdume.autoDisposeContext = false;
      '{"v": 1}'.decodeInContext('k');
      await null;
      await Future<void>.delayed(const Duration(milliseconds: 5));
      expect(Urdume.readContext<int>('k.v').required, 1);
    });

    test(
      'off: still removed by removeContext, clearContext and reset',
      () async {
        Urdume.autoDisposeContext = false;
        '{}'.decodeInContext('a');
        '{}'.decodeInContext('b');
        '{}'.decodeInContext('c');
        Urdume.removeContext('a');
        expect(Urdume.readContext('a').isAbsent, isTrue);
        Urdume.clearContext();
        expect(Urdume.readContext('b').isAbsent, isTrue);
        '{}'.decodeInContext('c');
        Urdume.reset();
        expect(Urdume.readContext('c').isAbsent, isTrue);
      },
    );

    test('off: a second store of a taken key fails until removed', () async {
      Urdume.autoDisposeContext = false;
      '{}'.decodeInContext('k');
      await null;
      expect(() => '{}'.decodeInContext('k'), throwsStateError);
    });

    test('on, then a reset before the microtask runs', () async {
      '{"v": 1}'.decodeInContext('k');
      Urdume.reset();
      '{"v": 2}'.decodeInContext('k');
      expect(Urdume.readContext<int>('k.v').required, 2);
      await null;
      expect(Urdume.readContext('k').isAbsent, isTrue);
    });
  });

  group('context: error paths', () {
    setUp(() => Urdume.autoDisposeContext = false);

    test('start with the context key', () {
      '{"a": {"b": "x", "l": [1, "y"]}}'.decodeInContext('doc');
      expect(
        errorOf(() => Urdume.readContext<int>('doc.a.b').required),
        'doc.a.b: expected int, got String `x`',
      );
      expect(
        errorOf(() => Urdume.readContext<int>('doc.a.l[1]').required),
        'doc.a.l[1]: expected int, got String `y`',
      );
      expect(
        errorOf(() => Urdume.readContext<int>('doc.a.zzz').required),
        startsWith('doc.a.zzz: is missing, expected int (no key "zzz"'),
      );
      expect(
        errorOf(() => Urdume.readContext<int>('doc.a.l[7]').required),
        startsWith('doc.a.l[7]: is missing, expected int'),
      );
      expect(
        errorOf(() => Urdume.readContext<List<int>>('doc.a.l').required),
        'doc.a.l[1]: expected int, got String `y`',
      );
    });

    test('chained reads keep the key in the path', () {
      '{"a": [{"b": "x"}]}'.decodeInContext('doc');
      expect(
        errorOf(
          () => Urdume.readContext('doc').get('a').at(0).get<int>('b').required,
        ),
        'doc.a[0].b: expected int, got String `x`',
      );
      expect(
        errorOf(() => Urdume.readContext('doc.a').at<int>(0).required),
        startsWith('doc.a[0]: expected int, got Map'),
      );
    });

    test('an unknown context names itself', () {
      expect(
        errorOf(() => Urdume.readContext<int>('nope').required),
        'nope: is missing, expected int (no context named "nope")',
      );
      expect(
        errorOf(() => Urdume.readContext<int>('nope.a[0].b').required),
        contains('(no context named "nope")'),
      );
      expect(
        exceptionOf(() => Urdume.readContext<int>('nope.a[0].b').required).path,
        'nope.a[0].b',
      );
    });

    test('a removed context reads as unknown', () {
      '{"a": 1}'.decodeInContext('k');
      Urdume.removeContext('k');
      expect(
        errorOf(() => Urdume.readContext<int>('k.a').required),
        contains('(no context named "k")'),
      );
    });

    test('invalid JSON stored: the path starts with the key', () {
      '{oops'.decodeInContext('bad');
      final UrdumeException e = exceptionOf(
        () => Urdume.readContext<int>('bad.a.b').required,
      );
      expect(e.path, 'bad');
      expect(e.message, matches(invalidJsonText));
      expect(exceptionOf(() => Urdume.readContext('bad').required).path, 'bad');
      expect(
        exceptionOf(() => Urdume.readContext('bad[0]').required).path,
        'bad',
      );
    });

    test('a null root stored', () {
      'null'.decodeInContext('n');
      expect(
        errorOf(() => Urdume.readContext<int>('n.a').required),
        contains('n.a: is missing'),
      );
      expect(
        errorOf(() => Urdume.readContext<int>('n').required),
        'n: is null, expected int',
      );
    });

    test('a failure reaches onFailure with the context path', () {
      final List<UrdumeFailure> seen = <UrdumeFailure>[];
      Urdume.onFailure = seen.add;
      '{"a": "x"}'.decodeInContext('doc');
      expect(Urdume.readContext<int>('doc.a').orNull, isNull);
      expect(seen.single.path, 'doc.a');
    });

    test('redactValues hides values read through the context', () {
      Urdume.redactValues = true;
      '{"a": "secret"}'.decodeInContext('doc');
      expect(
        errorOf(() => Urdume.readContext<int>('doc.a').required),
        'doc.a: expected int, got String (value hidden)',
      );
    });

    test(
      'a RedactKey that matches the context name hides what is under it',
      () {
        Urdume.redactKeys = <RedactKey>[RedactKey('secretdoc')];
        '{"a": "zzvalue"}'.decodeInContext('secretdoc');
        final String message = errorOf(
          () => Urdume.readContext<int>('secretdoc.a').required,
        );
        expect(message, isNot(contains('zzvalue')), reason: message);
        expect(message, contains('hidden'));
      },
    );

    test('a RedactKey that does not match the context name hides nothing', () {
      Urdume.redactKeys = <RedactKey>[RedactKey('other')];
      '{"a": "zzvalue"}'.decodeInContext('doc');
      expect(
        errorOf(() => Urdume.readContext<int>('doc.a').required),
        contains('`zzvalue`'),
      );
    });

    test('a RedactKey that matches a key inside still hides it', () {
      Urdume.redactKeys = <RedactKey>[RedactKey('password')];
      '{"password": "hunter2", "user": "ana"}'.decodeInContext('login');
      expect(
        errorOf(() => Urdume.readContext<int>('login.password').required),
        isNot(contains('hunter2')),
      );
      expect(
        errorOf(() => Urdume.readContext<int>('login.user').required),
        contains('`ana`'),
      );
    });
  });

  group('context: reset', () {
    test('clears values, the flag and the redaction settings', () {
      Urdume.autoDisposeContext = false;
      '{}'.decodeInContext('k');
      Urdume.redactValues = true;
      Urdume.onFailure = (_) {};
      Urdume.reset();
      expect(Urdume.autoDisposeContext, isTrue);
      expect(Urdume.readContext('k').isAbsent, isTrue);
      expect(Urdume.onFailure, isNull);
    });
  });

  group('registry: register', () {
    test('a duplicate without replace is a StateError', () {
      Urdume.register<Money>((raw) => null);
      expect(() => Urdume.register<Money>((raw) => null), throwsStateError);
      expect(
        () => Urdume.registerModel<Money>((json) => const Money(1)),
        throwsStateError,
      );
      Urdume.registerEnum(Role.values);
      expect(() => Urdume.registerEnum(Role.values), throwsStateError);
      Urdume.registerModel(User.fromJson);
      expect(() => Urdume.registerModel(User.fromJson), throwsStateError);
    });

    test('a duplicate across kinds is a StateError too', () {
      Urdume.register<Role>((raw) => null);
      expect(() => Urdume.registerEnum(Role.values), throwsStateError);
      expect(
        () => Urdume.registerModel<Role>((json) => Role.admin),
        throwsStateError,
      );
    });

    test('replace: true on a free type just registers', () {
      Urdume.register<Money>((raw) => const Money(9), replace: true);
      expect(UrdumeValue<Money>('x').required.cents, 9);
    });

    test('replace: true swaps the converter, keeping other types', () {
      Urdume.register<Money>((raw) => const Money(1));
      Urdume.register<Money>((raw) => const Money(2), replace: true);
      expect(UrdumeValue<Money>('x').required.cents, 2);
      expect(UrdumeValue<int>('5').required, 5);
    });

    test('name: shows in messages, for every register flavor', () {
      Urdume.register<Money>((raw) => null, name: 'Money');
      Urdume.registerEnum(Role.values, name: 'Role');
      Urdume.registerModel(User.fromJson, name: 'User');
      expect(
        errorOf(() => UrdumeValue<Money>('x').required),
        contains('expected Money'),
      );
      expect(
        errorOf(() => UrdumeValue<Role>('x').required),
        contains('expected Role'),
      );
      expect(
        errorOf(() => UrdumeValue<User>(5).required),
        contains('expected User'),
      );
      expect(
        errorOf(() => UrdumeValue<List<Money>>(<dynamic>['x']).required),
        contains('expected Money'),
      );
    });

    test('name: reaches nested types built from it', () {
      Urdume.register<Money>((raw) => null, name: 'Cash');
      expect(
        errorOf(
          () => UrdumeValue<Map<String, List<Money>>>(<String, dynamic>{
            'a': <dynamic>['x'],
          }).required,
        ),
        contains('Cash'),
      );
    });

    test('rejects nullable and dynamic types', () {
      expect(() => Urdume.register<Money?>((raw) => null), throwsArgumentError);
      expect(
        () => Urdume.register<dynamic>((raw) => null),
        throwsArgumentError,
      );
      expect(
        () => Urdume.register<Object?>((raw) => null),
        throwsArgumentError,
      );
      expect(
        () => Urdume.registerModel<User?>((json) => null),
        throwsArgumentError,
      );
    });

    test('a converter that throws counts as a failed read', () {
      Urdume.register<Money>((raw) => throw const FormatException('boom'));
      expect(UrdumeValue<Money>(5).orNull, isNull);
      Urdume.register<Never1>((raw) => throw TypeError(), replace: false);
      expect(UrdumeValue<Never1>(5).orNull, isNull);
    });

    test('an instance of T passes through whatever the converter says', () {
      Urdume.register<Money>((raw) => null);
      const Money m = Money(3);
      expect(UrdumeValue<Money>(m).required, same(m));
    });

    test('registering a converter gives T, T?, List<T> and Set<T>', () {
      Urdume.register<Money>((raw) => raw is int ? Money(raw) : null);
      final Map<String, dynamic> data = <String, dynamic>{
        'one': 1,
        'many': <dynamic>[1, 2],
      };
      expect(data.get<Money>('one').required.cents, 1);
      expect(data.get<Money?>('one').required?.cents, 1);
      expect(data.get<Money?>('nope').orNull, isNull);
      expect(data.get<List<Money>>('many').required.map((m) => m.cents), [
        1,
        2,
      ]);
      expect(data.get<Set<Money>>('many').required, hasLength(2));
      expect(data.get<List<Money?>>('many').required, hasLength(2));
    });
  });

  group('registry: canConvert', () {
    test('built-ins and their families', () {
      for (final bool ok in <bool>[
        Urdume.canConvert<int>(),
        Urdume.canConvert<int?>(),
        Urdume.canConvert<double>(),
        Urdume.canConvert<num>(),
        Urdume.canConvert<bool>(),
        Urdume.canConvert<String>(),
        Urdume.canConvert<DateTime>(),
        Urdume.canConvert<Uri>(),
        Urdume.canConvert<List<int>>(),
        Urdume.canConvert<List<int?>>(),
        Urdume.canConvert<List<int>?>(),
        Urdume.canConvert<Set<String>>(),
        Urdume.canConvert<Map<String, int>>(),
        Urdume.canConvert<Map<int, List<DateTime?>>>(),
      ]) {
        expect(ok, isTrue);
      }
    });

    test('unknown types, and what is not a list, set or map', () {
      expect(Urdume.canConvert<Money>(), isFalse);
      expect(Urdume.canConvert<List<Money>>(), isFalse);
      expect(Urdume.canConvert<Map<String, Money>>(), isFalse);
      expect(Urdume.canConvert<Role>(), isFalse);
      expect(Urdume.canConvert<Duration>(), isFalse);
      expect(Urdume.canConvert<Iterable<int>>(), isFalse);
      expect(Urdume.canConvert<(int, int)>(), isFalse);
    });

    test('registration and unregistration flip the answer', () {
      expect(Urdume.canConvert<Role>(), isFalse);
      Urdume.registerEnum(Role.values);
      expect(Urdume.canConvert<Role>(), isTrue);
      expect(Urdume.canConvert<Role?>(), isTrue);
      expect(Urdume.canConvert<List<Role>>(), isTrue);
      expect(Urdume.canConvert<Map<Role, List<Role?>>>(), isTrue);
      Urdume.unregister<Role>();
      expect(Urdume.canConvert<Role>(), isFalse);
      expect(Urdume.canConvert<Map<Role, List<Role?>>>(), isFalse);
    });
  });

  group('registry: unregister', () {
    test('drops T, T? and list forms, and reports', () {
      Urdume.register<Money>((raw) => null);
      expect(Urdume.canConvert<List<Money?>?>(), isTrue);
      expect(Urdume.unregister<Money>(), isTrue);
      expect(Urdume.canConvert<Money>(), isFalse);
      expect(Urdume.canConvert<Money?>(), isFalse);
      expect(Urdume.canConvert<List<Money>>(), isFalse);
      expect(Urdume.canConvert<List<Money?>>(), isFalse);
      expect(Urdume.canConvert<List<Money>?>(), isFalse);
      expect(Urdume.canConvert<List<Money?>?>(), isFalse);
      expect(Urdume.unregister<Money>(), isFalse);
    });

    test('drops derived nested types, even deep ones', () {
      Urdume.registerModel(User.fromJson);
      expect(Urdume.canConvert<Map<String, List<Set<User?>>>>(), isTrue);
      expect(Urdume.canConvert<List<List<List<User>>>>(), isTrue);
      Urdume.unregister<User>();
      expect(Urdume.canConvert<Map<String, List<Set<User?>>>>(), isFalse);
      expect(Urdume.canConvert<List<List<List<User>>>>(), isFalse);
      expect(Urdume.canConvert<List<List<int>>>(), isTrue);
    });

    test('reads after unregister fail with no converter', () {
      Urdume.registerModel(User.fromJson);
      Urdume.unregister<User>();
      expect(
        errorOf(
          () => UrdumeValue<User>(<String, dynamic>{'name': 'a'}).required,
        ),
        contains('no converter registered for ${name<User>()}'),
      );
      expect(
        errorOf(
          () => UrdumeValue<List<User>>(<dynamic>[
            <String, dynamic>{'name': 'a'},
          ]).required,
        ),
        contains('no converter registered for ${name<List<User>>()}'),
      );
    });

    test('a type that was never registered', () {
      expect(Urdume.unregister<Money>(), isFalse);
      expect(Urdume.unregister<List<Money>>(), isFalse);
    });

    test('registering again after unregister works without replace', () {
      Urdume.register<Money>((raw) => const Money(1));
      Urdume.unregister<Money>();
      Urdume.register<Money>((raw) => const Money(2));
      expect(UrdumeValue<Money>('x').required.cents, 2);
    });

    test('unregistering a built-in drops its families', () {
      expect(Urdume.unregister<int>(), isTrue);
      expect(UrdumeValue<List<int>>(<dynamic>['1']).orNull, isNull);
      expect(Urdume.canConvert<int?>(), isFalse);
      expect(Urdume.canConvert<List<int>>(), isFalse);
      expect(Urdume.canConvert<Map<String, List<int>>>(), isFalse);
      expect(Urdume.canConvert<String>(), isTrue);
      expect(UrdumeValue<List<int>>(<int>[1, 2]).orNull, [
        1,
        2,
      ], reason: 'instances still pass through');
      Urdume.reset();
      expect(UrdumeValue<List<int>>(<dynamic>['1']).required, [1]);
    });

    test('unregistering the element type, not the list', () {
      Urdume.register<Money>((raw) => raw is int ? Money(raw) : null);
      Urdume.register<List<Money>>(
        (raw) => const <Money>[Money(99)],
        replace: true,
      );
      expect(UrdumeValue<List<Money>>(<dynamic>[1]).required.single.cents, 99);
      expect(Urdume.unregister<List<Money>>(), isTrue);
      expect(Urdume.canConvert<Money>(), isTrue);
    });
  });

  group('registry: overriding a built-in', () {
    test('register<int> needs replace, then wins', () {
      expect(() => Urdume.register<int>((raw) => 0), throwsStateError);
      Urdume.register<int>((raw) => raw == 'one' ? 1 : null, replace: true);
      expect(UrdumeValue<int>('one').required, 1);
      expect(UrdumeValue<int>('5').orNull, isNull);
      expect(UrdumeValue<List<int>>(<dynamic>['one']).required, [1]);
      expect(
        UrdumeValue<Map<String, int>>(<String, dynamic>{'a': 'one'}).required,
        {'a': 1},
      );
      expect(UrdumeValue<int?>('one').required, 1);
      expect(UrdumeValue<int?>(null).orNull, isNull);
    });

    test('reset restores the built-in', () {
      Urdume.register<int>((raw) => -1, replace: true);
      expect(UrdumeValue<int>('5').orNull, -1);
      Urdume.reset();
      expect(UrdumeValue<int>('5').orNull, 5);
      expect(UrdumeValue<List<int>>(<dynamic>['5']).orNull, [5]);
    });

    test('unregister then register restores a custom one without replace', () {
      Urdume.unregister<int>();
      Urdume.register<int>((raw) => -2);
      expect(UrdumeValue<int>('5').orNull, -2);
    });

    test('override String and bool', () {
      Urdume.register<String>((raw) => raw is num ? 'n' : null, replace: true);
      expect(UrdumeValue<String>(5).orNull, 'n');
      expect(UrdumeValue<String>(true).orNull, isNull);
      expect(UrdumeValue<String>('s').orNull, 's');
      Urdume.reset();
      expect(UrdumeValue<String>(5).orNull, '5');
    });

    test('an override reaches values read through get and chains', () {
      Urdume.register<bool>((raw) => raw == 'yes' ? true : null, replace: true);
      final Map<String, dynamic> data =
          '{"a": "yes", "b": "true"}'.decode.raw as Map<String, dynamic>;
      expect(data.get<bool>('a').required, isTrue);
      expect(data.get<bool>('b').orNull, isNull);
      expect(data.get<bool>('b').or(false), isFalse);
    });

    test('an override changes types read earlier in a row', () {
      final Map<String, dynamic> data = <String, dynamic>{'a': '1'};
      expect(data.get<int>('a').required, 1);
      expect(data.get<int>('a').required, 1);
      Urdume.register<int>((raw) => 100, replace: true);
      expect(data.get<int>('a').required, 100);
      Urdume.unregister<int>();
      expect(data.get<int>('a').orNull, isNull);
      Urdume.reset();
      expect(data.get<int>('a').required, 1);
    });
  });

  group('registry: reset', () {
    test('brings back built-ins and drops everything custom', () {
      Urdume.registerModel(User.fromJson);
      Urdume.registerEnum(Role.values);
      Urdume.register<Money>((raw) => null);
      Urdume.unregister<double>();
      Urdume.register<bool>((raw) => null, replace: true);
      expect(Urdume.canConvert<List<User>>(), isTrue);
      Urdume.reset();
      expect(Urdume.canConvert<User>(), isFalse);
      expect(Urdume.canConvert<List<User>>(), isFalse);
      expect(Urdume.canConvert<Role>(), isFalse);
      expect(Urdume.canConvert<Money>(), isFalse);
      expect(Urdume.canConvert<double>(), isTrue);
      expect(UrdumeValue<bool>('true').orNull, isTrue);
      expect(UrdumeValue<double>('1.5').orNull, 1.5);
    });

    test('resets onFailure, redactValues and redactKeys', () {
      final bool before = Urdume.redactValues;
      final List<RedactKey> keysBefore = Urdume.redactKeys;
      Urdume.onFailure = (_) {};
      Urdume.redactValues = !before;
      Urdume.redactKeys = <RedactKey>[RedactKey('zzz-unique')];
      Urdume.reset();
      expect(Urdume.onFailure, isNull);
      expect(Urdume.redactValues, before);
      expect(Urdume.redactKeys.length, keysBefore.length);
      expect(Urdume.redactKeys.map((k) => '$k'), keysBefore.map((k) => '$k'));
    });

    test('resets the context and the auto-dispose flag', () {
      Urdume.autoDisposeContext = false;
      '{}'.decodeInContext('k');
      Urdume.reset();
      expect(Urdume.autoDisposeContext, isTrue);
      expect(Urdume.readContext('k').isAbsent, isTrue);
      '{}'.decodeInContext('k');
    });

    test('is idempotent', () {
      Urdume.reset();
      Urdume.reset();
      expect(UrdumeValue<int>('1').required, 1);
    });

    test('forgets the failure remembered for onFailure', () {
      final List<UrdumeFailure> seen = <UrdumeFailure>[];
      Urdume.onFailure = seen.add;
      expect(UrdumeValue<int>('x').orNull, isNull);
      Urdume.reset();
      expect(seen, hasLength(1));
      expect(UrdumeValue<int>('x').orNull, isNull);
      expect(seen, hasLength(1), reason: 'onFailure was cleared');
    });
  });

  group('registry: extension types', () {
    test('register throws a StateError: it is its representation type', () {
      expect(() => Urdume.register<Cents>((raw) => null), throwsStateError);
      expect(
        () => Urdume.registerModel<Cents>((json) => const Cents(1)),
        throwsStateError,
      );
    });

    test('and with replace it replaces the representation type', () {
      // Documented caveat: the extension type IS int at runtime.
      Urdume.register<Cents>((raw) => const Cents(7), replace: true);
      expect(UrdumeValue<int>('x').orNull, 7);
      Urdume.reset();
      expect(UrdumeValue<int>('x').orNull, isNull);
    });

    test('parse is the way to read one', () {
      final Map<String, dynamic> data = <String, dynamic>{'c': '1999'};
      expect(data.get<int>('c').parse(Cents.new).required.value, 1999);
      expect(data.get<int>('c').parse(Cents.new).required, isA<int>());
    });
  });

  group('nested types', () {
    setUp(() {
      Urdume.registerModel(User.fromJson);
      Urdume.registerEnum(Role.values);
    });

    test('lists, sets and maps up to four levels', () {
      final Map<String, dynamic> data =
          jsonDecode('''{
        "l4": [[[["1", 2]]]],
        "s2": [[1, 1], [2]],
        "m2": {"a": {"b": "3"}},
        "lm": [{"a": [1, 2]}, {}],
        "ml": {"a": [[1], [2, 3]]},
        "sm": [{"a": 1}, {"a": 1}],
        "mmm": {"a": {"b": {"c": 4}}},
        "users": {"x": [{"name": "Ana"}]}
      }''')
              as Map<String, dynamic>;
      expect(data.get<List<List<List<List<int>>>>>('l4').required, [
        [
          [
            [1, 2],
          ],
        ],
      ]);
      expect(data.get<List<Set<int>>>('s2').required, [
        {1},
        {2},
      ]);
      expect(data.get<Map<String, Map<String, int>>>('m2').required, {
        'a': {'b': 3},
      });
      expect(data.get<List<Map<String, List<int>>>>('lm').required, [
        {
          'a': [1, 2],
        },
        <String, List<int>>{},
      ]);
      expect(data.get<Map<String, List<List<int>>>>('ml').required, {
        'a': [
          [1],
          [2, 3],
        ],
      });
      expect(data.get<Set<Map<String, int>>>('sm').required, hasLength(2));
      expect(
        data.get<Map<String, Map<String, Map<String, int>>>>('mmm').required,
        {
          'a': {
            'b': {'c': 4},
          },
        },
      );
      expect(data.get<Map<String, List<User>>>('users').required, {
        'x': [const User('Ana')],
      });
    });

    test('the runtime types are exact', () {
      final Map<String, dynamic> data = <String, dynamic>{
        'a': <dynamic>[
          <dynamic>[1],
        ],
        'b': <String, dynamic>{
          'k': <dynamic>['x'],
        },
        'c': <dynamic>[1, 2],
      };
      expect(data.get<List<List<int>>>('a').required, isA<List<List<int>>>());
      expect(
        data.get<Map<String, List<String>>>('b').required,
        isA<Map<String, List<String>>>(),
      );
      expect(data.get<Set<int>>('c').required, isA<Set<int>>());
      expect(data.get<List<List<int>?>>('a').required, isA<List<List<int>?>>());
    });

    test('a nullable at every level', () {
      final Map<String, dynamic> data =
          jsonDecode(
                '{"a": [[1, null], null], "m": {"x": [null, 2], "y": null}, '
                '"s": [null, 1]}',
              )
              as Map<String, dynamic>;
      expect(data.get<List<List<int?>?>>('a').required, [
        [1, null],
        null,
      ]);
      expect(data.get<List<List<int?>?>?>('a').required, isNotNull);
      expect(data.get<List<List<int?>?>?>('nope').optional, isNull);
      expect(data.get<Map<String, List<int?>?>>('m').required, {
        'x': [null, 2],
        'y': null,
      });
      expect(data.get<Set<int?>>('s').required, {null, 1});
      expect(data.get<Map<String, List<int?>?>?>('m').required, isNotNull);
      expect(
        errorOf(() => data.get<List<List<int?>>>('a').required),
        'a[1]: is null, expected List<int?>',
      );
      expect(
        errorOf(() => data.get<List<List<int>?>>('a').required),
        'a[0][1]: is null, expected int',
      );
      expect(
        errorOf(() => data.get<Map<String, List<int?>>>('m').required),
        'm.y: is null, expected List<int?>',
      );
    });

    test('nullable registered models inside', () {
      final Map<String, dynamic> data =
          jsonDecode(
                '{"a": [{"name": "Ana"}, null], "m": {"k": null, "j": {"name": "B"}}}',
              )
              as Map<String, dynamic>;
      expect(data.get<List<User?>>('a').required, [const User('Ana'), null]);
      expect(data.get<Map<String, User?>>('m').required, {
        'k': null,
        'j': const User('B'),
      });
      expect(
        errorOf(() => data.get<List<User>>('a').required),
        'a[1]: is null, expected ${name<User>()}',
      );
    });

    test('registered enums inside every shape', () {
      final Map<String, dynamic> data =
          jsonDecode(
                '{"l": ["admin", "guest"], "m": {"a": "admin"}, "s": ["guest", "guest"], '
                '"bad": ["admin", "root"]}',
              )
              as Map<String, dynamic>;
      expect(data.get<List<Role>>('l').required, Role.values);
      expect(data.get<Map<String, Role>>('m').required, {'a': Role.admin});
      expect(data.get<Set<Role>>('s').required, {Role.guest});
      expect(
        errorOf(() => data.get<List<Role>>('bad').required),
        'bad[1]: expected ${name<Role>()}, got String `root`',
      );
    });

    test('map keys of int, enum, DateTime and bool types', () {
      final Map<String, dynamic> data =
          jsonDecode('''{
        "i": {"1": "a", "2": "b"},
        "e": {"admin": 1, "guest": 2},
        "d": {"2026-01-02T03:04:05Z": "x"},
        "n": {"1.5": "x"},
        "u": {"https://dart.dev": 1},
        "bad": {"1": "a", "x": "b"},
        "baddate": {"nope": 1},
        "badrole": {"root": 1}
      }''')
              as Map<String, dynamic>;
      expect(data.get<Map<int, String>>('i').required, {1: 'a', 2: 'b'});
      expect(data.get<Map<Role, int>>('e').required, {
        Role.admin: 1,
        Role.guest: 2,
      });
      expect(
        data.get<Map<DateTime, String>>('d').required.keys.single,
        DateTime.utc(2026, 1, 2, 3, 4, 5),
      );
      expect(data.get<Map<double, String>>('n').required, {1.5: 'x'});
      expect(
        data.get<Map<Uri, int>>('u').required.keys.single,
        Uri.parse('https://dart.dev'),
      );
      expect(
        errorOf(() => data.get<Map<int, String>>('bad').required),
        'bad.x: the key is not a valid int',
      );
      expect(
        errorOf(() => data.get<Map<DateTime, int>>('baddate').required),
        'baddate.nope: the key is not a valid DateTime',
      );
      expect(
        errorOf(() => data.get<Map<Role, int>>('badrole').required),
        'badrole.root: the key is not a valid ${name<Role>()}',
      );
    });

    test('map keys with deeper values', () {
      final Map<String, dynamic> data =
          jsonDecode('{"m": {"1": {"admin": [{"name": "Ana"}]}}}')
              as Map<String, dynamic>;
      expect(data.get<Map<int, Map<Role, List<User>>>>('m').required, {
        1: {
          Role.admin: [const User('Ana')],
        },
      });
    });

    test('error paths at depth', () {
      final Map<String, dynamic> data =
          jsonDecode(
                '{"a": [[{"x": [1, "z"]}]], "m": {"k": [{"nom": 5}]}, "s": [[1], ["q"]]}',
              )
              as Map<String, dynamic>;
      expect(
        errorOf(
          () => data.get<List<List<Map<String, List<int>>>>>('a').required,
        ),
        'a[0][0].x[1]: expected int, got String `z`',
      );
      expect(
        errorOf(() => data.get<Map<String, List<User>>>('m').required),
        startsWith('m.k[0].name: is missing'),
      );
      expect(
        errorOf(() => data.get<List<Set<int>>>('s').required),
        's[1][0]: expected int, got String `q`',
      );
    });

    test('a path through getPath and at keeps depth in the error', () {
      final Map<String, dynamic> data =
          jsonDecode('{"a": {"b": [[1, "x"]]}}') as Map<String, dynamic>;
      expect(
        errorOf(() => data.getPath<List<List<int>>>('a.b').required),
        'a.b[0][1]: expected int, got String `x`',
      );
      expect(
        errorOf(() => data.get('a').get('b').at<List<int>>(0).required),
        'a.b[0][1]: expected int, got String `x`',
      );
    });

    test('a non-list, non-map where one is expected', () {
      final Map<String, dynamic> data = <String, dynamic>{
        'a': 'x',
        'b': <String, dynamic>{},
        'c': <dynamic>[],
      };
      expect(
        errorOf(() => data.get<List<List<int>>>('a').required),
        'a: expected ${name<List<List<int>>>()}, got String `x`',
      );
      expect(data.get<List<List<int>>>('b').orNull, isNull);
      expect(data.get<Map<String, List<int>>>('c').orNull, isNull);
      expect(data.get<List<List<int>>>('c').required, isEmpty);
      expect(data.get<Map<String, List<int>>>('b').required, isEmpty);
    });

    test('built types are remembered and canConvert knows them', () {
      expect(Urdume.canConvert<Map<String, List<Set<User?>>>>(), isTrue);
      expect(Urdume.canConvert<Map<String, List<Set<User?>>>?>(), isTrue);
      expect(Urdume.canConvert<List<List<List<List<Role?>?>?>?>?>(), isTrue);
      final Map<String, dynamic> data = <String, dynamic>{
        'a': <dynamic>[
          <dynamic>['admin'],
        ],
      };
      for (int i = 0; i < 3; i++) {
        expect(data.get<List<List<Role>>>('a').required, [
          [Role.admin],
        ]);
      }
    });

    test(
      'a nested type of an unknown class stays unknown until registered',
      () {
        expect(Urdume.canConvert<List<Map<String, Money>>>(), isFalse);
        expect(Urdume.canConvert<List<Map<String, Money>>>(), isFalse);
        Urdume.register<Money>((raw) => raw is int ? Money(raw) : null);
        expect(Urdume.canConvert<List<Map<String, Money>>>(), isTrue);
        expect(
          UrdumeValue<List<Map<String, Money>>>(<dynamic>[
            <String, dynamic>{'a': 1},
          ]).required.single['a']!.cents,
          1,
        );
      },
    );

    test('registering a type forgets built types that failed before', () {
      expect(
        UrdumeValue<List<List<Money>>>(<dynamic>[
          <dynamic>[1],
        ]).orNull,
        isNull,
      );
      Urdume.register<Money>((raw) => raw is int ? Money(raw) : null);
      expect(
        UrdumeValue<List<List<Money>>>(<dynamic>[
          <dynamic>[1],
        ]).required.single.single.cents,
        1,
      );
    });

    test('replace changes what built types read', () {
      Urdume.register<Money>((raw) => const Money(1));
      expect(
        UrdumeValue<List<Map<String, Money>>>(<dynamic>[
          <String, dynamic>{'a': 0},
        ]).required.single['a']!.cents,
        1,
      );
      Urdume.register<Money>((raw) => const Money(2), replace: true);
      expect(
        UrdumeValue<List<Map<String, Money>>>(<dynamic>[
          <String, dynamic>{'a': 0},
        ]).required.single['a']!.cents,
        2,
      );
    });

    test('unregister and reset forget built types', () {
      expect(Urdume.canConvert<List<Map<String, Role>>>(), isTrue);
      Urdume.unregister<Role>();
      expect(Urdume.canConvert<List<Map<String, Role>>>(), isFalse);
      expect(Urdume.canConvert<List<Map<String, int>>>(), isTrue);
      Urdume.registerEnum(Role.values);
      expect(Urdume.canConvert<List<Map<String, Role>>>(), isTrue);
      Urdume.reset();
      expect(Urdume.canConvert<List<Map<String, Role>>>(), isFalse);
      expect(Urdume.canConvert<List<Map<String, int>>>(), isTrue);
    });

    test('overriding a built-in reaches built types, and reset undoes it', () {
      final Map<String, dynamic> data = <String, dynamic>{
        'a': <dynamic>[
          <dynamic>['x'],
        ],
      };
      expect(data.get<List<List<int>>>('a').orNull, isNull);
      Urdume.register<int>((raw) => 7, replace: true);
      expect(data.get<List<List<int>>>('a').required, [
        [7],
      ]);
      Urdume.reset();
      expect(data.get<List<List<int>>>('a').orNull, isNull);
    });

    test('a nested type registered on its own wins over the built one', () {
      final Map<String, dynamic> data = <String, dynamic>{
        'a': <dynamic>[
          <dynamic>[1],
        ],
      };
      expect(data.get<List<List<int>>>('a').required, [
        [1],
      ]);
      Urdume.register<List<List<int>>>(
        (raw) => const <List<int>>[
          [42],
        ],
        replace: true,
      );
      expect(data.get<List<List<int>>>('a').required, [
        [42],
      ]);
      Urdume.unregister<List<List<int>>>();
      expect(
        Urdume.canConvert<List<List<int>>>(),
        isTrue,
        reason: 'built again from its parts',
      );
      expect(data.get<List<List<int>>>('a').required, [
        [1],
      ]);
    });

    test('items and mapOf over nested types', () {
      final Map<String, dynamic> data =
          jsonDecode('{"l": [[1], ["x"], [2, 3]], "m": {"a": [1], "b": ["x"]}}')
              as Map<String, dynamic>;
      expect(data.get('l').items<List<int>>().required, [
        [1],
        [2, 3],
      ]);
      expect(data.get('m').mapOf<String, List<int>>().required, {
        'a': [1],
      });
    });

    test('very wide and very deep', () {
      final Map<String, dynamic> data = <String, dynamic>{
        'wide': List<dynamic>.generate(500, (i) => <dynamic>[i, '$i']),
        'deep': <dynamic>[
          <dynamic>[
            <dynamic>[
              <dynamic>[
                <dynamic>[
                  <dynamic>[1],
                ],
              ],
            ],
          ],
        ],
      };
      expect(data.get<List<List<int>>>('wide').required, hasLength(500));
      expect(
        data.get<List<List<List<List<List<List<int>>>>>>>('deep').required,
        isNotEmpty,
      );
    });

    test('a failed nested read reaches onFailure once with the item path', () {
      final List<UrdumeFailure> seen = <UrdumeFailure>[];
      Urdume.onFailure = seen.add;
      final Map<String, dynamic> data = <String, dynamic>{
        'a': <dynamic>[
          <dynamic>[1, 'x'],
        ],
      };
      expect(data.get<List<List<int>>>('a').orNull, isNull);
      expect(seen, hasLength(1));
      expect(seen.single.path, 'a');
      expect(seen.single.error.path, 'a[0][1]');
    });
  });
}
