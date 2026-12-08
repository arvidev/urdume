import 'package:test/test.dart';
import 'package:urdume/urdume.dart';

enum Role { admin, member }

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

void main() {
  late List<UrdumeFailure> failures;

  setUp(() {
    Urdume.reset();
    failures = <UrdumeFailure>[];
    Urdume.onFailure = failures.add;
  });

  tearDown(Urdume.reset);

  final Map<String, dynamic> data = {
    'ids': [1, null, 3, 'x'],
    'scores': {'a': 1, 'b': null, 'c': 'x', '7': null},
    'n': null,
  };

  group('items', () {
    test('a nullable type keeps null items, unreported', () {
      expect(data.get('ids').items<int?>().required, [1, null, 3]);
      expect(failures.single.path, 'ids[3]');
      expect(failures.single.operation, UrdumeOperation.items);
    });

    test('dynamic keeps null items too', () {
      expect(data.get('ids').items<dynamic>().required, [1, null, 3, 'x']);
      expect(failures, isEmpty);
    });

    test('a non-nullable type still skips and reports them', () {
      expect(data.get('ids').items<int>().required, [1, 3]);
      expect(failures.map((f) => f.path), ['ids[1]', 'ids[3]']);
    });

    test('with a reader, null items are still skipped', () {
      expect(
        data.get('ids').items<int?>((item) => item.to<int>().orNull).required,
        [1, 3],
      );
    });
  });

  group('entries and mapOf', () {
    test('a nullable value type keeps null values, unreported', () {
      expect(data.get('scores').entries<int?>().required, {
        'a': 1,
        'b': null,
        '7': null,
      });
      expect(failures.single.path, 'scores.c');
    });

    test(
      'mapOf keeps null values and still skips keys that do not convert',
      () {
        expect(data.get('scores').mapOf<int?, int?>().required, {7: null});
        expect(failures.map((f) => f.path), [
          'scores.a',
          'scores.b',
          'scores.c',
        ]);
        failures.clear();
        expect(data.get('scores').mapOf<String, int?>().required, {
          'a': 1,
          'b': null,
          '7': null,
        });
        expect(failures.single.path, 'scores.c');
      },
    );

    test('with a reader, null values are still skipped', () {
      expect(
        data
            .get('scores')
            .entries<int?>((value) => value.to<int>().orNull)
            .required,
        {'a': 1},
      );
      expect(
        data
            .get('scores')
            .mapOf<String, int?>((value) => value.to<int>().orNull)
            .required,
        {'a': 1},
      );
    });
  });

  group('get<List<T?>>', () {
    test('keeps null items, all or nothing', () {
      expect(
        <String, dynamic>{
          'ids': [1, null, '3'],
        }.get<List<int?>>('ids').required,
        [1, null, 3],
      );
      expect(
        <String, dynamic>{
          'ids': [null],
        }.get<List<int?>?>('ids').required,
        [null],
      );
      expect(
        <String, dynamic>{
          'ids': <Object?>{'1', null},
        }.get<List<int?>>('ids').required,
        [1, null],
      );
      expect(data.get<List<int?>>('ids').orNull, isNull);
      expect(data.get<List<int?>>('n').optional, isNull);
      expect(data.get<List<int?>>('scores').orNull, isNull);
    });

    test('a present invalid item makes the whole value invalid', () {
      expect(
        () => data.get<List<int?>>('ids').required,
        throwsA(
          isA<UrdumeException>()
              .having((e) => e.path, 'path', 'ids[3]')
              .having(
                (e) => e.message,
                'message',
                'expected int?, got String `x`',
              ),
        ),
      );
    });

    test('works for registered types, models and enums', () {
      Urdume.registerModel(User.fromJson);
      Urdume.registerEnum(Role.values);
      expect(
        UrdumeValue<List<User?>>(<Object?>[
          {'name': 'Ana'},
          null,
        ]).required,
        [const User('Ana'), null],
      );
      expect(
        () => UrdumeValue<List<User?>>(<Object?>[
          null,
          {'nope': 1},
        ]).required,
        throwsA(
          isA<UrdumeException>().having((e) => e.path, 'path', '[1].name'),
        ),
      );
      expect(UrdumeValue<List<Role?>>(<Object?>['admin', null]).required, [
        Role.admin,
        null,
      ]);
      expect(Urdume.canConvert<List<Role?>>(), isTrue);
      expect(Urdume.canConvert<List<Role?>?>(), isTrue);
      Urdume.unregister<Role>();
      expect(Urdume.canConvert<List<Role?>>(), isFalse);
      expect(Urdume.canConvert<List<Role?>?>(), isFalse);
    });
  });

  group('required with a nullable type', () {
    final Map<String, dynamic> json = {
      'n': null,
      'v': 1,
      'bad': 'x',
      'list': [null],
      'user': null,
    };

    test('JSON null gives null, a value gives the value', () {
      expect(json.get<int?>('n').required, isNull);
      expect(json.get<int?>('v').required, 1);
      expect(json.get('list').at<int?>(0).required, isNull);
      expect(json.getPath<int?>('list[0]').required, isNull);
      expect(UrdumeValue<int?>(null).required, isNull);
      expect(failures, isEmpty);
    });

    test('an absent key throws "is missing", and is reported', () {
      expect(
        () => json.get<int?>('nope').required,
        throwsA(
          isA<UrdumeException>()
              .having((e) => e.path, 'path', 'nope')
              .having((e) => e.message, 'message', startsWith('is missing'))
              .having((e) => e.message, 'message', contains('expected int?'))
              .having((e) => e.hint, 'hint', isNotNull),
        ),
      );
      expect(failures.single.operation, UrdumeOperation.required);
    });

    test('below a missing or null step, or past the end of a list', () {
      expect(() => json.getPath<int?>('user.id').required, throwsA(anything));
      expect(
        () => json.get('user').get<int?>('id').required,
        throwsA(anything),
      );
      expect(() => json.get('list').at<int?>(1).required, throwsA(anything));
    });

    test('also with no type and with Object?', () {
      expect(json.get('n').required, isNull);
      expect(json.get<Object?>('n').required, isNull);
      expect(
        () => json.get('nope').required,
        throwsA(
          isA<UrdumeException>().having(
            (e) => e.message,
            'message',
            startsWith('is missing, expected dynamic'),
          ),
        ),
      );
      expect(() => json.get<Object?>('nope').required, throwsA(anything));
    });

    test('optional and orNull still give null when absent', () {
      expect(json.get<int?>('nope').optional, isNull);
      expect(json.get<int?>('nope').orNull, isNull);
      expect(json.get<int?>('bad').orNull, isNull);
      expect(() => json.get<int?>('bad').optional, throwsA(anything));
      expect(() => json.get<int?>('bad').required, throwsA(anything));
    });
  });

  group('where and parse see JSON null', () {
    final Map<String, dynamic> nulls = {'n': null};

    String messageOf(Object? Function() read) {
      try {
        read();
      } on UrdumeException catch (e) {
        return e.message;
      }
      fail('expected an UrdumeException');
    }

    test('where tests JSON null for T? and dynamic', () {
      expect(
        messageOf(() => nulls.get<int?>('n').where((_) => false).required),
        'failed validation',
      );
      expect(
        messageOf(() => nulls.get('n').where((v) => v != null).required),
        'failed validation',
      );
      expect(nulls.get<int?>('n').where((v) => v == null).required, isNull);
    });

    test('parse turns JSON null into a value, or keeps it null', () {
      expect(nulls.get<int?>('n').parse<int>((x) => x ?? 99).required, 99);
      expect(
        nulls.get('n').parse<String>((x) => x == null ? 'none' : '$x').required,
        'none',
      );
      expect(nulls.get<int?>('n').parse<int?>((x) => x).required, isNull);
      expect(nulls.get<int?>('n').parse<int?>((x) => x).isAbsent, isFalse);
      expect(
        messageOf(() => nulls.get<int?>('n').parse<int>((x) => x).required),
        'could not be parsed into int',
      );
      expect(failures.single.operation, UrdumeOperation.required);
    });

    test('nothing runs for a non-nullable type or an absent value', () {
      bool called = false;
      bool run(Object? _) => called = true;
      expect(
        messageOf(() => nulls.get<int>('n').where(run).required),
        'is null, expected int',
      );
      expect(
        messageOf(() => nulls.get<int?>('nope').where(run).required),
        startsWith('is missing'),
      );
      nulls.get<int?>('nope').parse(run).orNull;
      expect(called, isFalse);
    });
  });

  group('blankAsNull', () {
    final Map<String, dynamic> texts = {
      'empty': '',
      'spaces': ' \t\n',
      'name': ' Ana ',
    };

    test('reads a blank string as null, without a failure', () {
      expect(texts.get<String>('empty').blankAsNull.orNull, isNull);
      expect(texts.get<String>('spaces').blankAsNull.or('-'), '-');
      expect(texts.get<String>('spaces').blankAsNull.optional, isNull);
      expect(texts.get<String?>('empty').blankAsNull.required, isNull);
      expect(texts.get<String>('empty').blankAsNull.isAbsent, isFalse);
      expect(failures, isEmpty);
    });

    test('keeps any other string, and missing stays missing', () {
      expect(texts.get<String>('name').blankAsNull.required, ' Ana ');
      expect(texts.get<String>('nope').blankAsNull.isAbsent, isTrue);
    });

    test('required says the value is blank', () {
      expect(
        () => texts.get<String>('spaces').blankAsNull.required,
        throwsA(
          isA<UrdumeException>()
              .having((e) => e.path, 'path', 'spaces')
              .having((e) => e.message, 'message', 'is blank, expected String'),
        ),
      );
      expect(failures.single.operation, UrdumeOperation.required);
    });

    test('a read below it says it is a string', () {
      for (final UrdumeValue<String> spaces in <UrdumeValue<String>>[
        texts.get<String>('spaces'),
        texts.get<String>('spaces').blankAsNull,
      ]) {
        expect(
          () => spaces.get<int>('x').required,
          throwsA(
            isA<UrdumeException>()
                .having((e) => e.path, 'path', 'spaces.x')
                .having(
                  (e) => e.message,
                  'message',
                  'is missing, expected int '
                      '(spaces is a string, not a JSON object)',
                ),
          ),
        );
      }
    });
  });
}
