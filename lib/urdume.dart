/// A tiny, zero-dependency fluent API to read values out of decoded JSON
/// safely.
///
/// Read a field, say what you expect, and choose what happens when it is
/// missing or invalid:
///
/// ```dart
/// final root = response.body.decode;           // never throws
///
/// root.get<String>('name').orNull;             // String?
/// root.get<int>('age').or(0);                  // int, "42" works too
/// root.get<DateTime>('at').orElse(DateTime.now);
/// root.get<int>('age').required;               // int, or UrdumeException
/// root.get<int>('age').optional;               // null if missing, throws if invalid
/// root.get('user').get<String>('name').orNull; // nested
/// root.getPath<String>('user.name').orNull;    // same, as a path
/// root.get('users').at(0).get<int>('id').orNull;
/// root.get('ids').items<int>().or(const []);   // skips invalid items
/// root.get('byId').mapOf<int, User>().or({});  // keys converted too
/// root.get<int>('qty').onlyInt.required;       // 4.9 throws instead of 4
/// ```
///
/// Teach it your own types once, at app start, with [Urdume.registerModel],
/// [Urdume.registerEnum] or [Urdume.register].
///
/// The building blocks:
///
/// * [UrdumeValue]: a value read from JSON, with its terminals (`orNull`,
///   `or`, `orElse`, `required`, `optional`), navigation (`get`, `getAny`,
///   `getPath`, `at`) and transforms (`to`, `parse`, `where`, `items`,
///   `entries`, `mapOf`).
/// * [UrdumeOnlyInt]: `onlyInt`, which rejects decimals instead of
///   truncating them.
/// * [UrdumeGet]: `get`, `getAny` and `getPath` straight on any `Map`.
/// * [UrdumeDecode]: `.decode` on a JSON `String`.
/// * [UrdumeException]: thrown by `required` and `optional`, with the path,
///   the reason (where a missing path stopped) and a hint.
/// * [Urdume]: the registry of converters, [Urdume.onFailure] to observe
///   failed reads (for logs and monitoring) as [UrdumeFailure]s, and
///   [Urdume.redactValues] to keep JSON values out of error messages.
library;

export 'src/urdume.dart' show Urdume;
export 'src/urdume_exception.dart';
export 'src/urdume_failure.dart';
export 'src/urdume_value.dart';
