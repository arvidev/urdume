/// Thrown by `UrdumeValue.required` and `UrdumeValue.optional` when a value is
/// missing or invalid.
///
/// It tells you **where** the problem is ([path]), **why** ([message]),
/// which payload it came from ([source], when given) and, for missing
/// values, **what to do** about it ([hint]):
///
/// ```text
/// UrdumeException at age: expected int, got String `abc`
/// UrdumeException at owner.name: is null, expected String
/// UrdumeException at owner.address.city: is missing, expected String (owner is null)
/// UrdumeException at members[5].name: is missing, expected String (no index 5 in members, which has 3 items)
/// UrdumeException at <root>: invalid JSON: Unexpected character (offset 1)
/// UrdumeException [GET /users] at name: is null, expected String
/// ```
///
/// A missing value says where the path stopped: the first step that could not
/// be followed, and what was there instead.
///
/// Nothing else in urdume throws it, so it is safe to catch it around a whole
/// `fromJson` and report the first broken field.
final class UrdumeException implements Exception {
  /// Creates an exception for the value at [path].
  const UrdumeException(this.path, this.message, {this.hint, this.source});

  /// Where the value was read from, e.g. `user.addresses[0].zip`.
  ///
  /// Keys are joined with `.` and list indexes are written as `[i]`. Empty
  /// when the failure happened at the root value (shown as `<root>` by
  /// [toString]).
  final String path;

  /// Why reading or converting the value failed, e.g.
  /// `is null, expected String` or `expected int, got String `abc``.
  ///
  /// Values are quoted unless `Urdume.redactValues` or `Urdume.redactKeys`
  /// hides them.
  final String message;

  /// How to avoid the failure, when there is an obvious way. `required` sets
  /// it for missing values: use `optional`, `orNull` or `or(...)` instead.
  final String? hint;

  /// The label of the payload the value was read from, such as
  /// `GET /orders`, when one was given to `decodeJson` or `UrdumeValue`.
  final String? source;

  @override
  String toString() {
    final String where = path.isEmpty ? '<root>' : path;
    final String from = source == null ? '' : ' [$source]';
    final String text = 'UrdumeException$from at $where: $message';
    return hint == null ? text : '$text\nHint: $hint';
  }
}
