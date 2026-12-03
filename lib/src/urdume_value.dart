import 'dart:convert';

import 'urdume.dart';
import 'urdume_exception.dart';
import 'urdume_failure.dart';

/// Reads values straight out of any `Map`, typically the result of
/// `jsonDecode`.
///
/// ```dart
/// final Map<String, dynamic> data = jsonDecode(body);
/// data.get<int>('age').or(0);
/// data.get('user').get<String>('name').orNull;
/// data.getPath<String>('user.name').orNull;
/// ```
extension UrdumeGet on Map<dynamic, dynamic> {
  /// The value at [key], converted to [T] when possible.
  ///
  /// Same as `UrdumeValue(this).get<T>(key)`, without wrapping the map
  /// first. Never throws; finish the chain with a terminal such as `orNull`,
  /// `or`, or `required`.
  @pragma('vm:prefer-inline')
  UrdumeValue<T> get<T>(String key) {
    final Object? raw = _readMap(this, key);
    return UrdumeValue<T>._((
      raw: raw,
      value: raw == null ? null : convert<T>(raw),
      key: key,
      parent: this,
      error: null,
    ));
  }

  /// The value at the first key in [keys] that converts to [T].
  ///
  /// Shortcut for `UrdumeValue(this).getAny<T>(keys)`:
  ///
  /// ```dart
  /// data.getAny<String>(['first_name', 'firstName']).orNull;
  /// ```
  UrdumeValue<T> getAny<T>(List<String> keys) =>
      UrdumeValue<dynamic>(this).getAny<T>(keys);

  /// The value at a whole [path], converted to [T].
  ///
  /// Same as `UrdumeValue(this).getPath<T>(path)`:
  ///
  /// ```dart
  /// data.getPath<String>('owner.address.city').orNull;
  /// ```
  @pragma('vm:never-inline')
  UrdumeValue<T> getPath<T>(String path) {
    final Object? route = routeOf(path);
    final Object? raw = _follow(this, route);
    return UrdumeValue<T>._((
      raw: raw,
      value: convertHere<T>(raw),
      key: route,
      // The empty path is the map itself, a root with no parent.
      parent: route == null ? null : this,
      error: null,
    ));
  }
}

/// Decodes a JSON string straight into an [UrdumeValue].
///
/// ```dart
/// response.body.decode.get<String>('name').orNull;
/// ```
extension UrdumeDecode on String {
  /// Decodes this JSON string into a root [UrdumeValue], without throwing.
  ///
  /// When the string is not valid JSON, the result is empty: terminals like
  /// `orNull` return `null`, while `required` and `optional` throw an
  /// [UrdumeException] saying `invalid JSON`. Every value read from it
  /// (with `get`, `at`, ...) carries that same error.
  ///
  /// The reason after `invalid JSON` is the platform's own text, and
  /// JavaScript engines quote the source in it. With `Urdume.redactValues`
  /// on, the message keeps only the offset, when the platform gives one.
  ///
  /// Each access decodes the string again, so keep the result in a variable
  /// when you read more than one field:
  ///
  /// ```dart
  /// final root = response.body.decode;
  /// final name = root.get<String>('name').required;
  /// final age = root.get<int>('age').or(0);
  /// ```
  UrdumeValue<dynamic> get decode {
    try {
      return UrdumeValue<dynamic>(jsonDecode(this));
    } on FormatException catch (e) {
      final int? offset = e.offset;
      return UrdumeValue<dynamic>._failed(
        this,
        null,
        null,
        UrdumeException(
          '',
          // The reason is the platform's text, and JavaScript engines quote
          // the source in it, so it is left out when values are redacted.
          Urdume.redactValues
              ? (offset == null
                    ? 'invalid JSON'
                    : 'invalid JSON (offset $offset)')
              : 'invalid JSON: ${e.message}'
                    '${offset == null ? '' : ' (offset $offset)'}',
        ),
      );
    }
  }
}

/// The state behind an [UrdumeValue]: the raw JSON, its conversion to [T],
/// where it came from, and the failure inherited from a source that could
/// not be read (invalid JSON, a failed [UrdumeValue.parse] or
/// [UrdumeValue.where]).
///
/// Where it came from is the last step ([key]) plus the [parent] state, so
/// the path string is only built when someone asks for it (an error, the
/// observer or [UrdumeValue.path]), never on the happy path.
typedef _State<T> = ({
  Object? raw,
  T? value,
  Object? key,
  Object? parent,
  UrdumeException? error,
});

