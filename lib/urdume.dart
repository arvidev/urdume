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
/// root.get<int>('age').or(0);                  // int, "42" works too, 4.9 doesn't
/// root.get<DateTime>('at').orElse(DateTime.now);
/// root.get<int>('age').required;               // int, or UrdumeException
/// root.get<int>('age').optional;               // null if missing, throws if invalid
/// root.get('user').get<String>('name').orNull; // nested
/// root.getPath<String>('user.name').orNull;    // same, as a path
/// root<String>('user.name').orNull;            // same, shorter
/// root.get('users').at(0).get<int>('id').orNull;
/// root.get('ids').items<int>().or(const []);   // skips invalid items
/// root.get('byId').mapOf<int, User>().or({});  // keys converted too
/// root.get<double>('qty').truncated.or(0);     // 4.9 gives 4
/// ```
///
/// Teach it your own types once, at app start, with [Urdume.registerModel],
/// [Urdume.registerEnum] or [Urdume.register].
///
/// The building blocks:
///
/// * [UrdumeValue]: a value read from JSON, with its terminals (`orNull`,
///   `or`, `orElse`, `required`, `optional`), navigation (`get`, `getAny`,
///   `getPath`, `at`, and calling it with a key or path) and transforms (`to`, `parse`, `where`, `items`,
///   `entries`, `mapOf`).
/// * [UrdumeNum], [UrdumeDateTime] and [UrdumeString]: `truncated` and
///   `rounded` for numbers, `fromSeconds` for epoch seconds, `blankAsNull`
///   for blank strings.
/// * [UrdumeGet]: `get`, `getAny`, `getPath`, `call` and `storeInContext`
///   on any `Map`.
/// * [UrdumeDecode]: `.decode`, `decodeJson`, `decodeIsolated` and
///   `decodeInContext` on a JSON `String`.
/// * [UrdumeDecodeBytes]: `.decode`, `decodeJson` and `decodeIsolated` on
///   UTF-8 JSON bytes (`Uint8List`).
/// * [UrdumeException]: thrown by `required` and `optional`, with the path,
///   the reason (where a missing path stopped) and a hint.
/// * [Urdume]: the registry of converters, [Urdume.onFailure] to observe
///   failed reads (for logs and monitoring) as [UrdumeFailure]s,
///   [Urdume.redactValues] and [Urdume.redactKeys] to keep JSON values out
///   of error messages, and [Urdume.readContext] for the context.
/// * [RedactKey]: a rule for [Urdume.redactKeys], such as an exact key or
///   every key that contains a text.
library;

export 'src/redact_key.dart';
export 'src/urdume.dart' show Urdume;
export 'src/urdume_exception.dart';
export 'src/urdume_failure.dart';
export 'src/urdume_value.dart'
    show
        UrdumeDateTime,
        UrdumeDecode,
        UrdumeDecodeBytes,
        UrdumeGet,
        UrdumeNum,
        UrdumeOnlyInt,
        UrdumeString,
        UrdumeValue;
