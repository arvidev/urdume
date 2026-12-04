import 'package:test/test.dart';
import 'package:urdume/urdume.dart';

String? _message(Object? Function() read) {
  try {
    read();
    return null;
  } on UrdumeException catch (e) {
    return e.toString();
  }
}

void main() {
  setUp(Urdume.reset);
  tearDown(Urdume.reset);

  final Map<String, dynamic> data = {
    'id': '42',
    'nothing': null,
    'user': {
      'name': 'Ana',
      'address': {'city': 'Rio'},
      'tags': ['a', 'b'],
    },
    'users': [
      {'id': 1},
      {'id': 2},
    ],
    'a.b': 'dotted',
  };
  final UrdumeValue<dynamic> root = UrdumeValue<dynamic>(data);

  group('call on a Map', () {
    test('reads a single key, converted', () {
      expect(data<int>('id').required, 42);
      expect(data<String>('nope').orNull, isNull);
    });

    test('reads a path', () {
      expect(data<String>('user.address.city').required, 'Rio');
      expect(data<int>('users[1].id').required, 2);
    });

    test('chains, with the type on the last step', () {
      expect(data('user')('address')<String>('city').required, 'Rio');
      expect(data('user.address')<String>('city').required, 'Rio');
      expect(data('user')<String>('address.city').required, 'Rio');
      expect(data('users').at(0)<int>('id').required, 1);
      expect(data('user')('tags').items<String>().required, ['a', 'b']);
    });
  });

  group('call on a value', () {
    test('reads a single key and a path', () {
      expect(root<int>('id').required, 42);
      expect(root<String>('user.address.city').required, 'Rio');
      expect(root<String>('users[0].id').required, '1');
    });

    test('chains three levels', () {
      expect(root('user')('address')<String>('city').required, 'Rio');
    });
  });

  group('same result as get and getPath', () {
    test('a single key reads like get', () {
      for (final String key in ['id', 'nothing', 'nope']) {
        final UrdumeValue<int> viaCall = data<int>(key);
        final UrdumeValue<int> viaGet = data.get<int>(key);
        expect(viaCall.orNull, viaGet.orNull, reason: key);
        expect(viaCall.raw, viaGet.raw, reason: key);
        expect(viaCall.path, viaGet.path, reason: key);
        expect(viaCall.isAbsent, viaGet.isAbsent, reason: key);
      }
    });

    test('a path reads like getPath', () {
      for (final String path in ['user.name', 'users[1].id', 'user.nope.x']) {
        final UrdumeValue<String> viaCall = root<String>(path);
        final UrdumeValue<String> viaPath = root.getPath<String>(path);
        expect(viaCall.orNull, viaPath.orNull, reason: path);
        expect(viaCall.path, viaPath.path, reason: path);
        expect(viaCall.isAbsent, viaPath.isAbsent, reason: path);
      }
    });

    test('the empty path is the value itself, as in getPath', () {
      expect(data<Map<String, dynamic>>('').required, same(data));
      expect(root('user')<Map<String, dynamic>>('').required, data['user']);
    });

    test('a key with "." is a path: reading it as a key needs get', () {
      expect(data<String>('a.b').orNull, isNull);
      expect(data.get<String>('a.b').required, 'dotted');
    });

    test('a malformed path throws an ArgumentError, as in getPath', () {
      expect(() => data('a..b'), throwsArgumentError);
      expect(() => data('a]'), throwsArgumentError);
      expect(() => root('users[x]'), throwsArgumentError);
    });
  });

  group('errors', () {
    test('a missing step is reported with the whole path', () {
      expect(
        _message(() => data('user')('nope')<String>('city').required),
        _message(() => data.getPath<String>('user.nope.city').required),
      );
      expect(
        _message(() => root<String>('user.nope.city').required),
        contains('user.nope.city'),
      );
    });

    test('an invalid value is reported like get', () {
      expect(
        _message(() => data('user')<int>('name').required),
        _message(() => data.get('user').get<int>('name').required),
      );
    });
  });
}