// ── Where a value came from ───────────────────────────────────────────────
//
// A value's parent is a "node", one of:
// * a `_State`, the state of the value it was read from;
// * a `_Trail`, an intermediate step of a `getPath`, never materialized;
// * a raw `Map`, the root when reading with `map.get` (no wrapper needed).
//
// A value's `key` field holds what it was read with: a `String` key, an
// `int` index or, for a `getPath`, the whole [Route]. In that last case the
// value's key is the last step and its parent is the `_Trail` of the steps
// before it, built on demand by [_lastKey] and [_nodeAbove], so that
// reading a path allocates nothing for them.
//
// Only the error path walks nodes, to build a path or explain a miss.

/// The steps `steps[0..end]` of a `getPath` that started at [base].
///
/// Stands in for the intermediate values of the path, which are only built
/// (here, on demand) when an error needs them.
final class _Trail {
  const _Trail(this.base, this.steps, this.end);

  /// The node the path starts from.
  final Object base;

  /// The steps of the whole path.
  final List<Object> steps;

  /// The index of the last step this node covers.
  final int end;

  /// The node one step up.
  Object get parent => end == 0 ? base : _Trail(base, steps, end - 1);

  /// The raw value at this step, found by walking from [base] again.
  Object? get raw {
    return _steps(_rawOf(base), steps, end);
  }
}

/// The key a value was read with, given its `key` field: for a [Route], its
/// last step.
Object? _lastKey(Object? key) => key is Route ? key.steps.last : key;

/// The node a value was read from, given its `key` and `parent` fields: for
/// a [Route], the trail of the steps before the last one.
Object? _nodeAbove(Object? key, Object? parent) =>
    key is Route && key.steps.length > 1
    ? _Trail(parent!, key.steps, key.steps.length - 2)
    : parent;

/// The last step that reached [node] (`null` at the root).
Object? _keyOf(Object node) => switch (node) {
  final _State<Object?> state => _lastKey(state.key),
  final _Trail trail => trail.steps[trail.end],
  _ => null,
};

/// The raw JSON value of [node].
Object? _rawOf(Object node) => switch (node) {
  final _State<Object?> state => state.raw,
  final _Trail trail => trail.raw,
  _ => node,
};

/// The node [node] was read from (`null` at the root).
Object? _parentOf(Object node) => switch (node) {
  final _State<Object?> state => _nodeAbove(state.key, state.parent),
  final _Trail trail => trail.parent,
  _ => null,
};

/// The path of a value whose last step is [key], read from [parent].
String _pathOf(Object? key, Object? parent) {
  if (key == null) return '';
  // Only the root has no key, and every value with a key has a parent.
  final String base = _pathOf(_keyOf(parent!), _parentOf(parent));
  return key is int ? '$base[$key]' : joinPath(base, key as String);
}

/// The value at [key] inside [raw], or `null` when [raw] is not a map or has
/// no such key.
///
/// A map whose `[]` throws an [Exception] counts as not having the key.
Object? _read(Object? raw, String key) {
  if (raw is! Map<dynamic, dynamic>) return null;
  try {
    return raw[key];
  } on Exception {
    return null;
  }
}

/// [_read] for a value already known to be a map.
Object? _readMap(Map<dynamic, dynamic> map, String key) {
  try {
    return map[key];
  } on Exception {
    return null;
  }
}

/// The item at [index] when [raw] is a list that has it, otherwise `null`.
Object? _readAt(Object? raw, int index) =>
    raw is List<dynamic> && index >= 0 && index < raw.length
    ? raw[index]
    : null;

/// The value at `steps[0..end]` inside [raw], or `null` when the path
/// cannot be followed. One `try` for the whole walk keeps each step cheap.
Object? _steps(Object? raw, List<Object> steps, int end) {
  try {
    for (int i = 0; i <= end && raw != null; i++) {
      final Object step = steps[i];
      if (step is int) {
        raw = raw is List<dynamic> && step < raw.length ? raw[step] : null;
      } else {
        raw = raw is Map<dynamic, dynamic> ? raw[step] : null;
      }
    }
    return raw;
  } on Exception {
    return null;
  }
}

/// The value [route] (see [routeOf]) leads to inside [raw], or `null` when
/// it cannot be followed. Only the final value is built: the steps in
/// between are walked on the raw JSON.
Object? _follow(Object? raw, Object? route) {
  if (route is String) return _read(raw, route);
  if (route is Route) return _steps(raw, route.steps, route.steps.length - 1);
  return raw;
}

