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

- **Zero dependencies, zero code generation, no reflection.** Works in Dart
  and Flutter, on every platform.
- **Nothing throws unless you ask for it.** You pick `orNull`, `or`,
  `orElse`, `optional` or `required` for each field.
- **Lenient where APIs are sloppy.** `"42"` reads as `int`, `"TRUE"` as
  `bool`, `1999` as `String`, ISO strings and epoch milliseconds as
  `DateTime`.
- **Errors that say where and why:**
  `UrdumeException at members[1].name: is missing or null, expected String`.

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
| `int` | `int`, finite `double` (truncated: `3.7 -> 3`), integer `String` (trimmed) |
| `double` | finite `num`, finite numeric `String` (trimmed) |
| `num` | finite `num`, finite numeric `String` (trimmed) |
| `bool` | `bool`, `"true"`/`"false"` (trimmed, any case), `1`/`0` |
| `String` | `String`, finite `num` |
| `DateTime` | ISO-8601 `String` (trimmed), epoch **milliseconds** `int` (as UTC) |
| `Uri` | `String` (trimmed) |
| `Map<String, dynamic>` | any `Map` with `String` keys |
| `Map<String, Object?>` | any `Map` with `String` keys |
| `List<E>` | any list whose items all convert to `E` |

Every type also works nullable (`int?`) and as a list (`List<int>`). A value
that already is a `T` is always accepted, so `get<Object>` or
`get<List<dynamic>>` simply return the raw value. `NaN` and infinities are
never accepted as numbers.

If your API sends epoch **seconds**, say so with `parse`:

```dart
data.get<int>('expiresAt').parse(
  (s) => DateTime.fromMillisecondsSinceEpoch(s * 1000, isUtc: true),
);
```

## Lists and maps

Choose how strict a collection should be:

```dart
data.get<List<int>>('ids').orNull;      // all-or-nothing: null if any item fails
data.get('ids').items<int>().or([]);    // skips the items that fail
data.get('scores').entries<int>().or({}); // Map<String, int>, skips failing entries
```

`items` and `entries` can also build each element from its own
`UrdumeValue`, with its own path:

```dart
data.get('cards').items((card) => Card(card.get<String>('title').required));
data.get('users').entries((user) => user.get<String>('name').orNull);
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
with the `path` and a `message`:

```text
UrdumeException at user.age: expected int, got String `abc`
UrdumeException at members[1].name: is missing or null, expected String
UrdumeException at price: expected Money, got int `1999` (no converter registered for Money; see Urdume.register)
UrdumeException at <root>: invalid JSON: Unexpected end of input (offset 9)
```

A few things make the errors more useful:

- **Errors from inside models point at the field that broke.** When
  `User.fromJson` fails on `name`, `data.get<List<User>>('members').required`
  reports `members[1].name`, not just "expected List<User>".
- **A failure follows the chain.** If the JSON is invalid, every value read
  from it reports `invalid JSON`, never a misleading "is missing".
- **Long values are shortened** in messages, so large payloads don't flood
  your logs.

Callbacks you pass to `parse`, `where`, `items`, `entries` and custom
converters turn an `Exception` into an empty value. Programming `Error`s
(`StateError`, `TypeError`, `RangeError`...) are never swallowed.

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
| `operation` | `UrdumeOperation.orNull`, `or`, `orElse`, `optional`, `required`, `items`, `entries` |
| `path` / `key` | `members[1]` / `1` |
| `raw` | `{age: 3}` |
| `type` | `User` |
| `error` | the `UrdumeException`, e.g. at `members[1].name` |
| `fallback` | the value returned instead by `or` / `orElse` |
| `willThrow` | `true` for `required` and `optional` |

It is reported when a terminal reads a present but invalid value (or one
from a failed source, like invalid JSON), when `required` reads a missing
value, and when `items` or `entries` skip an element. Missing values read
with `orNull`, `or`, `orElse` or `optional` are expected, so they are not
reported.

The listener only observes; it cannot change results. Failures inside your
`fromJson` are reported once, by the outer read, with the full path. Without
a listener (the default) this costs nothing. `Urdume.reset()` clears it.

## Performance and footprint

- No dependencies, so it adds nothing to your dependency tree.
- `UrdumeValue` is an
  [extension type](https://dart.dev/language/extension-types) over a record:
  each read costs one small allocation and no wrapper class.
- Values that already have the right type are returned as they are, without
  copying or looking anything up. Conversions are a single map lookup by
  type.
- Paths (`owner.address.city`) and detailed error messages are only built
  when `required` or `optional` actually throw, a listener asks for them, or
  you read `.path`, so the happy path pays nothing for them.
- `getPath` remembers the last 64 paths it split, so a path written as a
  literal is parsed once.

`.decode` decodes the string each time you access it, so keep the root in a
variable when you read more than one field.

## Limitations

- The registry and `onFailure` are global to the isolate. Set them up at
  startup, not per request.
- `get<List<List<int>>>` and `get<List<int?>>` are not converted (a value of
  exactly that type is still accepted). Use `items` with a reader instead.
- `get` and `getAny` look up exact keys: `get('a.b')` reads the key
  `"a.b"`. Use `getPath('a.b')` to walk `a` then `b`.

## License

MIT. See [LICENSE](LICENSE).
