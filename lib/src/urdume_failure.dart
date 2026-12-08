import 'urdume_exception.dart';

/// The operation that ran into an [UrdumeFailure].
enum UrdumeOperation {
  /// `orNull` returned `null` for an invalid value.
  orNull,

  /// `or` returned its fallback for an invalid value.
  or,

  /// `orElse` returned its fallback for an invalid value.
  orElse,

  /// `optional` is about to throw for an invalid value.
  optional,

  /// `required` is about to throw for a missing or invalid value.
  required,

  /// `items` skipped a list item.
  items,

  /// `entries` skipped a map entry.
  entries,

  /// `mapOf` skipped a map entry: a value that failed, or a key that did not
  /// convert.
  mapOf,
}

/// A read that did not go as planned, reported to `Urdume.onFailure`.
///
/// Use it to log or monitor data problems that the fallbacks would otherwise
/// hide, such as a field that suddenly arrives as a `String`:
///
/// ```dart
/// Urdume.onFailure = (failure) {
///   logger.warning('${failure.operation.name} ${failure.path}: '
///       '${failure.error.message} (raw: ${failure.raw})');
/// };
/// ```
final class UrdumeFailure {
  /// Creates a failure report. Mostly useful in tests of your listener.
  const UrdumeFailure({
    required this.operation,
    required this.path,
    required this.key,
    required this.raw,
    required this.type,
    required this.error,
    this.fallback,
    this.source,
  });

  /// What was being done: the terminal that read the value, or the
  /// collection read that skipped an element.
  final UrdumeOperation operation;

  /// Where the value was read from, e.g. `members[1].name`. Empty at the
  /// root.
  final String path;

  /// The last step of [path]: a `String` key, an `int` list index, or `null`
  /// at the root. `<redacted>` for a key under a `RedactKey` with
  /// `redactChildKeys`.
  final Object? key;

  /// The raw JSON value that could not be read (`null` when it was missing).
  final Object? raw;

  /// The type the value was expected to have, e.g. `int` or `List<User>`.
  final Type type;

  /// Why it failed: the exception `required` throws (or would throw) for
  /// this value.
  final UrdumeException error;

  /// The value returned instead: the fallback of `or` and `orElse`, `null`
  /// otherwise.
  final Object? fallback;

  /// The label of the payload the value was read from, when one was given.
  final String? source;

  /// Whether the operation throws [error] right after reporting it
  /// (`required` and `optional`).
  bool get willThrow =>
      operation == UrdumeOperation.required ||
      operation == UrdumeOperation.optional;

  @override
  String toString() =>
      'UrdumeFailure(${operation.name})${source == null ? '' : ' [$source]'} '
      'at ${path.isEmpty ? '<root>' : path}: ${error.message}';
}
