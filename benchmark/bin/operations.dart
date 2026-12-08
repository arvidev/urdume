// Times every urdume operation on its own, to track the package's speed
// from one version to the next.
//
// Run it compiled, as an app runs in release mode:
//
//   cd benchmark && dart pub get
//   dart compile exe bin/operations.dart -o operations && ./operations
//
// Times are the median of 5 rounds, in nanoseconds per call. Pass a word to
// run only the cases whose name contains it: `./operations date`.
import 'dart:convert';

import 'package:urdume/urdume.dart';

enum Role { admin, guest }

final class Member {
  const Member(this.name, this.age);

  factory Member.fromJson(Map<String, dynamic> json) =>
      Member(json.get<String>('name').required, json.get<int>('age').required);

  final String name;
  final int age;
}

final Map<String, dynamic> json =
    jsonDecode(
          jsonEncode({
            'id': 42,
            'code': '42',
            'price': 4.5,
            'priceText': '4.5',
            'whole': 4.0,
            'active': true,
            'activeText': 'true',
            'name': 'Ana',
            'nothing': null,
            'createdAt': '2026-11-27T10:00:00Z',
            'createdMillis': '2026-11-27T10:00:00.123Z',
            'createdLocal': '2026-11-27 10:00:00.123456',
            'createdOffset': '2026-11-27T10:00:00+02:00',
            'day': '2026-11-27',
            'epoch': 1795773600000,
            'epochSeconds': 1795773600,
            'blank': '  ',
            'httpDate': 'Fri, 27 Nov 2026 10:00:00 GMT',
            'site': 'https://example.com/a?b=c',
            'role': 'admin',
            'owner': {
              'name': 'Ana',
              'age': 30,
              'address': {'city': 'Rio'},
            },
            'ids': [for (int i = 0; i < 1000; i++) i],
            'mixed': [for (int i = 0; i < 1000; i++) i.isEven ? i : '$i'],
            'names': [for (int i = 0; i < 1000; i++) 'm$i'],
            'prices': [for (int i = 0; i < 1000; i++) i + 0.5],
            'members': [
              for (int i = 0; i < 1000; i++) {'name': 'm$i', 'age': i},
            ],
            'scores': {for (int i = 0; i < 1000; i++) 'k$i': i},
            'byId': {for (int i = 0; i < 1000; i++) '$i': i},
          }),
        )
        as Map<String, dynamic>;

final String body = jsonEncode({
  'id': 42,
  'owner': {'name': 'Ana', 'age': 30},
  'tags': ['a', 'b', 'c'],
});

final UrdumeValue<dynamic> root = UrdumeValue<dynamic>(json);
final UrdumeValue<int> id = json.get<int>('id');
final UrdumeValue<double> price = json.get<double>('price');

int _thrown(Object? Function() read) {
  try {
    read();
    return 0;
  } on UrdumeException catch (e) {
    return e.toString().length;
  }
}

int _observed(Object? Function() read) {
  int seen = 0;
  Urdume.onFailure = (failure) => seen += failure.path.length;
  read();
  Urdume.onFailure = null;
  return seen;
}

