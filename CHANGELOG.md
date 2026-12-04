## 1.2.0

Some reads behave differently: see Changed.

### Added

- A shorter read: call the map or the value, `data<String>('user.name')`
  or `data('user')<String>('name')`. A single key reads like `get` and a
  path like `getPath`.
- `get` reads lists, sets and maps nested at any depth:
  `Map<String, List<User?>>`, `Set<String>`, `Map<int, Role>`.
- `BigInt` as a built-in type, and `bool` from `"1"` and `"0"`.
- `staticDecode()` on a JSON `String` and on UTF-8 bytes (`Uint8List`), and
  `decodeIsolated()`, which decodes in another isolate (on the web, on the
  current thread).
- `isAbsent` tells a missing key from one that holds `null`.
- `Urdume.redactKeys` and `RedactKey` hide the values of the keys you pick
  in error messages. Also set with `--dart-define=urdume.redactKeys=...`.
- A short-lived context: `decodeInContext`, `storeInContext`,
  `Urdume.readContext<T>`, `removeContext`, `clearContext`,
  `autoDisposeContext`.
- `registerEnum` reads numeric codes. `name:` in `register`,
  `registerModel` and `registerEnum`. `reason:` in `where`.

### Changed

- With a nullable type, JSON `null` is a valid value, and lists and maps
  keep `null` items.
- `required` throws on an absent key also with a nullable type.
- `getAny` picks the first key that holds a value, then the first that
  holds `null`.
- Stricter: `int` rejects a `double` outside the 64-bit range, `int` and
  `num` read only decimal text, ISO dates reject a field out of range, and
  an empty `Uri` is invalid.
- A `TypeError` in a converter, `fromJson`, reader, `parse` or `where`
  makes the value invalid, like an `Exception`.
- An invalid `RedactKey.regex` pattern hides the value instead of throwing.
- Messages name built-in types and JSON values the same on every
  platform, `parse` says what it threw, and a failed conversion is
  explained without running the converter again.

## 1.1.2

### Fixed

- `.decode` of an invalid JSON string, which got slightly slower in 1.1.1,
  is faster again.

### Changed

- CI and the publish workflow also run the tests compiled to JavaScript.
- README: shorter, with the benchmark table measured again and new notes on
  `redactValues` and on class names in web release builds.

## 1.1.1

### Changed

- Faster: single fields, conversions, dates, `getPath`, lists, maps and
  failures. Dates gained the most.
- Slower: `.decode` of an invalid JSON string, slightly.
- Each read takes more space in the compiled app, about the same as a
  hand-written cast.

### Added

- `benchmark/bin/operations.dart`, which measures each operation on its own.

### Fixed

- With `Urdume.redactValues` on, the `invalid JSON` message of `.decode` no
  longer includes the platform's reason, which on the web quotes the source.
- Three tests that only worked on the Dart VM also run compiled to
  JavaScript.

## 1.1.0

Faster reads, clearer and safer errors, more formats. The wording of the
"missing" error messages changes, and strings in the new date formats, which
used to be invalid, now read as dates.

### Added

- `Urdume.redactValues` keeps JSON values out of error messages (types,
  paths and counts stay), for logs and crash reporters that must not see
  personal data. Also on at build time with
  `--dart-define=urdume.redactValues=true`. The observer still receives the
  raw value.
- `UrdumeException.hint`: `required` on a missing value suggests `optional`,
  `orNull` or `or(...)`; `toString` shows it on a second line.
- `mapOf<K, V>()` reads a JSON object into a `Map<K, V>`, converting the keys
  too (`Map<int, Shoe>`, `Map<Role, bool>`), with an optional reader.
- `onlyInt` on `UrdumeValue<int>` rejects numbers with a fractional part
  (`4.9`) instead of truncating them; `4`, `4.0` and `"4"` still read as `4`.
- `DateTime` also reads RFC 1123 / RFC 2822 dates (HTTP `Date` header, RSS,
  e-mail: `Wed, 21 Oct 2015 07:28:00 GMT`, numeric offsets), RFC 850 and
  `asctime`, as UTC.
- A benchmark against deep_pick and hand-written Dart, in `benchmark/`.

### Changed

- Missing values say `is null` (the key holds JSON `null`) or `is missing`
  and where the path stopped, e.g. `(owner.address is null)`. Before, both
  read `is missing or null, expected T`.
- Faster: single fields and `getPath`.
- Slower: throwing on a missing value, which now explains where the path
  stopped.

## 1.0.1

### Changed

- Faster, with less memory: every read, and most of all `items` and
  `entries` over large lists.

## 1.0.0

Initial release.

- Fluent reading with `UrdumeValue<T>`: `get`, `getAny`, `at` to navigate;
  `to`, `parse`, `where`, `items`, `entries` to transform; `orNull`, `or`,
  `orElse`, `optional`, `required` to finish.
- `getPath` to read a whole path at once (`owner.address.city`,
  `members[1].name`), in the same format as error paths.
- `get`/`getAny`/`getPath` on any `Map` (`UrdumeGet`) and `.decode` on JSON strings
  (`UrdumeDecode`), which never throws on invalid JSON.
- Lenient built-in conversions for `int`, `double`, `num` (finite only),
  `bool`, `String`, `DateTime` (ISO-8601 or epoch milliseconds as UTC),
  `Uri`, `Map<String, dynamic>`, `Map<String, Object?>`, and all-or-nothing
  `List<E>`, each also nullable.
- Custom types with `Urdume.register`, `Urdume.registerModel` and
  `Urdume.registerEnum` (`caseSensitive`, custom `by` key), plus
  `canConvert`, `unregister` and `reset`. Duplicate registrations, nullable
  types and clashing enum keys are rejected.
- `UrdumeException` with the full `path` and a clear `message`, including
  the nested field that broke inside a model or list
  (`members[1].name`), and invalid-JSON errors that follow the chain.
- `Urdume.onFailure` observer: receives an `UrdumeFailure` (operation, path,
  key, raw, type, error, fallback) for every failed read, including the ones
  swallowed by fallbacks and skipped by `items`/`entries`.
- Requires Dart 3.8 or later.