/// Why the value at [key] under [parent] is missing: the first step of its
/// path that could not be followed, and what was there instead.
///
/// Returns `null` when the value itself exists and holds JSON `null`.
String? _whyMissing(Object? key, Object? parent) {
  // Climb to the topmost missing step: the one whose parent exists.
  bool self = true;
  while (parent != null && _rawOf(parent) == null) {
    key = _keyOf(parent);
    parent = _parentOf(parent);
    self = false;
  }
  if (parent == null) return self ? null : 'the root is null';
  final Object container = _rawOf(parent)!;
  final String path = _pathOf(_keyOf(parent), _parentOf(parent));
  final String isNull = '${_pathOf(key, parent)} is null';
  if (key is int) {
    if (container is! List<dynamic>) {
      return '${path.isEmpty ? 'the root' : path} is ${kindOf(container)}, '
          'not a JSON array';
    }
    final int count = container.length;
    if (key >= 0 && key < count) return self ? null : isNull;
    final String list = path.isEmpty ? 'the list' : path;
    return 'no index $key in $list, which '
        '${switch (count) {
          0 => 'is empty',
          1 => 'has 1 item',
          _ => 'has $count items',
        }}';
  }
  final String name = key! as String;
  if (container is! Map<dynamic, dynamic>) {
    return '${path.isEmpty ? 'the root' : path} is ${kindOf(container)}, '
        'not a JSON object';
  }
  final String where = path.isEmpty ? 'the object' : path;
  try {
    if (container.containsKey(name)) return self ? null : isNull;
    return 'no key "$name" in $where, which '
        '${container.isEmpty ? 'is empty' : 'has ${keysOf(container)}'}';
  } on Exception {
    return 'could not read the key "$name" from $where';
  }
}

/// A value read from decoded JSON, already converted to [T] (or not).
///
/// You get one from `map.get<T>(key)`, `string.decode` or
/// `UrdumeValue(decoded)`. It never throws while you navigate or transform;
/// you decide what happens to a missing or invalid value when you finish the
/// chain with a terminal:
///
/// | Terminal   | Missing                  | Present but invalid      |
/// |------------|--------------------------|--------------------------|
/// | [orNull]   | `null`                   | `null`                   |
/// | [or]       | fallback                 | fallback                 |
/// | [orElse]   | `fallback()`             | `fallback()`             |
/// | [optional] | `null`                   | throws [UrdumeException] |
/// | [required] | throws [UrdumeException] | throws [UrdumeException] |
///
/// "Missing" means the key or index does not exist, or holds JSON `null`.
/// "Invalid" means it holds something that does not convert to [T], or it
/// comes from a source that failed (invalid JSON, a rejected [where], a
/// failed [parse]). Failures can be observed with `Urdume.onFailure`.
///
/// It is an extension type over a record, so it costs one small allocation
/// per step and nothing else.
extension type const UrdumeValue<T>._(_State<T> _state) {
  /// Wraps already decoded JSON (a `Map`, a `List`, or a primitive) as the
  /// root value, with an empty [path].
  ///
  /// ```dart
  /// final root = UrdumeValue(jsonDecode(body));
  /// root.at(0).get<String>('name').orNull;
  /// ```
  UrdumeValue(Object? raw)
    : this._((
        raw: raw,
        value: convert<T>(raw),
        key: null,
        parent: null,
        error: null,
      ));

  /// A value read at [key] from the [parent] state.
  @pragma('vm:prefer-inline')
  UrdumeValue._child(Object? raw, Object? key, Object? parent)
    : this._((
        raw: raw,
        value: convertHere<T>(raw),
        key: key,
        parent: parent,
        error: null,
      ));

  /// An empty value that reports [error] from `required` and `optional`.
  UrdumeValue._failed(
    Object? raw,
    Object? key,
    Object? parent,
    UrdumeException error,
  ) : this._((raw: raw, value: null, key: key, parent: parent, error: error));

  // ── Reading ─────────────────────────────────────────────────────────────

  /// The converted value, or `null` when it is missing or invalid.
  ///
  /// This is the "null on error" terminal: it never throws.
  ///
  /// ```dart
  /// data.get<String>('nickname').orNull; // String?
  /// ```
  @pragma('vm:prefer-inline')
  T? get orNull {
    final T? value = _state.value;
    if (value == null && (_state.raw != null || _state.error != null)) {
      _reportInvalid<T>(
        _state.raw,
        _state.key,
        _state.parent,
        _state.error,
        UrdumeOperation.orNull,
        null,
      );
    }
    return value;
  }

  /// The converted value, or [fallback] when it is missing or invalid.
  ///
  /// ```dart
  /// data.get<int>('age').or(0);
  /// ```
  @pragma('vm:prefer-inline')
  T or(T fallback) {
    final T? value = _state.value;
    if (value != null) return value;
    if (_state.raw != null || _state.error != null) {
      _reportInvalid<T>(
        _state.raw,
        _state.key,
        _state.parent,
        _state.error,
        UrdumeOperation.or,
        fallback,
      );
    }
    return fallback;
  }

