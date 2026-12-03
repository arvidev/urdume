// Compares urdume with deep_pick and hand-written Dart on the same reads.
//
// Run it compiled, as an app runs in release mode:
//
//   cd benchmark && dart pub get
//   dart compile exe bin/compare.dart -o compare && ./compare
//
// Each case reads the same decoded JSON and returns the same result in the
// three styles. Times are the median of 5 rounds, in nanoseconds per read.
import 'dart:convert';

import 'package:deep_pick/deep_pick.dart';
import 'package:urdume/urdume.dart';

final class Member {
  const Member(this.name, this.age);
  final String name;
  final int age;
}

final Map<String, dynamic> json =
    jsonDecode(
          jsonEncode({
            'id': 42,
            'code': '42',
            'createdAt': '2026-11-27T10:00:00Z',
            'owner': {
              'name': 'Ana',
              'address': {'city': 'Rio'},
            },
            'ids': [for (int i = 0; i < 1000; i++) i.isEven ? i : '$i'],
            'members': [
              for (int i = 0; i < 1000; i++) {'name': 'm$i', 'age': i},
            ],
            'scores': {for (int i = 0; i < 1000; i++) 'k$i': i},
          }),
        )
        as Map<String, dynamic>;

/// One read in the three styles. Each function returns something derived
/// from the result, so the compiler cannot drop the work.
final class Case {
  const Case(this.name, this.plain, this.urdume, this.deepPick);
  final String name;
  final int Function() plain;
  final int Function() urdume;
  final int Function() deepPick;
}

int _plainInt(Object? v) => switch (v) {
  final int i => i,
  final String s => int.parse(s),
  _ => throw const FormatException('not an int'),
};

final List<Case> cases = <Case>[
  Case(
    'int field',
    () => (json['id'] as int?) ?? 0,
    () => json.get<int>('id').or(0),
    () => pick(json, 'id').asIntOrNull() ?? 0,
  ),
  Case(
    '"42" -> int',
    () => int.tryParse(json['code'] as String? ?? '') ?? 0,
    () => json.get<int>('code').or(0),
    () => pick(json, 'code').asIntOrNull() ?? 0,
  ),
  Case(
    '3 levels deep (owner.address.city)',
    () => (json['owner']?['address']?['city'] as String?)?.length ?? 0,
    () => json.getPath<String>('owner.address.city').orNull?.length ?? 0,
    () => pick(json, 'owner', 'address', 'city').asStringOrNull()?.length ?? 0,
  ),
  Case(
    'missing, 3 levels -> null',
    () => (json['owner']?['nope']?['city'] as String?)?.length ?? 1,
    () => json.getPath<String>('owner.nope.city').orNull?.length ?? 1,
    () => pick(json, 'owner', 'nope', 'city').asStringOrNull()?.length ?? 1,
  ),
  Case(
    'ISO date -> DateTime',
    () => DateTime.parse(json['createdAt'] as String).day,
    () => json.get<DateTime>('createdAt').required.day,
    () => pick(json, 'createdAt').asDateTimeOrThrow().day,
  ),
  Case(
    'list of 1000 ints (half are strings)',
    () => [for (final Object? v in json['ids'] as List) _plainInt(v)].length,
    () => json.get('ids').items<int>().required.length,
    () => pick(json, 'ids').asListOrThrow((p) => p.asIntOrThrow()).length,
  ),
  Case(
    'list of 1000 models',
    () => [
      for (final Object? m in json['members'] as List)
        Member((m as Map<String, dynamic>)['name'] as String, m['age'] as int),
    ].length,
    () => json
        .get('members')
        .items(
          (m) => Member(
            m.get<String>('name').required,
            m.get<int>('age').required,
          ),
        )
        .required
        .length,
    () => pick(json, 'members')
        .asListOrThrow(
          (p) => Member(p('name').asStringOrThrow(), p('age').asIntOrThrow()),
        )
        .length,
  ),
  Case(
    'map of 1000 entries -> Map<String, int>',
    () => <String, int>{
      for (final MapEntry<String, dynamic> e
          in (json['scores'] as Map<String, dynamic>).entries)
        e.key: e.value as int,
    }.length,
    () => json.get('scores').entries<int>().required.length,
    () => pick(
      json,
      'scores',
    ).asJsonObjectOrThrow(mapValue: (p) => p.asIntOrThrow()).length,
  ),
  Case(
    'required on a missing value (throws)',
    () {
      try {
        return (json['owner']['nope'] as String).length;
      } on TypeError catch (e) {
        return e.toString().length;
      }
    },
    () {
      try {
        return json.getPath<String>('owner.nope').required.length;
      } on UrdumeException catch (e) {
        return e.toString().length;
      }
    },
    () {
      try {
        return pick(json, 'owner', 'nope').asStringOrThrow().length;
      } on PickException catch (e) {
        return e.toString().length;
      }
    },
  ),
];

int sink = 0;

/// Nanoseconds per call of [body], measured for about [ms] milliseconds.
double measure(int Function() body, {int ms = 200}) {
  for (int i = 0; i < 2000; i++) {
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

String fmt(double ns) => ns >= 10000
    ? '${(ns / 1000).toStringAsFixed(1)} µs'
    : '${ns.toStringAsFixed(0)} ns';

void main() {
  print('| Read | Plain Dart | urdume | deep_pick | urdume vs deep_pick |');
  print('|---|---:|---:|---:|---:|');
  for (final Case c in cases) {
    final List<double> plain = <double>[], ur = <double>[], dp = <double>[];
    for (int round = 0; round < 5; round++) {
      plain.add(measure(c.plain));
      ur.add(measure(c.urdume));
      dp.add(measure(c.deepPick));
    }
    final double u = median(ur), d = median(dp);
    final String ratio = u <= d
        ? '${(d / u).toStringAsFixed(1)}x faster'
        : '${(u / d).toStringAsFixed(1)}x slower';
    print(
      '| ${c.name} | ${fmt(median(plain))} | ${fmt(u)} | ${fmt(d)} | $ratio |',
    );
  }
  if (sink == 42) print('');
}
