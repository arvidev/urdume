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

- Missing values now say `is null` (the key holds JSON `null`) or
  `is missing` plus where the path stopped: `(owner.address is null)`,
  `(no key "email" in user, which has "name", "mail")`,
  `(no index 5 in members, which has 3 items)`,
  `(text is a string, not a JSON object)`. Before, both read
  `is missing or null, expected T`.
- Faster: single fields and `getPath`. `getPath` walks the raw JSON and
  builds only the final value, and `map.get` no longer wraps the map first.
- Slower: throwing on a missing value, which now explains where the path
  stopped.

## 1.0.1

Faster reads with less memory.

- Navigating no longer builds path strings: a value keeps its key and parent,
  and the path is built only for errors, the observer and `.path`. Each step
  now allocates one record instead of a record, a string and a closure.
- Values that already have the requested type skip the registry lookup.
- `getPath` splits paths without per-character strings and remembers the
  last 64 paths.
- Faster: every read, and most of all `items` and `entries` over large
  lists.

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
