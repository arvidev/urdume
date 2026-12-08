# urdume benchmark

Compares urdume with [deep_pick](https://pub.dev/packages/deep_pick) and
hand-written Dart on the same reads: single fields, conversions, deep paths,
missing values, dates, lists, maps and errors. Not published with the
package.

```bash
dart pub get
dart compile exe bin/compare.dart -o compare && ./compare
```

Always run it compiled (as apps run in release mode): `dart run` uses the
JIT, whose numbers are noisier and do not reflect production. Each case runs
for about 200 ms per round, 5 rounds, and the table shows the median.

"Plain Dart" is hand-written casting (`json['a']?['b'] as String?`): the
floor, with none of the safety (wrong types throw `TypeError`, there are no
conversions and no paths in errors).

## Every operation

`bin/operations.dart` measures urdume alone, one case per operation (79 in
all): each terminal, each built-in conversion, dates, missing and invalid
values, the ones that throw, navigation, lists and maps of 1000 elements and
`decode`. Use it to compare two versions of the package: run it on each and
put the two outputs side by side.

```bash
dart compile exe bin/operations.dart -o operations
./operations            # every case, as name<TAB>nanoseconds
./operations getPath    # only the cases whose name contains "getPath"
```

Run the whole list when comparing versions: a case measured alone can come
out faster than the same case in the full run, so numbers from the two kinds
of run do not compare.