  /// The converted value, or the result of calling [fallback] when it is
  /// missing or invalid.
  ///
  /// Unlike [or], [fallback] only runs when it is needed:
  ///
  /// ```dart
  /// data.get<DateTime>('createdAt').orElse(DateTime.now);
  /// ```
  @pragma('vm:prefer-inline')
  T orElse(T Function() fallback) {
    final T? value = _state.value;
    if (value != null) return value;
    final T computed = fallback();
    if (_state.raw != null || _state.error != null) {
      _reportInvalid<T>(
        _state.raw,
        _state.key,
        _state.parent,
        _state.error,
        UrdumeOperation.orElse,
        computed,
      );
    }
    return computed;
  }

  /// The converted value, or throws an [UrdumeException] saying where and
  /// why it could not be read.
  ///
  /// ```dart
  /// data.get<String>('name').required; // String
  /// ```
  ///
  /// When a registered model's `fromJson` fails with its own `required`, the
  /// exception points at the nested field, e.g. `owner.name`. With a
  /// nullable [T], a missing value returns `null`, but an invalid one still
  /// throws.
  ///
  /// For a missing value, the exception says where the path stopped and
  /// carries a [UrdumeException.hint] pointing to the lenient terminals.
  @pragma('vm:prefer-inline')
  T get required {
    if (_state.value case final value?) return value;
    return _requiredWithoutValue<T>(
      _state.raw,
      _state.key,
      _state.parent,
      _state.error,
    );
  }

  /// For optional fields that must be right when they show up: `null` when
  /// the value is missing (or JSON `null`), the converted value when it is
  /// valid, and throws an [UrdumeException] when it is present but invalid.
  ///
  /// ```dart
  /// data.get<int>('age').optional; // int?
  /// ```
  ///
  /// It also throws when the value comes from a source that failed, such as
  /// invalid JSON or a [where] that rejected the parent.
  @pragma('vm:prefer-inline')
  T? get optional {
    if (_state.value case final value?) return value;
    if (_state.raw == null && _state.error == null) return null;
    _throwInvalid<T>(_state.raw, _state.key, _state.parent, _state.error);
  }

  /// The raw value as it came from the JSON, before any conversion.
  ///
  /// `null` when the key or index is missing.
  Object? get raw => _state.raw;

  /// Where this value came from, e.g. `user.addresses[0].zip`.
  ///
  /// Empty for the root value.
  String get path =>
      _pathOf(_lastKey(_state.key), _nodeAbove(_state.key, _state.parent));

  /// The last step of [path]: the `String` key passed to [get], the `int`
  /// index passed to [at], or `null` for the root value.
  Object? get key => _lastKey(_state.key);

  // ── Navigating ──────────────────────────────────────────────────────────

  /// The value at [key] inside this one, converted to [R].
  ///
  /// Navigation reads the raw JSON, so it works whatever [T] is:
  ///
  /// ```dart
  /// data.get('user').get<String>('name').orNull;
  /// ```
  ///
  /// Missing when this value is not a `Map` or has no [key].
  @pragma('vm:prefer-inline')
  UrdumeValue<R> get<R>(String key) {
    // One record on both branches, so the compiler can drop it when the
    // value is read right away.
    final UrdumeException? error = _state.error;
    final Object? raw = error == null ? _read(_state.raw, key) : null;
    return UrdumeValue<R>._((
      raw: raw,
      value: raw == null ? null : convert<R>(raw),
      key: key,
      parent: _state,
      error: error,
    ));
  }

  /// The value at the first key in [keys] that converts to [R].
  ///
  /// Handy when an API is inconsistent about naming:
  ///
  /// ```dart
  /// data.getAny<String>(['first_name', 'firstName']).orNull;
  /// ```
  ///
  /// When none converts, returns the first key that is present (so
  /// [required] and [optional] report its invalid value), or the first key
  /// when all are missing. With an empty [keys], the result is missing.
  UrdumeValue<R> getAny<R>(List<String> keys) {
    if (keys.isEmpty) {
      if (_state.error case final UrdumeException error) {
        return UrdumeValue<R>._failed(null, _state.key, _state.parent, error);
      }
      return UrdumeValue<R>._child(null, _state.key, _state.parent);
    }
    // Only the chosen key becomes a value: the first that converts, else
    // the first that is present, else the first.
    final UrdumeException? error = _state.error;
    final Object? source = _state.raw;
    String chosen = keys[0];
    Object? chosenRaw;
    for (int i = 0; i < keys.length; i++) {
      final String key = keys[i];
      final Object? raw = error == null ? _read(source, key) : null;
      if (raw == null) continue;
      final R? value = convertHere<R>(raw);
      if (value != null) {
        return UrdumeValue<R>._((
          raw: raw,
          value: value,
          key: key,
          parent: _state,
          error: null,
        ));
      }
      if (chosenRaw == null) {
        chosen = key;
        chosenRaw = raw;
      }
    }
    return UrdumeValue<R>._((
      raw: chosenRaw,
      value: null,
      key: chosen,
      parent: _state,
      error: error,
    ));
  }

