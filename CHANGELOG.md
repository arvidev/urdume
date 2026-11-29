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
