# urdume

[![pub package](https://img.shields.io/pub/v/urdume.svg)](https://pub.dev/packages/urdume)
[![CI](https://github.com/arvidev/urdume/actions/workflows/ci.yml/badge.svg)](https://github.com/arvidev/urdume/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)

Read values out of decoded JSON safely, with one small fluent API.

```dart
final root = response.body.decode;

final name = root.get<String>('name').required;   // String, or a clear error
final age = root.get<int>('age').or(0);           // "42" works too
final city = root.get('address').get<String>('city').orNull;
```

- **Fast.** Faster than [deep_pick](https://pub.dev/packages/deep_pick) in
  every case we measured (1.3x to 3.1x), and a single field costs about
  13 ns, against 7 ns for unsafe hand-written casting
  ([benchmark](#performance)).
- **Zero dependencies, zero code generation, no reflection.** Works in Dart
  and Flutter, on every platform.
- **One generic API.** `get<T>` plus five terminals, instead of a method per
  type and outcome.
- **Nothing throws unless you ask for it.** You pick `orNull`, `or`,
  `orElse`, `optional` or `required` for each field.
- **Lenient where APIs are sloppy.** `"42"` reads as `int`, `"TRUE"` as
  `bool`, `1999` as `String`, ISO and HTTP dates and epoch milliseconds as
  `DateTime`.
- **Errors that say where, why and what to do,** without leaking personal
  data when you don't want them to:
  `UrdumeException at owner.address.city: is missing, expected String (owner.address is null)`.

It fits best with dynamic, partially typed or inconsistent APIs, where full
code-generated models are too heavy or too brittle.

## Installation

```bash
dart pub add urdume
```

```bash
flutter pub add urdume
```

```dart
import 'package:urdume/urdume.dart';
```

Requires Dart 3.8 or later (Flutter 3.32 or later).

## Quick start

Start from a JSON string with `.decode`, from any decoded `Map` with `get`,
or wrap any decoded value with `UrdumeValue(...)`:

```dart
final root = body.decode;                          // String -> UrdumeValue
final Map<String, dynamic> data = jsonDecode(body);
data.get<int>('age');                              // Map -> UrdumeValue<int>
UrdumeValue(jsonDecode(body)).at(0);               // List or primitive root
```

`get<T>` returns an `UrdumeValue<T>`: the raw value, its conversion to `T`
(if possible) and the path it came from. Finish with one terminal:

| Terminal | Missing | Present but invalid | Returns |
|---|---|---|---|
| `orNull` | `null` | `null` | `T?` |
| `or(fallback)` | `fallback` | `fallback` | `T` |
| `orElse(() => ...)` | calls it | calls it | `T` |
| `optional` | `null` | throws `UrdumeException` | `T?` |
| `required` | throws `UrdumeException` | throws `UrdumeException` | `T` |

```dart
data.get<String>('nickname').orNull;            // String?
data.get<int>('age').or(0);                     // int
data.get<DateTime>('seenAt').orElse(DateTime.now);
data.get<String>('id').required;                // String, or throws
data.get<int>('age').optional;                  // null when absent, throws on "abc"
```

`orNull` is the "null on error" terminal: use it when you don't care why a
value is unusable. `optional` is for fields that may be absent but must be
right when they show up. `required` is for fields your code cannot work
without.

## Navigating

```dart
data.get('user').get<String>('name').orNull;           // nested objects
data.get('users').at(0).get<String>('name').orNull;    // list items
data.getAny<String>(['first_name', 'firstName']).orNull; // inconsistent keys
```

Or read a whole path at once, in the same format error messages use:

```dart
data.getPath<String>('user.address.city').orNull;
data.getPath<String>('users[0].name').orNull;
data.get('user').getPath<int>('limits.daily').or(0); // relative to any value
```

`getPath` is exactly the equivalent chain of `get` and `at`: same result,
same `path` and same errors. A malformed path (`a..b`, `a[x]`, `a[-1]`) is a
programming error and throws an `ArgumentError`. A key that itself contains
`.`, `[` or `]` can't be written in a path: use `get` for that step.

Navigation never throws. A missing key, an out-of-range index or a value of
the wrong shape just reads as missing, and the path keeps track of where you
are (`users[0].name`).

Each value also exposes `raw` (the unconverted JSON), `path` and `key` (the
last step of the path):

```dart
final age = data.get('user').get('age');
age.raw;              // "30"
age.path;             // "user.age"
age.key;              // "age" (an int index after at, null at the root)
age.to<int>().orNull; // 30, reads the same raw value as another type
```

## Built-in conversions

| Type | Accepts |
|---|---|
| `int` | `int`, finite `double` (truncated: `3.7 -> 3`, or rejected with [`onlyInt`](#whole-numbers-only)), integer `String` (trimmed) |
| `double` | finite `num`, finite numeric `String` (trimmed) |
| `num` | finite `num`, finite numeric `String` (trimmed) |
| `bool` | `bool`, `"true"`/`"false"` (trimmed, any case), `1`/`0` |
| `String` | `String`, finite `num` |
| `DateTime` | ISO-8601 `String`; RFC 1123 / RFC 2822 (HTTP `Date`, RSS, e-mail), RFC 850 and `asctime` strings (as UTC); epoch **milliseconds** `int` (as UTC). Strings are trimmed |
| `Uri` | `String` (trimmed) |
| `Map<String, dynamic>` | any `Map` with `String` keys |
| `Map<String, Object?>` | any `Map` with `String` keys |
| `List<E>` | any list whose items all convert to `E` |

Every type also works nullable (`int?`) and as a list (`List<int>`). A value
that already is a `T` is always accepted, so `get<Object>` or
`get<List<dynamic>>` simply return the raw value. `NaN` and infinities are
never accepted as numbers.

Dates come in many shapes; all of these read as the same `DateTime`:

```dart
'2015-10-21T07:28:00Z'            // ISO 8601
'Wed, 21 Oct 2015 07:28:00 GMT'   // RFC 1123: HTTP Date header, RSS pubDate
'Wed, 21 Oct 2015 09:28:00 +0200' // RFC 2822: e-mail
'Wednesday, 21-Oct-15 07:28:00 GMT' // RFC 850
1445412480000                     // epoch milliseconds
```

If your API sends epoch **seconds**, say so with `parse`:

```dart
data.get<int>('expiresAt').parse(
  (s) => DateTime.fromMillisecondsSinceEpoch(s * 1000, isUtc: true),
);
```

### Whole numbers only

`get<int>` reads `4.9` as `4`, like `num.toInt()`. When losing the decimals
would be a bug (cents, quantities, ids), add `onlyInt`:

```dart
data.get<int>('quantity').onlyInt.required; // 4, 4.0 and "4" read as 4; 4.9 throws
data.get<int>('quantity').onlyInt.or(0);    // 4.9 gives 0 (and is reported)
```

`4.0` is accepted on purpose: on the web every JSON number is a JavaScript
double, so refusing it would make the same JSON read differently per
platform.

## Lists and maps

Choose how strict a collection should be:

```dart
data.get<List<int>>('ids').orNull;             // all-or-nothing: null if any item fails
data.get('ids').items<int>().or([]);           // skips the items that fail
data.get('scores').entries<int>().or({});      // Map<String, int>, skips failing entries
data.get('shoes').mapOf<int, Shoe>().or({});   // Map<int, Shoe>: keys converted too
```

`mapOf<K, V>` converts the keys like `get<K>` converts values, so
`{"421": {...}}` becomes `Map<int, Shoe>` and `{"admin": true}` becomes
`Map<Role, bool>` with a registered enum. Entries whose key or value fails
are skipped.

`items`, `entries` and `mapOf` can also build each element from its own
`UrdumeValue`, with its own path:

```dart
data.get('cards').items((card) => Card(card.get<String>('title').required));
data.get('users').entries((user) => user.get<String>('name').orNull);
data.get('byId').mapOf<int, String>((user) => user.get<String>('name').orNull);
```

An element whose reader returns `null` or throws an `Exception` is skipped
(and reported to `Urdume.onFailure`, see below).

## Transforming and validating

```dart
data.get<int>('cents').parse((c) => c / 100).or(0);        // UrdumeValue<double>
data.get<String>('id').parse(UserId.new).required;         // your own wrapper
data.get<int>('age').where((a) => a >= 0).required;        // validation
data.get<String>('email').where((e) => e.contains('@')).orNull;
```

When `parse` returns `null` or `where` rejects the value, it reads as
invalid: `orNull` gives `null`, while `required` and `optional` throw
`could not be parsed into R` or `failed validation`. Values read from a
rejected object are invalid too, so a filtered-out object never leaks its
fields.

## Your own types

Register once, at app start:

```dart
void main() {
  Urdume.registerModel(User.fromJson);                     // get<User>, get<List<User>>
  Urdume.registerEnum(Role.values);                        // "admin" -> Role.admin
  Urdume.registerEnum(Status.values, caseSensitive: false); // "ACTIVE" -> Status.active
  Urdume.registerEnum(Priority.values, by: (p) => p.code); // "P1" -> Priority.high
  Urdume.register<Money>((raw) => raw is int ? Money(raw) : null);
  runApp(const App());
}
```

Then use them like any built-in type:

```dart
final class User {
  const User({required this.name, required this.role});

  factory User.fromJson(Map<String, dynamic> json) => User(
    name: json.get<String>('name').required,
    role: json.get<Role>('role').or(Role.member),
  );

  final String name;
  final Role role;
}

data.get<User>('owner').required;
data.get<List<User>>('members').or(const []);
data.get('members').items<User>().or(const []);
```

Some rules keep the registry predictable:

- **Registering a type twice throws a `StateError`.** Pass `replace: true`
  to replace it on purpose, built-ins included.
- **Extension types are rejected.** At runtime `extension type Cents(int _)`
  *is* `int`, so registering it would replace the `int` converter. Read those
  with `parse`: `data.get<int>('price').parse(Cents.new)`.
- **Register non-nullable types** (`Money`, not `Money?`). The nullable type
  and the lists are covered for you.
- **Two enum values with the same key throw an `ArgumentError`.**

`Urdume.canConvert<T>()` tells you whether a type is known.
`Urdume.unregister<T>()` and `Urdume.reset()` undo registrations, which keeps
tests isolated:

```dart
setUp(() => Urdume.registerModel(User.fromJson));
tearDown(Urdume.reset);
```

## Errors

`required`, and `optional` on invalid values, throw an `UrdumeException`
with the `path`, a `message` and, for missing values, a `hint`:

```text
UrdumeException at user.age: expected int, got String `abc`
UrdumeException at user.name: is null, expected String
UrdumeException at owner.address.city: is missing, expected String (owner.address is null)
UrdumeException at members[5].name: is missing, expected String (no index 5 in members, which has 3 items)
UrdumeException at user.email: is missing, expected String (no key "email" in user, which has "name", "mail")
UrdumeException at price: expected Money, got int `1999` (no converter registered for Money; see Urdume.register)
UrdumeException at <root>: invalid JSON: Unexpected end of input (offset 9)
```

`required` on a missing value adds a second line:

```text
Hint: use optional, orNull or or(...) if the value can be absent.
```

A few things make the errors more useful:

- **"Null" and "missing" are told apart.** `is null` means the key is there
  and holds JSON `null`. `is missing` means the path could not be followed,
  and the parentheses say where it stopped and what was there: a `null`
  parent, a key that does not exist (with the keys that do), an index out of
  range (with the list size), or a value of the wrong kind.
- **Errors from inside models point at the field that broke.** When
  `User.fromJson` fails on `name`, `data.get<List<User>>('members').required`
  reports `members[1].name`, not just "expected List<User>".
- **A failure follows the chain.** If the JSON is invalid, every value read
  from it reports `invalid JSON`, never a misleading "is missing".
- **Long values are shortened** in messages, so large payloads don't flood
  your logs.

Callbacks you pass to `parse`, `where`, `items`, `entries`, `mapOf` and
custom converters turn an `Exception` into an empty value. Programming
`Error`s (`StateError`, `TypeError`, `RangeError`...) are never swallowed.

### Keeping personal data out of errors

Messages quote the value that failed and the keys around a missing one.
That helps while developing, but messages end up in logs and crash
reporters, and API responses carry personal data. Turn on `redactValues` to
keep paths, types and counts, and drop values and keys:

```dart
Urdume.redactValues = kReleaseMode;
```

```text
UrdumeException at user.email: expected int, got String `jane@example.com`  // off
UrdumeException at user.email: expected int, got String (value hidden)      // on
UrdumeException at user.age: is missing, expected int (no key "age" in user, which has 2 keys)
```

Or turn it on at build time, so it holds from the first read and in every
isolate (`compute`, `Isolate.run`):

```bash
flutter build apk --dart-define=urdume.redactValues=true
```

An invalid JSON string then reports only `invalid JSON` and the offset: the
platform's own reason is left out, because on the web it quotes the source.

It only changes the text of messages: your `Urdume.onFailure` listener still
receives the raw value and decides what to log. `Urdume.reset()` restores
the build-time default.

## Observing failures

Fallbacks keep your app running when the data is wrong, but they also hide
the problem. Set `Urdume.onFailure` to log or monitor every failed read,
including the ones that `orNull`, `or` and `items` swallow:

```dart
Urdume.onFailure = (failure) {
  logger.warning(
    '${failure.operation.name} ${failure.path} (${failure.type}): '
    '${failure.error.message}, raw: ${failure.raw}',
  );
};
```

Each `UrdumeFailure` carries:

| Field | Example |
|---|---|
| `operation` | `UrdumeOperation.orNull`, `or`, `orElse`, `optional`, `required`, `items`, `entries` (also used by `mapOf`) |
| `path` / `key` | `members[1]` / `1` |
| `raw` | `{age: 3}` |
| `type` | `User` |
| `error` | the `UrdumeException`, e.g. at `members[1].name` |
| `fallback` | the value returned instead by `or` / `orElse` |
| `willThrow` | `true` for `required` and `optional` |

It is reported when a terminal reads a present but invalid value (or one
from a failed source, like invalid JSON), when `required` reads a missing
value, and when `items`, `entries` or `mapOf` skip an element. Missing values read
with `orNull`, `or`, `orElse` or `optional` are expected, so they are not
reported.

The listener only observes; it cannot change results. Failures inside your
`fromJson` are reported once, by the outer read, with the full path. Without
a listener (the default) this costs nothing. `Urdume.reset()` clears it.

## Performance

Reading the same decoded JSON in the three styles, compiled to native code
(`dart compile exe`), median of 5 rounds on an Apple M4 with Dart 3.14:

| Read | Plain Dart | urdume | deep_pick 1.4.0 | urdume vs deep_pick |
|---|---:|---:|---:|---:|
| int field | 7 ns | 10 ns | 31 ns | 3.2x faster |
| `"42"` -> int | 11 ns | 21 ns | 36 ns | 1.7x faster |
| 3 levels deep (`owner.address.city`) | 23 ns | 36 ns | 55 ns | 1.6x faster |
| missing, 3 levels -> null | 12 ns | 22 ns | 51 ns | 2.3x faster |
| ISO date -> `DateTime` | 550 ns | 52 ns | 1706 ns | 32.8x faster |
| list of 1000 ints (half are strings) | 8.4 µs | 14.6 µs | 43.6 µs | 3.0x faster |
| list of 1000 models | 19.0 µs | 33.8 µs | 149.8 µs | 4.4x faster |
| map of 1000 entries -> `Map<String, int>` | 25.7 µs | 26.1 µs | 103.1 µs | 3.9x faster |
| `required` on a missing value (throws) | 1.7 µs | 1.6 µs | 4.0 µs | 2.6x faster |

"Plain Dart" is hand-written casting (`json['owner']?['address']?['city'] as String?`):
the floor, with none of the safety. The date row is the exception: plain
Dart there is `DateTime.parse`, which matches a regular expression, and
urdume reads the usual shapes straight from the characters. The code is in
[`benchmark/`](https://github.com/arvidev/urdume/tree/main/benchmark); run it
on your machine with:

```bash
cd benchmark && dart pub get
dart compile exe bin/compare.dart -o compare && ./compare
```

`bin/operations.dart`, in the same folder, measures every operation of the
package on its own (73 cases), to compare one version of urdume with
another.

What keeps it fast:

- No dependencies, so it adds nothing to your dependency tree.
- `UrdumeValue` is an
  [extension type](https://dart.dev/language/extension-types) over a record,
  with no wrapper class. A read used right away
  (`json.get<int>('age').or(0)`) is compiled in place, and the compiler
  can then drop the record too, so nothing is allocated.
- Values that already have the right type are returned as they are, without
  copying or looking anything up. Conversions are a single map lookup by
  type, and converting the same type again skips even that.
- ISO 8601 dates in their usual shapes (`2024-05-01T10:30:00Z`, fractions,
  offsets, date only) and the standard HTTP date are read straight from the
  characters. With a time zone that is about 10x faster than
  `DateTime.parse`; without one about 2x, because Dart still has to look up
  the local offset. Every other shape goes through `DateTime.parse`, with
  the same result.
- `items`, `entries` and `mapOf` convert each element inside the loop; a
  value per element is only built when you pass a reader.
- Paths (`owner.address.city`) and detailed error messages are only built
  when `required` or `optional` actually throw, a listener asks for them, or
  you read `.path`, so the happy path pays nothing for them.
- `getPath` walks the raw JSON and builds only the final value, and it
  remembers the last 64 paths it split, so a path written as a literal is
  parsed once.
- `map.get(...)` reads straight from the map, without wrapping it first.

`.decode` decodes the string each time you access it, so keep the root in a
variable when you read more than one field.

Compiling reads in place costs code size. On arm64, in a release build, a
read takes about 180 bytes of the app, the same as the hand-written cast;
in urdume 1.1.0 and in deep_pick, which call a function instead, it takes
about 110. An app with 1,000 reads carries about 70 KB more than with
urdume 1.1.0.

## Coming from deep_pick

| deep_pick | urdume |
|---|---|
| `pick(json, 'a', 'b').asStringOrNull()` | `json.getPath<String>('a.b').orNull` |
| `pick(json, 'a', 0, 'b').asIntOrThrow()` | `json.getPath<int>('a[0].b').required` |
| `pick(json, 'n').asIntOrNull() ?? 0` | `json.get<int>('n').or(0)` |
| `pick(json, 'on').asBoolOrFalse()` | `json.get<bool>('on').or(false)` |
| `pick(json, 'at').asDateTimeOrNull()` | `json.get<DateTime>('at').orNull` |
| `pick(json, 'ids').asListOrEmpty((p) => p.asIntOrThrow())` | `json.get('ids').items<int>().or([])` |
| `pick(json, 'users').asListOrEmpty(User.fromPick)` | `json.get<List<User>>('users').or([])`, or `items(...)` with a reader |
| `pick(json, 'm').asJsonObjectOrEmpty(mapValue: ...)` | `json.get('m').entries(...).or({})` |
| `pick(json, 'm').asMapOrEmpty(mapKey: ..., mapValue: ...)` | `json.get('m').mapOf<K, V>(...).or({})` |
| `pick(json, 'id').letOrNull((p) => UserId(p.asStringOrThrow()))` | `json.get<String>('id').parse(UserId.new).orNull` |
| `asIntOrThrow()` on `4.9` (throws) | `get<int>('n').onlyInt.required` |
| `.redactValues()` / `--dart-define=deep_pick.redactValues=true` | `Urdume.redactValues` / `--dart-define=urdume.redactValues=true` |
| extensions on `Pick` for your types | `Urdume.register`, `registerModel`, `registerEnum`, then `get<T>` |

On top of that, urdume has `getAny` for inconsistent key names, `where` for
validation, `Urdume.onFailure` to see the failures that fallbacks hide, and
`.decode`, which never throws on invalid JSON.

## Limitations

- The registry and `onFailure` are global to the isolate. Set them up at
  startup, not per request.
- `get<List<List<int>>>` and `get<List<int?>>` are not converted (a value of
  exactly that type is still accepted). Use `items` with a reader instead.
- `get` and `getAny` look up exact keys: `get('a.b')` reads the key
  `"a.b"`. Use `getPath('a.b')` to walk `a` then `b`.

## License

MIT. See [LICENSE](LICENSE).