  /// The value at a whole [path] inside this one, converted to [R].
  ///
  /// The path uses the same format as [UrdumeException.path]: keys joined
  /// with `.` and list indexes as `[i]`. So you can paste the path from an
  /// error message:
  ///
  /// ```dart
  /// data.getPath<String>('settings.theme').orNull;
  /// // same as data.get('settings').get<String>('theme').orNull
  ///
  /// data.getPath<String>('members[1].name').orNull;
  /// // same as data.get('members').at(1).get<String>('name').orNull
  /// ```
  ///
  /// It behaves exactly like the equivalent chain of [get] and [at]: never
  /// throws while reading, and [path], [key] and errors are the same. An
  /// empty [path] reads this value again as [R], like [to].
  ///
  /// It is also faster than the chain: the steps in between are walked on the
  /// raw JSON, without building a value for each, and the parsed path is
  /// cached, so a path written as a literal is split once.
  ///
  /// A key that itself contains `.`, `[` or `]` can't be written in a path;
  /// use [get] for that step. A malformed path (`a..b`, `a[`, `a[x]`,
  /// `a[-1]`) is a programming error and throws an [ArgumentError].
  @pragma('vm:never-inline')
  UrdumeValue<R> getPath<R>(String path) {
    final Object? route = routeOf(path);
    final UrdumeException? error = _state.error;
    // The empty path is this value again, converted to [R] like `to<R>()`.
    final bool here = route == null;
    final Object? raw = error == null || here
        ? _follow(_state.raw, route)
        : null;
    return UrdumeValue<R>._((
      raw: raw,
      value: error == null ? convertHere<R>(raw) : null,
      key: here ? _state.key : route,
      parent: here ? _state.parent : _state,
      error: error,
    ));
  }

  /// The item at [index] inside this list, converted to [R].
  ///
  /// ```dart
  /// data.get('users').at(0).get<String>('name').orNull;
  /// ```
  ///
  /// Missing when this value is not a `List` or [index] is out of range
  /// (negative indexes are out of range too).
  @pragma('vm:never-inline')
  UrdumeValue<R> at<R>(int index) {
    final UrdumeException? error = _state.error;
    final Object? raw = error == null ? _readAt(_state.raw, index) : null;
    return UrdumeValue<R>._((
      raw: raw,
      value: convertHere<R>(raw),
      key: index,
      parent: _state,
      error: error,
    ));
  }

  // ── Transforming ────────────────────────────────────────────────────────

  /// Reads the same raw value again, this time as [R].
  ///
  /// ```dart
  /// final age = data.get('age');
  /// age.to<int>().orNull;
  /// age.to<String>().orNull;
  /// ```
  ///
  /// It always reads the raw JSON, ignoring an earlier [parse].
  @pragma('vm:never-inline')
  UrdumeValue<R> to<R>() {
    final UrdumeException? error = _state.error;
    final Object? raw = _state.raw;
    return UrdumeValue<R>._((
      raw: raw,
      value: error == null ? convertHere<R>(raw) : null,
      key: _state.key,
      parent: _state.parent,
      error: error,
    ));
  }

  /// Turns the converted value into an [R] with [parser].
  ///
  /// [parser] only runs when there is a value. If it returns `null` or
  /// throws an [Exception], the result is invalid and `required` says
  /// `could not be parsed into R`. Programming [Error]s propagate.
  ///
  /// ```dart
  /// data.get<int>('cents').parse((c) => c / 100).or(0);
  /// data.get<String>('id').parse(UserId.new).required;
  /// ```
  ///
  /// The result keeps the [raw] value and [path] of this one.
  UrdumeValue<R> parse<R>(R? Function(T value) parser) {
    final T? value = _state.value;
    if (value == null) return _empty<R>();
    R? parsed;
    try {
      parsed = parser(value);
    } on Exception {
      parsed = null;
    }
    if (parsed != null) {
      return UrdumeValue<R>._((
        raw: _state.raw,
        value: parsed,
        key: _state.key,
        parent: _state.parent,
        error: null,
      ));
    }
    return _invalid<R>('could not be parsed into ${nameOf(R)}');
  }

  /// Keeps the value only if it passes [test].
  ///
  /// When [test] returns `false` (or throws an [Exception]), the result is
  /// invalid and `required` says `failed validation`. Values read from it
  /// with `get`, `at`, `items`... are invalid too, so a rejected object never
  /// leaks its fields.
  ///
  /// ```dart
  /// data.get<int>('age').where((a) => a >= 0).required;
  /// data.get<String>('email').where((e) => e.contains('@')).orNull;
  /// ```
  UrdumeValue<T> where(bool Function(T value) test) {
    final T? value = _state.value;
    if (value == null) return _empty<T>();
    bool passed;
    try {
      passed = test(value);
    } on Exception {
      passed = false;
    }
    if (passed) return this;
    return _invalid<T>('failed validation');
  }

