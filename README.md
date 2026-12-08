# urdume

[![pub package](https://img.shields.io/pub/v/urdume.svg)](https://pub.dev/packages/urdume)
[![CI](https://github.com/arvidev/urdume/actions/workflows/ci.yml/badge.svg)](https://github.com/arvidev/urdume/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](https://github.com/arvidev/urdume/blob/main/LICENSE)

Read values out of decoded JSON safely, with one small fluent API.

```dart
final root = response.body.decode;

final name = root.get<String>('name').required;   // String, or a clear error
final age = root.get<int>('age').or(0);           // "42" works too
final city = root.get('address').get<String>('city').orNull;
```

- **No dependencies, no code generation, no reflection.** Tested on the
  Dart VM, in JavaScript and in WebAssembly.
- **One generic API.** `get<T>` plus five terminals, instead of a method per
  type and outcome.
- **Nothing throws unless you ask for it.** You pick `orNull`, `or`,
  `orElse`, `optional` or `required` for each field.
- **Lenient where APIs are sloppy, never where data would be lost.**
  `"42"` reads as `int`, `"TRUE"` as `bool`, `1999` as `String`, ISO and
  HTTP dates and epoch milliseconds as `DateTime`; `4.9` is not an `int`.
- **Errors that say where and why,** and can keep personal data out of your
  logs:
  `UrdumeException at owner.address.city: is missing, expected String (owner.address is null)`.

It fits best with dynamic, partially typed or inconsistent APIs, where full
code-generated models are too heavy or too brittle.

## Installation

```bash
dart pub add urdume      # or: flutter pub add urdume
```

```dart
import 'package:urdume/urdume.dart';
```

Requires Dart 3.8 or later (Flutter 3.32 or later).

## Quick start

Start from a JSON string or UTF-8 bytes with `.decode`, from any decoded
`Map` with `get`, or wrap any decoded value with `UrdumeValue(...)`:

```dart
final root = body.decode;                          // String -> UrdumeValue
final fromBytes = bodyBytes.decode;                // UTF-8 bytes -> UrdumeValue
final Map<String, dynamic> data = jsonDecode(body);
data.get<int>('age');                              // Map -> UrdumeValue<int>
UrdumeValue(jsonDecode(body)).at(0);               // List or primitive root
```

`decodeJson()` does the same as `.decode`, as a method (`staticDecode()` is
its old name). Pass `source:` to label the payload: every exception and
failure read from it then says where it came from.

```dart
final root = body.decodeJson(source: 'GET /orders');
// UrdumeException [GET /orders] at items[2].price: expected int, got String `abc`
```

For a large body, `decodeIsolated` decodes it in a separate isolate, so
it doesn't block the UI. It takes a little longer in total (it starts an
isolate), so keep `.decode` for small bodies. On the web, which has no
isolates, it decodes on the current thread.

```dart
final root = await body.decodeIsolated();          // never throws, like .decode
final fromBytes = await bodyBytes.decodeIsolated(source: 'GET /feed');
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

Use `orNull` when you don't care why a value is unusable, `optional` for
fields that may be absent but must be right when they show up, and
`required` for fields your code cannot work without.

### Nullable types

With `T?`, JSON `null` is a valid value. Only `required` tells it from an
absent key (here `get<int?>`):

| Terminal | Absent | JSON `null` | Valid | Invalid |
|---|---|---|---|---|
| `required` | throws | `null` | value | throws |
| `optional` | `null` | `null` | value | throws |
| `orNull` | `null` | `null` | value | `null` |

The same holds for `get` with no type (`dynamic`) and `Object?`. Absent
means the key or index is not there, or a step above it is missing or
`null`.

## Navigating

```dart
data.get('user').get<String>('name').orNull;           // nested objects
data.get('users').at(0).get<String>('name').orNull;    // list items
data.getAny<String>(['first_name', 'firstName']).orNull; // inconsistent keys
```

`getAny` picks the first key that holds a value, even one that does not
convert (then `required` throws and `orNull` gives `null`). Else the first
key that holds `null`. With none of them there, it is absent, and the error
lists every key. With no keys at all, it is absent.

Or read a whole path at once, in the same format error messages use:

```dart
data.getPath<String>('user.address.city').orNull;
data.getPath<String>('users[0].name').orNull;
data.get('user').getPath<int>('limits.daily').or(0); // relative to any value
```

`getPath` is the same as the chain of `get` and `at`: same result, same
`path` and same errors. A malformed path (`a..b`, `a[x]`, `a[-1]`) is a
programming error and throws an `ArgumentError`. A key that itself contains
`.`, `[` or `]` can't be written in a path: use `get` for that step.

For short, call the map or the value itself: a single key reads like `get`
and a path like `getPath`. The type goes on the last step:

```dart
data<String>('user.address.city').orNull;
data('user')('address')<String>('city').orNull;
data('users').at(0)<String>('name').orNull;
```

Navigation never throws: a missing key, an out-of-range index or a value of
the wrong shape just reads as missing.

Each value also exposes `raw` (the unconverted JSON), `path`, `key` (the
last step of the path) and `isAbsent`:

```dart
final age = data.get('user').get('age');
age.raw;              // "30"
age.path;             // "user.age"
age.key;              // "age" (an int index after at, null at the root)
age.isAbsent;         // false; true when the key is not there, not even as null
age.to<int>().orNull; // 30, reads the same raw value as another type
```

## Built-in conversions

| Type | Accepts |
|---|---|
| `int` | `int`, decimal integer `String` (trimmed). Never a `double`: see [decimals](#decimals-and-epoch-seconds) |
| `double` | finite `num`, finite numeric `String` (trimmed) |
| `num` | finite `num`, finite decimal numeric `String` (trimmed) |
| `BigInt` | `int`, whole finite `double`, decimal integer `String` (trimmed) |
| `bool` | `bool`, `"true"`/`"false"` (trimmed, any case), `1`/`0`, `"1"`/`"0"` (trimmed) |
| `String` | `String`, finite `num` |
| `DateTime` | ISO-8601 `String` with every field in range (`2026-02-31` is invalid); RFC 1123 / RFC 2822 (HTTP `Date`, RSS, e-mail: `Wed, 21 Oct 2015 07:28:00 GMT`), RFC 850 and `asctime` strings (as UTC, zone in any case); epoch **milliseconds** number (as UTC, a fraction kept to the microsecond). Strings are trimmed |
| `Uri` | non-blank `String` (trimmed) |
| `Map<String, dynamic>`, `Map<String, Object?>` | any `Map` with `String` keys |
| `List<E>`, `Map<K, V>` | any list or map whose items, keys and values all convert, nested at any depth ([more](#lists-and-maps)); a `String` key must already be a string |
| `Set<E>` | any list whose items all convert; repeated items are kept once |

Every type also works nullable (`int?`). A value that already is a `T` is
always accepted, so `get<Object>` or `get<List<dynamic>>` simply return the
raw value. `NaN` and infinities are never accepted as numbers.

### Decimals and epoch seconds

`get<int>` never drops decimals: `4.9` is invalid, so a price sent in reais
where cents were expected fails instead of becoming `4`. When you do want a
whole number, read a `double` and say how:

```dart
data.get<double>('rating').truncated.or(0); // 4.9 -> 4
data.get<double>('rating').rounded.or(0);   // 4.5 -> 5, -2.5 -> -3
```

On the web every JSON number is a JavaScript double and `4.0` is an `int`
there, so `get<int>` reads `4.0` as `4` on the web and rejects it on the VM.

A number read as `DateTime` is epoch **milliseconds**. If your API sends
**seconds** (JWT `exp`, Stripe, Unix), add `fromSeconds`:

```dart
data.get<DateTime>('expiresAt').fromSeconds.required; // 1795773600 -> 2026-11-27
```

Both keep a fraction to the microsecond. A date sent as text is not
changed by `fromSeconds`.

## Lists and maps

Choose how strict a collection should be:

```dart
data.get<List<int>>('ids').orNull;             // all-or-nothing: null if any item fails
data.get('ids').items<int>().or([]);           // skips the items that fail
data.get('scores').entries<int>().or({});      // Map<String, int>, skips failing entries
data.get('shoes').mapOf<int, Shoe>().or({});   // Map<int, Shoe>: keys converted too
```

To leave out elements by a rule of yours, use `itemsWhere`, `entriesWhere`
or `mapOfWhere`. A rejected element is not a failure, so it does not reach
[`Urdume.onFailure`](#observing-failures):

```dart
data.get('orders').itemsWhere<Order>(
  (order) => order.get<String>('status').orNull != 'draft',
).or(const []);
```

With a nullable type (`items<int?>()`, `entries<int?>()`,
`get<List<int?>>`, and `dynamic`), `null` items and values are kept, not
skipped.

`get` reads lists and maps nested at any depth, built from the types it
knows, with `?` at any level:

```dart
data.get<Map<String, List<User>>>('teams').orNull;
data.get<List<List<int?>>>('grid').orNull;
data.get<Map<int, Role>>('roles').orNull;      // keys converted too
data.get<Set<String>>('tags').orNull;          // ["a", "b", "a"] -> {"a", "b"}
```

`mapOf<K, V>` converts the keys like `get<K>` converts values, so
`{"421": {...}}` becomes `Map<int, Shoe>` and `{"admin": true}` becomes
`Map<Role, bool>` with a registered enum.

`items`, `entries` and `mapOf` can also build each element from its own
`UrdumeValue`, with its own path:

```dart
data.get('cards').items((card) => Card(card.get<String>('title').required));
data.get('users').entries((user) => user.get<String>('name').orNull);
data.get('byId').mapOf<int, String>((user) => user.get<String>('name').orNull);
```

An element whose reader returns `null` or throws an `Exception` is skipped,
and reported to [`Urdume.onFailure`](#observing-failures).

## Transforming and validating

```dart
data.get<int>('cents').parse((c) => c / 100).or(0);        // UrdumeValue<double>
data.get<String>('id').parse(UserId.new).required;         // your own wrapper
data.get<int>('age').where((a) => a >= 0).required;        // validation
data.get<String>('email').where((e) => e.contains('@')).orNull;
```

Reads inside `parse` and `where` that fail are reported once, by the outer
read. With a nullable type, JSON `null` reaches `parse` and `where` too, and
a `parse` to a nullable type that gets `null` and returns `null` keeps it
`null`.

When `parse` returns `null` or `where` rejects the value, it reads as
invalid: `orNull` gives `null`, while `required` and `optional` throw
`could not be parsed into R` (with what it threw, if it threw) or
`failed validation`. `where(test, reason: 'must be positive')` gives
`failed validation: must be positive`. Values read from a
rejected object are invalid too, so a filtered-out object never leaks its
fields.

Older APIs often send `""` or `"  "` for "no value". `blankAsNull` reads
those as JSON `null`, so fallbacks apply without reporting a failure:

```dart
data.get<String>('nickname').blankAsNull.or('-');
data.get<String>('name').blankAsNull.required; // "" throws: is blank, expected String
```

## Your own types

Register once, at app start:

```dart
void main() {
  Urdume.registerModel(User.fromJson);                     // get<User>, get<List<User>>
  Urdume.registerEnum(Role.values);                        // "admin" -> Role.admin
  Urdume.registerEnum(Status.values, caseSensitive: false); // "ACTIVE" -> Status.active
  Urdume.registerEnum(Priority.values, by: (p) => p.code); // "P1" -> Priority.high
  Urdume.registerEnum(Status.values, by: (s) => s.id);     // 1 or "1" -> Status.active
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
  and lists and maps of it are covered for you.
- **Two enum values with the same key throw an `ArgumentError`.** A key
  from `by` is a `String` or a finite number (anything else throws too); a
  JSON number matches a number key (`1` and `1.0` alike).
- **`name:` sets the name messages use** for the type, in `register`,
  `registerModel` and `registerEnum`.

`Urdume.canConvert<T>()` tells you whether a type is known.
`Urdume.unregister<T>()` removes one (a nested type is built again from its
parts), and `Urdume.reset()` puts everything
back (registrations, `onFailure`, `redactValues`, `redactKeys` and the
context), which keeps tests isolated:

```dart
setUp(() => Urdume.registerModel(User.fromJson));
tearDown(Urdume.reset);
```

## Context

A short-lived place to keep a JSON and read it from anywhere, without
passing it around:

```dart
final order = body.decodeInContext('order'); // decodes, stores, returns the root
data.storeInContext('user');                 // stores a Map as it is

Urdume.readContext<String>('order.currency').orNull; // key, then a path
Urdume.readContext<int>('list[0]').orNull;           // index 0 of "list"
Urdume.removeContext('order');
Urdume.clearContext();
```

- By default a stored value is removed once the code that stored it
  yields (the next `await`, or the end of the current synchronous run). Set
  `Urdume.autoDisposeContext = false` to keep values until `removeContext`,
  `clearContext` or `Urdume.reset()`.
- Storing a key that is taken throws a `StateError`; pass
  `forceReplace: true` to replace it. A key cannot contain `.`, `[` or `]`.
- An unknown key reads as absent; `required` says
  `no context named "order"`.
- A value read with `readContext` has a path that starts with the key
  (`order.currency`), in errors too.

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
UrdumeException [GET /orders] at items[2].price: expected int, got String `abc`
Hint: use optional, orNull or or(...) if the value can be absent.
```

The hint is a second line, added when `required` reads a missing value.

- **"Null" and "missing" are told apart.** `is null` means the key is there
  and holds JSON `null`. `is missing` means the path could not be followed,
  and the parentheses say where it stopped and what was there.
- **Errors from inside models point at the field that broke.** When
  `User.fromJson` fails on `name`, `data.get<List<User>>('members').required`
  reports `members[1].name`, not just "expected List<User>".
- **A failure follows the chain.** If the JSON is invalid, every value read
  from it reports `invalid JSON`, never a misleading "is missing".
- **Long values are shortened**, so large payloads don't flood your logs.
- **On the web, release builds minify class names.** Built-in types
  (`int`, `List<String>`, `DateTime`) and JSON values (`String`, `List`,
  `Map`) keep their names on every platform. For your own types, pass
  `name:` when registering, or a message reads `expected minified:U`
  instead of `expected Money`.

Callbacks you pass to `parse`, `where`, `items`, `entries`, `mapOf` and
custom converters (`fromJson` included) turn an `Exception` or a
`TypeError` (a failed cast such as `json['age'] as int`) into an empty
value. Other `Error`s (`StateError`, `RangeError`...) are never swallowed.

With json_serializable, a failed cast in a generated `fromJson` is a
`TypeError` that does not name the field. Set `checked: true` in
`@JsonSerializable` and the message names it, unless `redactValues` or
`redactKeys` is on (then only the exception type is shown).

### Keeping personal data out of errors

Messages quote the value that failed and the keys around a missing one.
That helps while developing, but messages end up in logs and crash
reporters, and API responses carry personal data. Hide every value, or only
the values of the keys you pick. Paths, types and counts stay:

```dart
Urdume.redactValues = kReleaseMode; // every value

Urdume.redactKeys = [               // or only some keys
  RedactKey('cpf'),                 // `cpf`, `CPF`
  RedactKey.contains('email'),      // `email`, `userEmail`, `emails`
  RedactKey.startsWith('card'),     // `card`, `cardNumber`
  RedactKey.endsWith('token'),      // `token`, `accessToken`
  RedactKey.regex(r'^(cpf|cnpj)$'),
  RedactKey.where((key) => key.length == 11),
];
```

Rules ignore case; pass `ignoreCase: false` to tell `Email` from `email`.

```text
UrdumeException at user.email: expected int, got String `jane@example.com`  // shown
UrdumeException at user.email: expected int, got String (value hidden)      // hidden
UrdumeException at user.age: is missing, expected int (no key "age" in user, which has 2 keys)
```

Or set them at build time, so they hold from the first read and in every
isolate (`compute`, `Isolate.run`). In the list, a `*` stands for any text:

```bash
flutter build apk --dart-define=urdume.redactValues=true
flutter build apk --dart-define=urdume.redactKeys=cpf,*email*,card*,*token
```

A `RedactKey` looks at keys at any depth of the JSON. It covers:

- **Every read made through a key it picks.** With `RedactKey('card')`, that
  is `card`, `order.card.number` and what the `fromJson` of a model read
  from there reads.
- **The preview of an object or list that holds such a key.** With
  `RedactKey('email')`, reading `user` as an `int` does not quote the whole
  object, e-mail included.

When the keys themselves are personal data, as in
`{"byEmail": {"jane@example.com": {...}}}`, add `redactChildKeys: true`: the
keys right under the matched one are written `<redacted>` in paths and in
`UrdumeFailure.key`.

```dart
Urdume.redactKeys = [RedactKey('byEmail', redactChildKeys: true)];
// UrdumeException at byEmail.<redacted>.age: expected int, got String (value hidden)
```

With either setting:

- Set it before you read anything. A failure keeps the message it was
  created with: a JSON string that already failed to decode, for example, is
  not redacted afterwards.
- Text written by other code is left out, because it can quote the data:
  the platform's reason for an invalid JSON string (the message keeps
  `invalid JSON` and the offset) and the text of an exception thrown by a
  converter or a reader (its type stays).
- Only the text of messages changes: your `Urdume.onFailure` listener still
  receives the raw value and decides what to log. `UrdumeValue.path` and
  `key` keep the real keys too.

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
| `operation` | `UrdumeOperation.orNull`, `or`, `orElse`, `optional`, `required`, `items`, `entries`, `mapOf` |
| `path` / `key` | `members[1]` / `1` |
| `raw` | `{age: 3}` |
| `type` | `User` |
| `error` | the `UrdumeException`, e.g. at `members[1].name` |
| `fallback` | the value returned instead by `or` / `orElse` |
| `source` | the label given to `decodeJson` or `UrdumeValue`, e.g. `GET /orders` |
| `willThrow` | `true` for `required` and `optional` |

It is reported when a terminal reads a present but invalid value (or one
from a failed source, like invalid JSON), when `required` reads a missing
value, and when `items`, `entries` or `mapOf` skip an element. Missing
values read with `orNull`, `or`, `orElse` or `optional` are expected, so
they are not reported.

The listener only observes; it cannot change results. Failures inside your
`fromJson` are reported once, by the outer read, with the full path.

## Performance

The same reads written three ways, compiled to native code
(`dart compile exe`), median of 5 rounds on an Apple M4 with Dart 3.14.
Results depend on the machine, the SDK and the data:

| Read | Plain Dart | urdume | deep_pick 1.4.0 | urdume vs deep_pick |
|---|---:|---:|---:|---:|
| int field | 7 ns | 9 ns | 31 ns | 3.6x faster |
| `"42"` -> int | 10 ns | 15 ns | 35 ns | 2.3x faster |
| 3 levels deep (`owner.address.city`) | 23 ns | 36 ns | 55 ns | 1.5x faster |
| missing, 3 levels -> null | 11 ns | 21 ns | 49 ns | 2.4x faster |
| ISO date -> `DateTime` | 553 ns | 54 ns | 1703 ns | 31.6x faster |
| list of 1000 ints (half are strings) | 7.7 µs | 12.8 µs | 43.4 µs | 3.4x faster |
| list of 1000 models | 19.4 µs | 33.6 µs | 150.8 µs | 4.5x faster |
| map of 1000 entries -> `Map<String, int>` | 25.7 µs | 27.2 µs | 106.9 µs | 3.9x faster |
| `required` on a missing value (throws) | 1.7 µs | 2.4 µs | 4.0 µs | 1.7x faster |

"Plain Dart" is hand-written casting
(`json['owner']?['address']?['city'] as String?`): the floor, with none of
the safety. On the date row it is `DateTime.parse`, which matches a regular
expression, while urdume reads the usual shapes straight from the
characters. The code is in
[`benchmark/`](https://github.com/arvidev/urdume/tree/main/benchmark); run
it on your machine with:

```bash
cd benchmark && dart pub get
dart compile exe bin/compare.dart -o compare && ./compare
```

How reads work:

- `UrdumeValue` is an
  [extension type](https://dart.dev/language/extension-types) over a record,
  with no wrapper class. A read used right away
  (`json.get<int>('age').or(0)`) can be compiled in place.
- A value that already has the right type is returned as it is. A
  conversion is a single lookup by type.
- ISO 8601 and HTTP dates in their usual shapes are read straight from the
  characters. Any other shape goes through `DateTime.parse`, with the same
  result.
- Paths and error messages are only built when a read fails, a listener
  asks for them, or you read `.path`.
- `getPath` remembers the last 64 paths it split, so a path written as a
  literal is parsed once.

Things to know:

- `.decode` decodes the string each time you access it, so keep the root in
  a variable when you read more than one field.
- An `UrdumeValue` you keep holds on to the whole JSON it was read from.
- In a tolerant list (`items`), a reader that returns `null` for a bad item
  costs less than a `fromJson` that throws.
- Reads compiled in place add to the size of the compiled app.

## Coming from deep_pick

| deep_pick | urdume |
|---|---|
| `pick(json, 'a', 'b').asStringOrNull()` | `json.getPath<String>('a.b').orNull` |
| `pick(json, 'a', 0, 'b').asIntOrThrow()` | `json.getPath<int>('a[0].b').required` |
| `pick(json, 'n').asIntOrNull() ?? 0` | `json.get<int>('n').or(0)` |
| `pick(json, 'at').asDateTimeOrNull()` | `json.get<DateTime>('at').orNull` |
| `pick(json, 'ids').asListOrEmpty((p) => p.asIntOrThrow())` | `json.get('ids').items<int>().or([])` |
| `pick(json, 'users').asListOrEmpty(User.fromPick)` | `json.get<List<User>>('users').or([])`, or `items(...)` with a reader |
| `pick(json, 'm').asMapOrEmpty(mapKey: ..., mapValue: ...)` | `json.get('m').mapOf<K, V>(...).or({})` |
| `pick(json, 'id').letOrNull((p) => UserId(p.asStringOrThrow()))` | `json.get<String>('id').parse(UserId.new).orNull` |
| `asIntOrThrow()` on `4.9` (throws) | `get<int>('n').required` |
| `pick(json, 'a').isAbsent` | `json.get('a').isAbsent` |
| `.redactValues()` | `Urdume.redactValues` |
| extensions on `Pick` for your types | `Urdume.register`, `registerModel`, `registerEnum`, then `get<T>` |

## Limitations

- The registry, `onFailure`, `redactValues`, `redactKeys` and the context
  are global to the isolate. Set the first four up at startup, not per
  request.
- Nested types are built from the names of the types. Two registered
  classes with the same name (from different libraries) can't be nested:
  register the nested type itself.
- `get` and `getAny` look up exact keys: `get('a.b')` reads the key
  `"a.b"`. Use `getPath('a.b')` to walk `a` then `b`.

## License

MIT. See [LICENSE](https://github.com/arvidev/urdume/blob/main/LICENSE).