final Map<String, int Function()> cases = <String, int Function()>{
  // ── One field, already the right type ───────────────────────────────────
  'get<int>.or': () => json.get<int>('id').or(0),
  'get<int>.orNull': () => json.get<int>('id').orNull ?? 0,
  'get<int>.orElse': () => json.get<int>('id').orElse(() => 0),
  'get<int>.required': () => json.get<int>('id').required,
  'get<int>.optional': () => json.get<int>('id').optional ?? 0,
  'get<int?>.required': () => json.get<int?>('id').required ?? 0,
  'get<String>.or': () => json.get<String>('name').or('').length,
  'get<double>.or': () => json.get<double>('price').or(0).toInt(),
  'get<num>.or': () => json.get<num>('price').or(0).toInt(),
  'get<bool>.or': () => json.get<bool>('active').or(false) ? 1 : 0,
  'get (dynamic).raw': () => json.get('id').raw.hashCode,
  'get<Map<String, dynamic>>.or': () =>
      json.get<Map<String, dynamic>>('owner').or(const {}).length,
  'UrdumeValue(map).get<int>.or': () =>
      UrdumeValue<dynamic>(json).get<int>('id').or(0),
  'value.get<int>.or': () => root.get<int>('id').or(0),

  // ── One field, converted ────────────────────────────────────────────────
  '"42" -> int': () => json.get<int>('code').or(0),
  '4.5 -> int': () => json.get<double>('price').truncated.or(0),
  '42 -> double': () => json.get<double>('id').or(0).toInt(),
  '"4.5" -> double': () => json.get<double>('priceText').or(0).toInt(),
  '"4.5" -> num': () => json.get<num>('priceText').or(0).toInt(),
  '"true" -> bool': () => json.get<bool>('activeText').or(false) ? 1 : 0,
  '42 -> String': () => json.get<String>('id').or('').length,
  'ISO date (Z) -> DateTime': () =>
      json.get<DateTime>('createdAt').required.day,
  'ISO date (.123Z) -> DateTime': () =>
      json.get<DateTime>('createdMillis').required.day,
  'ISO date (local, micros) -> DateTime': () =>
      json.get<DateTime>('createdLocal').required.day,
  'ISO date (+02:00) -> DateTime': () =>
      json.get<DateTime>('createdOffset').required.day,
  'ISO day -> DateTime': () => json.get<DateTime>('day').required.day,
  'epoch ms -> DateTime': () => json.get<DateTime>('epoch').required.day,
  'epoch s -> DateTime (fromSeconds)': () =>
      json.get<DateTime>('epochSeconds').fromSeconds.required.day,
  'HTTP date -> DateTime': () => json.get<DateTime>('httpDate').required.day,
  'String -> Uri': () => json.get<Uri>('site').required.port,
  'String -> enum': () => json.get<Role>('role').required.index,
  'Map -> model': () => json.get<Member>('owner').required.age,

  // ── Missing, null and invalid ───────────────────────────────────────────
  'missing key .orNull': () => json.get<int>('nope').orNull ?? 1,
  'missing key .or': () => json.get<int>('nope').or(1),
  'missing key .optional': () => json.get<int>('nope').optional ?? 1,
  'null value .orNull': () => json.get<int>('nothing').orNull ?? 1,
  'invalid value .orNull': () => json.get<int>('name').orNull ?? 1,
  'invalid value .or': () => json.get<int>('name').or(1),
  'invalid value .orNull, observed': () =>
      _observed(() => json.get<int>('name').orNull),
  'missing .required (throws)': () =>
      _thrown(() => json.get<int>('nope').required),
  'missing deep .required (throws)': () =>
      _thrown(() => json.getPath<String>('owner.nope.city').required),
  'invalid .required (throws)': () =>
      _thrown(() => json.get<int>('name').required),
  'invalid .optional (throws)': () =>
      _thrown(() => json.get<int>('name').optional),

  // ── Navigating ──────────────────────────────────────────────────────────
  'get.get.get<String> (3 levels)': () =>
      json.get('owner').get('address').get<String>('city').or('').length,
  'getPath (3 levels)': () =>
      json.getPath<String>('owner.address.city').or('').length,
  'getPath (1 level)': () => json.getPath<int>('id').or(0),
  'getPath with index': () =>
      json.getPath<String>('members[10].name').or('').length,
  'getPath missing': () =>
      json.getPath<String>('owner.nope.city').orNull?.length ?? 1,
  'value.getPath (2 levels)': () =>
      root.getPath<String>('owner.name').or('').length,
  'call (1 level)': () => json<int>('id').or(0),
  'call (3 levels)': () => json<String>('owner.address.city').or('').length,
  'call.call.call (3 levels)': () =>
      json('owner')('address')<String>('city').or('').length,
  'at<int>': () => json.get('ids').at<int>(5).or(0),
  'getAny (second key)': () => json.getAny<int>(['ID', 'id']).or(0),
  'getAny (first key)': () => json.getAny<int>(['id', 'ID']).or(0),

  // ── Transforming ────────────────────────────────────────────────────────
  'to<String>': () => id.to<String>().or('').length,
  'parse': () => id.parse((v) => v * 2).or(0),
  'where': () => id.where((v) => v > 0).or(0),
  'truncated (int)': () => id.truncated.or(0),
  'truncated (4.0)': () => json.get<double>('whole').truncated.or(0),
  'blankAsNull': () => json.get<String>('blank').blankAsNull.or('-').length,

  // ── Lists and maps of 1000 ──────────────────────────────────────────────
  'items<int> (1000 ints)': () => json.get('ids').items<int>().required.length,
  'items<int> (half strings)': () =>
      json.get('mixed').items<int>().required.length,
  'items<String> (1000)': () =>
      json.get('names').items<String>().required.length,
  'items<double> (1000)': () =>
      json.get('prices').items<double>().required.length,
  'items(read) (1000 models)': () => json
      .get('members')
      .items(
        (m) =>
            Member(m.get<String>('name').required, m.get<int>('age').required),
      )
      .required
      .length,
  'itemsWhere(read) (1000 models)': () => json
      .get('members')
      .itemsWhere(
        (m) => m.get<int>('age').or(0).isEven,
        (m) =>
            Member(m.get<String>('name').required, m.get<int>('age').required),
      )
      .required
      .length,
  'items<Member> (1000, registered)': () =>
      json.get('members').items<Member>().required.length,
  'get<List<int>> (1000 ints)': () =>
      json.get<List<int>>('ids').required.length,
  'get<List<int>> (half strings)': () =>
      json.get<List<int>>('mixed').required.length,
  'get<List<String>> (1000)': () =>
      json.get<List<String>>('names').required.length,
  'get<List<Member>> (1000)': () =>
      json.get<List<Member>>('members').required.length,
  'entries<int> (1000)': () =>
      json.get('scores').entries<int>().required.length,
  'entries(read) (1000)': () => json
      .get('scores')
      .entries<int>((v) => v.to<int>().orNull)
      .required
      .length,
  'mapOf<int, int> (1000)': () =>
      json.get('byId').mapOf<int, int>().required.length,
  'mapOf<String, int> (1000)': () =>
      json.get('scores').mapOf<String, int>().required.length,
  'items<int> (1000 invalid), observed': () =>
      _observed(() => json.get('names').items<int>().required),

  // ── Decoding ────────────────────────────────────────────────────────────
  'decode (small body)': () => body.decode.get<int>('id').or(0),
  'decode (invalid JSON)': () => '{oops'.decode.get<int>('id').or(1),
};

int sink = 0;

/// Nanoseconds per call of [body], measured for about [ms] milliseconds.
double measure(int Function() body, {int ms = 120}) {
  for (int i = 0; i < 300; i++) {
    sink ^= body();
  }
  int reps = 1;
  while (true) {
    final Stopwatch sw = Stopwatch()..start();
    for (int i = 0; i < reps; i++) {
      sink ^= body();
    }
    sw.stop();
    if (sw.elapsedMilliseconds >= ms) {
      return sw.elapsedMicroseconds * 1000 / reps;
    }
    reps *= 2;
  }
}

double median(List<double> xs) => (xs.toList()..sort())[xs.length ~/ 2];

void main(List<String> args) {
  Urdume.registerModel(Member.fromJson);
  Urdume.registerEnum(Role.values);
  final String only = args.isEmpty ? '' : args.first;
  for (final MapEntry<String, int Function()> c in cases.entries) {
    if (!c.key.contains(only)) continue;
    final List<double> rounds = <double>[
      for (int round = 0; round < 5; round++) measure(c.value),
    ];
    print('${c.key}\t${median(rounds).toStringAsFixed(1)}');
  }
  if (sink == 42) print('');
}
