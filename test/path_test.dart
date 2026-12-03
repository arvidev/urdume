import 'package:test/test.dart';
import 'package:urdume/urdume.dart';

void main() {
  late List<UrdumeFailure> failures;

  setUp(() {
    Urdume.reset();
    failures = <UrdumeFailure>[];
    Urdume.onFailure = failures.add;
  });

  tearDown(Urdume.reset);

  final Map<String, dynamic> data = {
    'settings': {
      'theme': 'dark',
      'limits': {'daily': '100'},
    },
    'members': [
      {'name': 'Bia'},
      {'age': 3},
    ],
    'matrix': [
      [1, 2],
      [3, '4'],
    ],
    'a.b': 'dotted key',
    'weird': {'x[0]': 'bracket key'},
  };

  group('getPath reads', () {
    test('nested keys', () {
      expect(data.getPath<String>('settings.theme').required, 'dark');
      expect(data.getPath<int>('settings.limits.daily').required, 100);
    });

    test('list indexes, nested and at the start', () {
      expect(data.getPath<String>('members[0].name').required, 'Bia');
      expect(data.getPath<int>('matrix[1][1]').required, 4);
      expect(
        UrdumeValue<dynamic>(<dynamic>[
          {'id': 7},
        ]).getPath<int>('[0].id').required,
        7,
      );
      expect(
        UrdumeValue<dynamic>(<dynamic>[5]).getPath<int>('[0]').required,
        5,
      );
    });

    test('from any value, relative to it', () {
      final UrdumeValue<dynamic> settings = data.get('settings');
      final UrdumeValue<int> daily = settings.getPath<int>('limits.daily');
      expect(daily.required, 100);
      expect(daily.path, 'settings.limits.daily');
    });

    test('an empty path reads the value itself again', () {
      expect(
        data.get('settings').get('theme').getPath<String>('').required,
        'dark',
      );
      expect(UrdumeValue<dynamic>('7').getPath<int>('').required, 7);
      expect(
        <String, dynamic>{'a': 1}.getPath<Map<String, dynamic>>('').required,
        {'a': 1},
      );
      expect(<String, dynamic>{'a': 1}.getPath<int>('').orNull, isNull);
    });

    test('a single key reads exactly like get', () {
      final UrdumeValue<String> viaPath = data.getPath<String>('a');
      final UrdumeValue<String> viaGet = data.get<String>('a');
      expect(viaPath.orNull, isNull);
      expect(viaPath.path, 'a');
      expect(viaPath.key, 'a');
      expect(_message(() => viaPath.required), _message(() => viaGet.required));

      final Map<String, dynamic> flat = {'name': 'Bia', 'age': '3'};
      expect(flat.getPath<String>('name').required, 'Bia');
      expect(flat.getPath<int>('age').required, 3);
      expect(flat.getPath<int>('age').key, 'age');
      expect(flat.getPath<int>('age').path, 'age');
      expect(flat.getPath('name').get<int>('x').path, 'name.x');
      expect(UrdumeValue<dynamic>(flat).getPath<int>('age').required, 3);
      expect(
        _message(() => flat.getPath<int>('name').required),
        _message(() => flat.get<int>('name').required),
      );
    });

    test(
      'a path keeps its key, path and parent in the values read from it',
      () {
        final UrdumeValue<dynamic> limits = data.getPath('settings.limits');
        expect(limits.key, 'limits');
        expect(limits.path, 'settings.limits');
        expect(limits.get<int>('daily').required, 100);
        expect(limits.get<int>('daily').path, 'settings.limits.daily');
        expect(limits.to<Map<String, dynamic>>().path, 'settings.limits');
        expect(limits.to<Map<String, dynamic>>().key, 'limits');
        expect(limits.entries<int>().path, 'settings.limits');
        expect(limits.getPath<int>('').key, 'limits');
        expect(
          _message(() => limits.get<int>('weekly').required),
          _message(
            () =>
                data.get('settings').get('limits').get<int>('weekly').required,
          ),
        );
        final UrdumeValue<dynamic> second = data.getPath('members[1]');
        expect(second.key, 1);
        expect(second.path, 'members[1]');
        expect(second.get<int>('age').required, 3);
        expect(
          _message(() => second.get<String>('name').required),
          _message(
            () => data.get('members').at(1).get<String>('name').required,
          ),
        );
      },
    );

    test('the same path read again gives the same result', () {
      for (int i = 0; i < 3; i++) {
        expect(data.getPath<int>('settings.limits.daily').required, 100);
        expect(data.getPath<String>('members[0].name').required, 'Bia');
      }
    });

    test('many different paths (built at runtime) all read correctly', () {
      final Map<String, dynamic> wide = {
        'rows': [
          for (int i = 0; i < 200; i++) {'v': i},
        ],
      };
      for (int round = 0; round < 2; round++) {
        for (int i = 0; i < 200; i++) {
          expect(wide.getPath<int>('rows[$i].v').required, i);
        }
      }
    });

    test('long indexes are read exactly', () {
      final UrdumeValue<int> far = UrdumeValue<dynamic>(<dynamic>[
        1,
      ]).getPath<int>('[1234567890123456]');
      expect(far.orNull, isNull);
      expect(far.path, '[1234567890123456]');
      expect(
        () => data.getPath<int>('members[99999999999999999999]'),
        throwsArgumentError,
      );
    });

    test('keys may contain spaces, dashes and other characters', () {
      expect(
        <String, dynamic>{
          'first name': {'é-ok_1': true},
        }.getPath<bool>('first name.é-ok_1').required,
        isTrue,
      );
    });
  });

  group('getPath is the same as the chain', () {
    final Map<String, String> pairs = <String, String>{
      'settings.theme': 'get(settings).get(theme)',
      'settings.limits.daily': 'get(settings).get(limits).get(daily)',
      'members[1].name': 'get(members).at(1).get(name)',
      'members[9].name': 'get(members).at(9).get(name)',
      'matrix[1][0]': 'get(matrix).at(1).at(0)',
      'nope.deeper': 'get(nope).get(deeper)',
      'settings.theme.x': 'get(settings).get(theme).get(x)',
    };
    final Map<String, UrdumeValue<int>> chains = <String, UrdumeValue<int>>{
      'settings.theme': data.get('settings').get<int>('theme'),
      'settings.limits.daily': data
          .get('settings')
          .get('limits')
          .get<int>('daily'),
      'members[1].name': data.get('members').at(1).get<int>('name'),
      'members[9].name': data.get('members').at(9).get<int>('name'),
      'matrix[1][0]': data.get('matrix').at(1).at<int>(0),
      'nope.deeper': data.get('nope').get<int>('deeper'),
      'settings.theme.x': data.get('settings').get('theme').get<int>('x'),
    };

    for (final String path in pairs.keys) {
      test('$path == ${pairs[path]}', () {
        final UrdumeValue<int> viaPath = data.getPath<int>(path);
        final UrdumeValue<int> viaChain = chains[path]!;
        expect(viaPath.orNull, viaChain.orNull);
        expect(viaPath.raw, viaChain.raw);
        expect(viaPath.path, viaChain.path);
        expect(viaPath.key, viaChain.key);
        expect(viaPath.path, path);
        expect(
          _message(() => viaPath.required),
          _message(() => viaChain.required),
        );
      });
    }

    test('errors from a failed source follow the path too', () {
      expect(
        () => 'oops'.decode.getPath<String>('a.b[0]').required,
        throwsA(
          isA<UrdumeException>().having(
            (e) => e.message,
            'message',
            startsWith('invalid JSON'),
          ),
        ),
      );
      final UrdumeValue<String> rejected = data
          .get('settings')
          .where((_) => false)
          .getPath<String>('theme');
      expect(rejected.orNull, isNull);
    });

    test('navigating never reports to onFailure; terminals do', () {
      final UrdumeValue<int> theme = data.getPath<int>('settings.theme');
      expect(failures, isEmpty);
      theme.orNull;
      expect(failures.single.path, 'settings.theme');
      expect(failures.single.key, 'theme');
    });
  });

  group('keys getPath cannot express', () {
    test('a dot or bracket inside a key needs get', () {
      expect(data.getPath<String>('a.b').orNull, isNull);
      expect(data.get<String>('a.b').required, 'dotted key');
      expect(data.get('weird').get<String>('x[0]').required, 'bracket key');
    });
  });

  group('malformed paths throw an ArgumentError', () {
    for (final String path in <String>[
      '.',
      '.a',
      'a.',
      'a..b',
      'a.[0]',
      'a[',
      'a[0',
      'a[]',
      'a[x]',
      'a[-1]',
      'a[01]',
      'a[+1]',
      'a[ 1]',
      'a]',
      'a[0]b',
      ']',
      '[0]]',
    ]) {
      test('"$path"', () {
        expect(
          () => data.getPath<Object>(path),
          throwsA(
            isA<ArgumentError>().having(
              (e) => e.message,
              'message',
              startsWith('invalid path: '),
            ),
          ),
        );
      });
    }

    test('the message says what is wrong and where', () {
      expect(
        () => data.getPath<Object>('a..b'),
        throwsA(
          isA<ArgumentError>().having(
            (e) => e.message,
            'message',
            'invalid path: empty key at 2',
          ),
        ),
      );
      expect(
        () => data.getPath<Object>('members[x]'),
        throwsA(
          isA<ArgumentError>().having(
            (e) => e.message,
            'message',
            'invalid path: "[x]" is not a list index',
          ),
        ),
      );
    });
  });
}

String _message(void Function() read) {
  try {
    read();
    return 'no error';
  } on UrdumeException catch (e) {
    return e.toString();
  }
}
