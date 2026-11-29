/// Thrown by `UrdumeValue.required` and `UrdumeValue.optional` when a value is
/// missing or invalid.
///
/// It tells you **where** the problem is ([path]) and **why** ([message]):
///
/// ```text
/// UrdumeException at members[1].name: is missing or null, expected String
/// UrdumeException at age: expected int, got String `abc`
/// UrdumeException at <root>: invalid JSON: Unexpected character (offset 1)
/// ```
///
/// Nothing else in urdume throws it, so it is safe to catch it around a whole
/// `fromJson` and report the first broken field.
final class UrdumeException implements Exception {
  /// Creates an exception for the value at [path].
  const UrdumeException(this.path, this.message);

  /// Where the value was read from, e.g. `user.addresses[0].zip`.
  ///
  /// Keys are joined with `.` and list indexes are written as `[i]`. Empty
  /// when the failure happened at the root value (shown as `<root>` by
  /// [toString]).
  final String path;

  /// Why reading or converting the value failed, e.g.
  /// `is missing or null, expected String`.
  final String message;

  @override
  String toString() =>
      'UrdumeException at ${path.isEmpty ? '<root>' : path}: $message';
}