  /// Reads each item of a list as an [E], skipping the ones that fail.
  ///
  /// Without [read], each item is converted to [E]. With [read], you build
  /// each item yourself from its own [UrdumeValue] (whose path is
  /// `list[i]`); returning `null` or throwing an [Exception] skips the item.
  /// Every skipped item is reported to `Urdume.onFailure`.
  ///
  /// ```dart
  /// data.get('ids').items<int>().or(const []);
  /// data.get('cards').items((c) => Card(c.get<String>('title').required));
  /// ```
  ///
  /// The result is an empty list for an empty array, and invalid when this
  /// value is not a list. For all-or-nothing, use `get<List<E>>` instead.
  UrdumeValue<List<E>> items<E>([
    E? Function(UrdumeValue<dynamic> item)? read,
  ]) {
    if (_state.error case final UrdumeException error) {
      return UrdumeValue<List<E>>._failed(
        _state.raw,
        _state.key,
        _state.parent,
        error,
      );
    }
    final Object? raw = _state.raw;
    if (raw is! List<dynamic>) return _notA<List<E>>('a JSON array');
    final List<E> result = <E>[];
    if (read == null) {
      for (int i = 0; i < raw.length; i++) {
        final Object? item = raw[i];
        final E? value = convertHere<E>(item);
        if (value != null) {
          result.add(value);
        } else if (Urdume.onFailure != null) {
          _skipped<E>(UrdumeOperation.items, item, i);
        }
      }
    } else {
      for (int i = 0; i < raw.length; i++) {
        final E? value = _readElement<E>(
          UrdumeOperation.items,
          raw[i],
          i,
          read,
        );
        if (value != null) result.add(value);
      }
    }
    return UrdumeValue<List<E>>._((
      raw: raw,
      value: result,
      key: _state.key,
      parent: _state.parent,
      error: null,
    ));
  }

  /// Reads each entry of a JSON object as a `Map<String, V>`, skipping
  /// entries whose key is not a `String` or whose value fails.
  ///
  /// Without [read], each value is converted to [V]. With [read], you build
  /// each value from its own [UrdumeValue] (whose path is `map.key`);
  /// returning `null` or throwing an [Exception] skips the entry. Every
  /// skipped value is reported to `Urdume.onFailure` (entries skipped for a
  /// non-`String` key are not, since they cannot be addressed by a path).
  ///
  /// ```dart
  /// data.get('scores').entries<int>().or(const {});
  /// data.get('users').entries((u) => u.get<String>('name').required);
  /// ```
  ///
  /// The result is an empty map for an empty object, and invalid when this
  /// value is not a map. Keys keep their original order.
  UrdumeValue<Map<String, V>> entries<V>([
    V? Function(UrdumeValue<dynamic> value)? read,
  ]) {
    if (_state.error case final UrdumeException error) {
      return UrdumeValue<Map<String, V>>._failed(
        _state.raw,
        _state.key,
        _state.parent,
        error,
      );
    }
    final Object? raw = _state.raw;
    if (raw is! Map<dynamic, dynamic>) {
      return _notA<Map<String, V>>('a JSON object');
    }
    final Map<String, V> result = <String, V>{};
    // `forEach` visits a map without allocating an entry for each key.
    raw.forEach((Object? key, Object? item) {
      if (key is! String) return;
      final V? value;
      if (read != null) {
        value = _readElement<V>(UrdumeOperation.entries, item, key, read);
      } else {
        value = convertHere<V>(item);
        if (value == null && Urdume.onFailure != null) {
          _skipped<V>(UrdumeOperation.entries, item, key);
        }
      }
      if (value != null) result[key] = value;
    });
    return UrdumeValue<Map<String, V>>._((
      raw: raw,
      value: result,
      key: _state.key,
      parent: _state.parent,
      error: null,
    ));
  }

