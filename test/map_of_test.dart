import 'package:test/test.dart';
import 'package:urdume/urdume.dart';

enum Role { admin, member }

final class Shoe {
  const Shoe(this.name);

  factory Shoe.fromJson(Map<String, dynamic> json) =>
      Shoe(json.get<String>('name').required);

  final String name;

  @override
  bool operator ==(Object other) => other is Shoe && other.name == name;

  @override
  int get hashCode => name.hashCode;
}

void main() {
  late List<UrdumeFailure> failures;

  setUp(() {
    Urdume.reset();
    Urdume.registerEnum(Role.values);
    Urdume.registerModel(Shoe.fromJson);
    failures = <UrdumeFailure>[];
    Urdume.onFailure = failures.add;
  });

  tearDown(Urdume.reset);

  final Map<String, dynamic> data = {
    'shoes': {
      '421': {'name': 'Zoom'},
      '532': {'name': 'Boost'},
    },
    'flags': {'admin': true, 'member': 'false', 'guest': true},
    'prices': {'1': '9.90', ' 2 ': 5, 'x': 1, '3': 'free'},
    'same': {'1': 'a', ' 1': 'b'},
    'mixed': <dynamic, dynamic>{'1': 'a', 2: 'b'},
    'empty': <String, dynamic>{},
    'list': [1, 2],
  };

  test('converts keys and values', () {
    expect(data.get('shoes').mapOf<int, Shoe>().required, {
      421: const Shoe('Zoom'),
      532: const Shoe('Boost'),
    });
    expect(failures, isEmpty);
  });

  test('works with enums and the built-in conversions', () {
    final Map<Role, bool> flags = data
        .get('flags')
        .mapOf<Role, bool>()
        .required;
    expect(flags, {Role.admin: true, Role.member: false});
  });

  test('with K = String, matches entries', () {
    expect(
      data.get('prices').mapOf<String, double>().required,
      data.get('prices').entries<double>().required,
    );
  });

  test('skips and reports keys and values that do not convert', () {
    expect(data.get('prices').mapOf<int, double>().required, {1: 9.9, 2: 5.0});
    expect(failures.map((f) => '${f.operation.name} ${f.path} ${f.type}'), [
      'entries prices.x int',
      'entries prices.3 double',
    ]);
    expect(failures.first.key, 'x');
    expect(failures.first.raw, 1);
    expect(failures.first.error.message, 'skipped, the key is not a valid int');
    expect(failures.first.error.path, 'prices.x');
  });

  test('builds values with a reader', () {
    expect(
      data
          .get('shoes')
          .mapOf<int, String>((v) => v.get<String>('name').orNull)
          .required,
      {421: 'Zoom', 532: 'Boost'},
    );
  });

  test('the later entry wins when two keys convert to the same key', () {
    expect(data.get('same').mapOf<int, String>().required, {1: 'b'});
  });

  test('ignores keys that are not strings', () {
    expect(data.get('mixed').mapOf<int, String>().required, {1: 'a'});
    expect(failures, isEmpty);
  });

  test('is empty for an empty object, missing or invalid otherwise', () {
    expect(data.get('empty').mapOf<int, int>().required, isEmpty);
    expect(data.get('nope').mapOf<int, int>().optional, isNull);
    expect(
      () => data.get('list').mapOf<int, int>().optional,
      throwsA(
        isA<UrdumeException>().having(
          (e) => e.message,
          'message',
          // The type name is the platform's: `List<int>` on the VM,
          // `JSArray<int>` when compiled to JavaScript.
          'expected a JSON object, got ${data['list'].runtimeType} `[1, 2]`',
        ),
      ),
    );
  });

  test('carries the error of a failed source', () {
    expect(
      () => 'oops'.decode.mapOf<int, int>().required,
      throwsA(
        isA<UrdumeException>().having(
          (e) => e.message,
          'message',
          startsWith('invalid JSON'),
        ),
      ),
    );
  });

  test('costs nothing extra without a listener', () {
    Urdume.onFailure = null;
    expect(data.get('prices').mapOf<int, double>().required, hasLength(2));
  });
}