  /// Like [entries], but also converts each key to [K]: `Map<int, Shoe>`
  /// from `{"421": {...}}`, `Map<Role, bool>` from `{"admin": true}`.
  ///
  /// Keys are converted like `get<K>` converts values, so the built-in
  /// conversions and registered types and enums all work. Entries whose key
  /// does not convert are skipped and reported to `Urdume.onFailure`, like
  /// entries whose value fails (both as [UrdumeOperation.entries]).
  ///
  /// ```dart
  /// // {"421": {"name": "Zoom"}, "532": {"name": "Boost"}}
  /// data.get('shoes').mapOf<int, Shoe>().or(const {});
  /// data.get('flags').mapOf<Role, bool>().required;
  /// data.get('byId').mapOf<int, String>((v) => v.get<String>('name').orNull);
  /// ```
  ///
  /// Only `String` keys are read (JSON keys always are). When two keys
  /// convert to the same [K] (`"1"` and `" 1"`), the later entry wins.
  UrdumeValue<Map<K, V>> mapOf<K, V>([
    V? Function(UrdumeValue<dynamic> value)? read,
  ]) {
    if (_state.error case final UrdumeException error) {
      return UrdumeValue<Map<K, V>>._failed(
        _state.raw,
        _state.key,
        _state.parent,
        error,
      );
    }
    final Object? raw = _state.raw;
    if (raw is! Map<dynamic, dynamic>) {
      return _notA<Map<K, V>>('a JSON object');
    }
    final Map<K, V> result = <K, V>{};
    raw.forEach((Object? key, Object? item) {
      if (key is! String) return;
      final K? converted = convertHere<K>(key);
      if (converted == null) {
        if (Urdume.onFailure != null) _skippedKey<K>(key, item);
        return;
      }
      final V? value;
      if (read != null) {
        value = _readElement<V>(UrdumeOperation.entries, item, key, read);
      } else {
        value = convertHere<V>(item);
        if (value == null && Urdume.onFailure != null) {
          _skipped<V>(UrdumeOperation.entries, item, key);
        }
      }
      if (value != null) result[converted] = value;
    });
    return UrdumeValue<Map<K, V>>._((
      raw: raw,
      value: result,
      key: _state.key,
      parent: _state.parent,
      error: null,
    ));
  }

  // ── Internals ───────────────────────────────────────────────────────────

  /// The exception for this value: the inherited one, or a fresh
  /// explanation.
  UrdumeException _error() => _state.error ?? _failure();

  void _report(
    UrdumeOperation operation,
    UrdumeException Function() error, [
    Object? fallback,
  ]) => notify(
    () => UrdumeFailure(
      operation: operation,
      path: path,
      key: key,
      raw: _state.raw,
      type: T,
      error: error(),
      fallback: fallback,
    ),
  );

  /// Reports an element that `items`, `entries` or `mapOf` skipped because
  /// it did not convert to [E].
  void _skipped<E>(UrdumeOperation operation, Object? raw, Object key) =>
      notify(
        () => UrdumeFailure(
          operation: operation,
          path: _pathOf(key, _state),
          key: key,
          raw: raw,
          type: E,
          error: UrdumeValue<E>._child(raw, key, _state)._failure(),
        ),
      );

  /// Reports an entry that `mapOf` skipped because its key did not convert
  /// to [K].
  void _skippedKey<K>(String key, Object? raw) {
    final String at = _pathOf(key, _state);
    notify(
      () => UrdumeFailure(
        operation: UrdumeOperation.entries,
        path: at,
        key: key,
        raw: raw,
        type: K,
        error: UrdumeException(
          at,
          'skipped, the key is not a valid ${nameOf(K)}',
        ),
      ),
    );
  }

  /// One element of `items`, `entries` or `mapOf`, built by [read]. A reader
  /// that throws an [Exception] or returns `null` skips the element.
  E? _readElement<E>(
    UrdumeOperation operation,
    Object? raw,
    Object key,
    E? Function(UrdumeValue<dynamic> element) read,
  ) {
    final UrdumeValue<dynamic> element = UrdumeValue<dynamic>._child(
      raw,
      key,
      _state,
    );
    if (Urdume.onFailure == null) {
      try {
        return read(element);
      } on Exception {
        return null;
      }
    }
    UrdumeException? error;
    E? value;
    try {
      value = quietly(() => read(element));
    } on UrdumeException catch (e) {
      error = e;
    } on Exception catch (e) {
      error = UrdumeException(
        element.path,
        'skipped, the reader threw ${thrown(e)}',
      );
    }
    if (value == null) {
      notify(
        () => UrdumeFailure(
          operation: operation,
          path: element.path,
          key: key,
          raw: raw,
          type: E,
          error:
              error ??
              UrdumeException(
                element.path,
                'skipped, the reader returned null',
              ),
        ),
      );
    }
    return value;
  }

  /// An empty [R] at this path that keeps this value's raw and failure.
  ///
  /// A present but invalid value keeps its reason as a [T], so `required`
  /// still says `expected T` after `parse<R>`.
  UrdumeValue<R> _empty<R>() => UrdumeValue<R>._((
    raw: _state.raw,
    value: null,
    key: _state.key,
    parent: _state.parent,
    error: _state.error ?? (_state.raw == null ? null : _failure()),
  ));

  /// An invalid [R] at this path, failing with [message].
  UrdumeValue<R> _invalid<R>(String message) => UrdumeValue<R>._failed(
    _state.raw,
    _state.key,
    _state.parent,
    UrdumeException(path, message),
  );

  /// Missing when there is no raw value; invalid when it has the wrong shape.
  UrdumeValue<R> _notA<R>(String shape) {
    final Object? raw = _state.raw;
    if (raw == null) {
      return UrdumeValue<R>._child(null, _state.key, _state.parent);
    }
    return _invalid<R>('expected $shape, got ${shown(raw)}');
  }

  /// Why this value could not be read as a [T]: missing (and where its path
  /// stopped), JSON `null`, or the explanation of the failed conversion.
  UrdumeException _failure({String? hint}) {
    final Object? raw = _state.raw;
    if (raw == null) {
      final String? why = _whyMissing(
        key,
        _nodeAbove(_state.key, _state.parent),
      );
      final String type = nameOf(T);
      return UrdumeException(
        path,
        why == null
            ? 'is null, expected $type'
            : 'is missing, expected $type ($why)',
        hint: hint,
      );
    }
    final UrdumeException nested = explain<T>(raw);
    return UrdumeException(
      joinPath(path, nested.path),
      nested.message,
      hint: nested.hint,
    );
  }
}

/// The [UrdumeException.hint] of `required` on a missing value.
const String _absentHint =
    'use optional, orNull or or(...) if the value can be absent.';

// ── What a terminal does when there is no value ───────────────────────────
//
// The terminals are inlined into each read and only check for a value. The
// rest lives here, out of line, and takes the fields instead of the value:
// the value itself then never leaves the read, so the compiler can drop its
// allocation.

/// The state of a value that did not convert, rebuilt from its fields.
UrdumeValue<T> _valueless<T>(
  Object? raw,
  Object? key,
  Object? parent,
  UrdumeException? error,
) => UrdumeValue<T>._((
  raw: raw,
  value: null,
  key: key,
  parent: parent,
  error: error,
));

/// Reports an invalid value read with a fallback (`orNull`, `or`, `orElse`).
@pragma('vm:never-inline')
void _reportInvalid<T>(
  Object? raw,
  Object? key,
  Object? parent,
  UrdumeException? error,
  UrdumeOperation operation,
  Object? fallback,
) {
  if (Urdume.onFailure == null) return;
  final UrdumeValue<T> value = _valueless<T>(raw, key, parent, error);
  value._report(operation, value._error, fallback);
}

/// `required` without a value: `null` for a missing value of a nullable
/// [T], otherwise throws.
@pragma('vm:never-inline')
T _requiredWithoutValue<T>(
  Object? raw,
  Object? key,
  Object? parent,
  UrdumeException? error,
) {
  if (raw != null || error != null) {
    _throwInvalid<T>(raw, key, parent, error, UrdumeOperation.required);
  }
  if (null is T) return null as T;
  final UrdumeValue<T> value = _valueless<T>(raw, key, parent, error);
  final UrdumeException failure = value._failure(hint: _absentHint);
  if (Urdume.onFailure != null) {
    value._report(UrdumeOperation.required, () => failure);
  }
  throw failure;
}

/// Throws for an invalid value, read with `required` or `optional`.
@pragma('vm:never-inline')
Never _throwInvalid<T>(
  Object? raw,
  Object? key,
  Object? parent,
  UrdumeException? error, [
  UrdumeOperation operation = UrdumeOperation.optional,
]) {
  final UrdumeValue<T> value = _valueless<T>(raw, key, parent, error);
  final UrdumeException failure = value._error();
  if (Urdume.onFailure != null) value._report(operation, () => failure);
  throw failure;
}

/// Stricter reading of whole numbers.
extension UrdumeOnlyInt on UrdumeValue<int> {
  /// Rejects numbers with a fractional part instead of truncating them.
  ///
  /// `get<int>` reads `4.9` as `4`, like `num.toInt()`. When losing the
  /// decimals would be a bug (an amount in cents, a quantity, an id), add
  /// `onlyInt`: `4.9` becomes invalid, while `4`, `4.0` and `"4"` still read
  /// as `4`.
  ///
  /// ```dart
  /// data.get<int>('quantity').onlyInt.required; // 4.9 throws
  /// data.get<int>('quantity').onlyInt.or(0);    // 4.9 gives 0
  /// ```
  ///
  /// `4.0` is accepted on purpose: on the web every JSON number is a
  /// JavaScript double and `4.0` decodes exactly like `4`, so refusing it
  /// would make the same JSON read differently per platform.
  UrdumeValue<int> get onlyInt => switch (_state.raw) {
    final double raw when _state.value != null && raw % 1 != 0 => _invalid<int>(
      'expected int, got ${shown(raw)} (has a fractional part)',
    ),
    _ => this,
  };
}
