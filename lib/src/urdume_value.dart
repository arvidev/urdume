import 'dart:convert';
import 'dart:typed_data';

import 'decode_json_isolated.dart'
    if (dart.library.js_interop) 'decode_json_inline.dart';
import 'redact_key.dart';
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
  /// The value at [key], converted to [T] when possible. Never throws.
  @pragma('vm:prefer-inline')
  @pragma('dart2js:prefer-inline')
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

  /// The value at the first key in [keys] that holds a value, else the
  /// first that holds `null`.
  ///
  /// ```dart
  /// data.getAny<String>(['first_name', 'firstName']).orNull;
  /// ```
  UrdumeValue<T> getAny<T>(List<String> keys) => keys.isEmpty
      ? UrdumeValue<T>._child(null, null, null)
      : _getAny<T>(this, keys, this);

  /// Stores this map in the context under [key], without copying it, and
  /// returns it as a root value. See [Urdume.readContext].
  ///
  /// Throws a [StateError] when [key] is taken, unless [forceReplace] is
  /// `true`, and an [ArgumentError] when it contains `.`.
  UrdumeValue<dynamic> storeInContext(String key, {bool forceReplace = false}) {
    checkContextKey(key, forceReplace);
    return _store(key, UrdumeValue<dynamic>(this));
  }

  /// The value at a whole [path], converted to [T].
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

  /// Short for [get] with a single key and [getPath] with a path.
  ///
  /// ```dart
  /// data<String>('owner.address.city').orNull;
  /// data('owner')('address')<String>('city').orNull;
  /// ```
  @pragma('vm:prefer-inline')
  @pragma('dart2js:prefer-inline')
  UrdumeValue<T> call<T>(String path) =>
      isSingleKey(path) ? get<T>(path) : getPath<T>(path);
}

/// Decodes a JSON string straight into an [UrdumeValue].
///
/// ```dart
/// response.body.decode.get<String>('name').orNull;
/// ```
extension UrdumeDecode on String {
  /// Decodes this JSON string into a root [UrdumeValue]. Never throws.
  ///
  /// With invalid JSON, `orNull` gives `null`, and `required` and `optional`
  /// throw `invalid JSON`, also for every value read from it.
  ///
  /// It decodes again on each access, so keep the result:
  ///
  /// ```dart
  /// final root = response.body.decode;
  /// final name = root.get<String>('name').required;
  /// ```
  UrdumeValue<dynamic> get decode => staticDecode();

  /// The same as [decode], as a method.
  UrdumeValue<dynamic> staticDecode() {
    try {
      return UrdumeValue<dynamic>(jsonDecode(this));
    } on FormatException catch (e) {
      return _invalidJson(this, e);
    }
  }

  /// [decode] in a separate isolate, so a large body doesn't block the
  /// current one. Never throws. On the web, which has no isolates, it
  /// decodes on the current thread.
  ///
  /// ```dart
  /// final root = await response.body.decodeIsolated();
  /// ```
  Future<UrdumeValue<dynamic>> decodeIsolated() async {
    try {
      return UrdumeValue<dynamic>(await decodeJsonIsolated(this));
    } on FormatException catch (e) {
      return _invalidJson(this, e);
    }
  }

  /// [decode], also stored in the context under [key]. See
  /// [Urdume.readContext].
  ///
  /// ```dart
  /// final order = body.decodeInContext('order');
  /// ```
  ///
  /// Throws a [StateError] when [key] is taken, unless [forceReplace] is
  /// `true`, and an [ArgumentError] when it contains `.`.
  UrdumeValue<dynamic> decodeInContext(
    String key, {
    bool forceReplace = false,
  }) {
    checkContextKey(key, forceReplace);
    return _store(key, decode);
  }
}

/// Decodes UTF-8 JSON bytes, such as an HTTP response body, straight into an
/// [UrdumeValue].
///
/// ```dart
/// response.bodyBytes.staticDecode().get<String>('name').orNull;
/// ```
extension UrdumeDecodeBytes on Uint8List {
  /// Decodes these UTF-8 JSON bytes into a root [UrdumeValue]. Never throws:
  /// invalid UTF-8 or JSON fails like [UrdumeDecode.decode].
  UrdumeValue<dynamic> staticDecode() {
    try {
      return UrdumeValue<dynamic>(_utf8Json.convert(this));
    } on FormatException catch (e) {
      return _invalidJson(this, e);
    }
  }
}

final Converter<List<int>, Object?> _utf8Json = utf8.decoder.fuse(json.decoder);

/// Stores [root] in the context under [key], and returns it. Reads from the
/// context see it at the path [key].
UrdumeValue<dynamic> _store(String key, UrdumeValue<dynamic> root) {
  final UrdumeException? error = root._state.error;
  putInContext(
    key,
    UrdumeValue<dynamic>._((
      raw: root._state.raw,
      value: root._state.value,
      key: key,
      parent: <String, Object?>{key: root._state.raw},
      error: error == null
          ? null
          : UrdumeException(
              joinPath(key, error.path),
              error.message,
              hint: error.hint,
            ),
    )),
  );
  return root;
}

UrdumeValue<dynamic> _invalidJson(Object source, FormatException e) {
  final int? offset = e.offset;
  return UrdumeValue<dynamic>._failed(
    source,
    null,
    null,
    UrdumeException(
      '',
      // The reason is the platform's text, and JavaScript engines quote
      // the source in it, so it is left out when values are redacted.
      omitsOutsideText
          ? (offset == null ? 'invalid JSON' : 'invalid JSON (offset $offset)')
          : 'invalid JSON: ${e.message}'
                '${offset == null ? '' : ' (offset $offset)'}',
    ),
  );
}

/// The state behind an [UrdumeValue]: the raw JSON, its conversion to [T],
/// the step and parent it came from, and a failure inherited from its
/// source. The path is only built when asked for.
typedef _State<T> = ({
  Object? raw,
  T? value,
  Object? key,
  Object? parent,
  UrdumeException? error,
});

// ── Where a value came from ───────────────────────────────────────────────
//
// A value's parent is a node: a `_State`, a `_Trail` (a step inside a
// `getPath`) or the raw root `Map`. Its `key` is a `String`, an `int` or,
// for a `getPath`, the whole [Route]. Only the error path walks nodes.

/// The steps `steps[0..end]` of a `getPath` that started at [base], built
/// only when an error needs them.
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

/// The node `getAny` read from when none of its [keys] was there, so a
/// message can list them. Otherwise the same as [node].
final class _AnyOf {
  const _AnyOf(this.node, this.keys);

  final Object node;

  final List<String> keys;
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
  final _AnyOf any => _keyOf(any.node),
  _ => null,
};

/// The raw JSON value of [node].
Object? _rawOf(Object node) => switch (node) {
  final _State<Object?> state => state.raw,
  final _Trail trail => trail.raw,
  final _AnyOf any => _rawOf(any.node),
  _ => node,
};

/// The node [node] was read from (`null` at the root).
Object? _parentOf(Object node) => switch (node) {
  final _State<Object?> state => _nodeAbove(state.key, state.parent),
  final _Trail trail => trail.parent,
  final _AnyOf any => _parentOf(any.node),
  _ => null,
};

/// The path of a value whose last step is [key], read from [parent].
String _pathOf(Object? key, Object? parent) {
  if (key == null) return '';
  // Only the root has no key, and every value with a key has a parent.
  final String base = _pathOf(_keyOf(parent!), _parentOf(parent));
  return key is int ? '$base[$key]' : joinPath(base, key as String);
}

/// Whether a value whose last step is [key], read from [parent], was read
/// through one of [keys] (`Urdume.redactKeys`): its messages then hide
/// values.
bool _throughAny(List<RedactKey> keys, Object? key, Object? parent) {
  while (true) {
    if (picks(keys, key)) return true;
    if (parent == null) return false;
    key = _keyOf(parent);
    parent = _parentOf(parent);
  }
}

/// `getAny` on [source], read from the node [parent]. [keys] is not empty.
UrdumeValue<R> _getAny<R>(
  Map<dynamic, dynamic> source,
  List<String> keys,
  Object parent,
) {
  for (int i = 0; i < keys.length; i++) {
    final Object? raw = _readMap(source, keys[i]);
    if (raw != null) return UrdumeValue<R>._child(raw, keys[i], parent);
  }
  for (int i = 0; i < keys.length; i++) {
    if (_holds(source, keys[i])) {
      return UrdumeValue<R>._child(null, keys[i], parent);
    }
  }
  return UrdumeValue<R>._child(
    null,
    keys[0],
    keys.length > 1 ? _AnyOf(parent, keys) : parent,
  );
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

/// Whether [map] has [key]. A map whose `containsKey` throws an [Exception]
/// does not.
bool _holds(Map<dynamic, dynamic> map, String key) {
  try {
    return map.containsKey(key);
  } on Exception {
    return false;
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

/// Whether the value at [key] under [parent] is not in the JSON: its key or
/// index is not there, or a step above it is missing or `null`.
bool _absent(Object? key, Object? parent) {
  if (parent == null) return false;
  while (_rawOf(parent!) == null) {
    final Object? above = _parentOf(parent);
    if (above == null) return true;
    parent = above;
    key = null;
  }
  if (key == null) return true;
  final Object container = _rawOf(parent)!;
  if (key is int) {
    return container is! List<dynamic> || key < 0 || key >= container.length;
  }
  if (container is! Map<dynamic, dynamic>) return true;
  try {
    return !container.containsKey(key);
  } on Exception {
    return true;
  }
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
  if (container is NoContext) return 'no context named "$name"';
  if (container is! Map<dynamic, dynamic>) {
    return '${path.isEmpty ? 'the root' : path} is ${kindOf(container)}, '
        'not a JSON object';
  }
  final String where = path.isEmpty ? 'the object' : path;
  try {
    if (container.containsKey(name)) return self ? null : isNull;
    final String what = parent is _AnyOf
        ? 'none of ${parent.keys.map((k) => '"$k"').join(', ')}'
        : 'no key "$name"';
    return '$what in $where, which '
        '${container.isEmpty ? 'is empty' : 'has ${keysOf(container)}'}';
  } on Exception {
    return 'could not read the key "$name" from $where';
  }
}

/// A value read from decoded JSON, converted to [T] when possible.
///
/// Navigating and transforming never throw. The terminal decides what
/// happens to a missing or invalid value:
///
/// | Terminal   | Missing                  | Present but invalid      |
/// |------------|--------------------------|--------------------------|
/// | [orNull]   | `null`                   | `null`                   |
/// | [or]       | fallback                 | fallback                 |
/// | [orElse]   | `fallback()`             | `fallback()`             |
/// | [optional] | `null`                   | throws [UrdumeException] |
/// | [required] | throws [UrdumeException] | throws [UrdumeException] |
///
/// Missing: the key or index is not there, or holds JSON `null`. Invalid:
/// it does not convert to [T], or comes from a source that failed.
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
        value: convertHere<T>(raw),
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

  /// The converted value, or `fallback()` when it is missing or invalid.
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
  /// why.
  ///
  /// ```dart
  /// data.get<String>('name').required; // String
  /// ```
  ///
  /// With a nullable [T], JSON `null` gives `null`; an absent or invalid
  /// value still throws.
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

  /// `null` when the value is missing, the converted value when it is valid,
  /// and throws an [UrdumeException] when it is invalid.
  ///
  /// ```dart
  /// data.get<int>('age').optional; // int?
  /// ```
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

  /// Whether this value is not in the JSON at all, as opposed to being
  /// there as `null`.
  ///
  /// ```dart
  /// {'name': null}.get('name').isAbsent; // false
  /// {}.get('name').isAbsent;             // true
  /// ```
  ///
  /// `false` when the source failed (invalid JSON, a rejected [where]): there
  /// is no knowing, and `required` reports the failure.
  bool get isAbsent =>
      _state.raw == null &&
      _state.error == null &&
      _absent(_lastKey(_state.key), _nodeAbove(_state.key, _state.parent));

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
  /// ```dart
  /// data.get('user').get<String>('name').orNull;
  /// ```
  @pragma('vm:prefer-inline')
  @pragma('dart2js:prefer-inline')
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

  /// The value at the first key in [keys] that holds a value, else the
  /// first that holds `null`.
  ///
  /// ```dart
  /// data.getAny<String>(['first_name', 'firstName']).orNull;
  /// ```
  ///
  /// A value that does not convert is still the one picked: `required`
  /// reports it. With none of [keys] there, it is absent at the first.
  UrdumeValue<R> getAny<R>(List<String> keys) {
    if (keys.isEmpty) {
      if (_state.error case final UrdumeException error) {
        return UrdumeValue<R>._failed(null, _state.key, _state.parent, error);
      }
      return UrdumeValue<R>._child(null, _state.key, _state.parent);
    }
    final UrdumeException? error = _state.error;
    final Object? source = _state.raw;
    if (error == null && source is Map<dynamic, dynamic>) {
      return _getAny<R>(source, keys, _state);
    }
    return UrdumeValue<R>._((
      raw: null,
      value: null,
      key: keys[0],
      parent: _state,
      error: error,
    ));
  }

  /// The value at a whole [path] inside this one, converted to [R].
  ///
  /// Keys are joined with `.` and list indexes are `[i]`, as in
  /// [UrdumeException.path]:
  ///
  /// ```dart
  /// data.getPath<String>('settings.theme').orNull;
  /// data.getPath<String>('members[1].name').orNull;
  /// ```
  ///
  /// Same result as the chain of [get] and [at]. A key that contains `.`,
  /// `[` or `]` needs [get]. A malformed path (`a..b`, `a[x]`) throws an
  /// [ArgumentError].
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

  /// Short for [get] with a single key and [getPath] with a path.
  ///
  /// ```dart
  /// data<String>('user.address.city').orNull;
  /// data('user')('address')<String>('city').orNull;
  /// ```
  @pragma('vm:prefer-inline')
  @pragma('dart2js:prefer-inline')
  UrdumeValue<R> call<R>(String path) =>
      isSingleKey(path) ? get<R>(path) : getPath<R>(path);

  /// The item at [index] inside this list, converted to [R].
  ///
  /// ```dart
  /// data.get('users').at(0).get<String>('name').orNull;
  /// ```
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
  /// ```dart
  /// data.get<int>('cents').parse((c) => c / 100).or(0);
  /// data.get<String>('id').parse(UserId.new).required;
  /// ```
  ///
  /// When [parser] returns `null` or throws an [Exception] or [TypeError],
  /// the result is invalid.
  UrdumeValue<R> parse<R>(R? Function(T value) parser) {
    final T? value = _state.value;
    if (value == null) return _empty<R>();
    R? parsed;
    try {
      parsed = parser(value);
    } catch (e) {
      if (e is! Exception && e is! TypeError) rethrow;
      return _invalid<R>(
        'could not be parsed into ${typeName(R)}, threw ${thrown(e)}',
      );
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
    return _invalid<R>('could not be parsed into ${typeName(R)}');
  }

  /// Keeps the value only if it passes [test].
  ///
  /// ```dart
  /// data.get<int>('age').where((a) => a >= 0).required;
  /// ```
  ///
  /// A rejected value is invalid, and so is everything read from it. Its
  /// message says [reason] when given.
  UrdumeValue<T> where(bool Function(T value) test, {String? reason}) {
    final T? value = _state.value;
    if (value == null) return _empty<T>();
    bool passed;
    try {
      passed = test(value);
    } catch (e) {
      if (e is! Exception && e is! TypeError) rethrow;
      passed = false;
    }
    if (passed) return this;
    return _invalid<T>(
      reason == null ? 'failed validation' : 'failed validation: $reason',
    );
  }

  /// Reads each item of a list as an [E], skipping the ones that fail. With a
  /// nullable [E], `null` items are kept.
  ///
  /// ```dart
  /// data.get('ids').items<int>().or(const []);
  /// data.get('cards').items((c) => Card(c.get<String>('title').required));
  /// ```
  ///
  /// With [read], you build each item from its own [UrdumeValue]; `null`, an
  /// [Exception] or a [TypeError] skips it. Invalid when this value is not a
  /// list. For all-or-nothing, use `get<List<E>>`.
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
        } else if (item == null && null is E) {
          result.add(null as E);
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

  /// Reads a JSON object as a `Map<String, V>`, skipping the entries that
  /// fail. With a nullable [V], `null` values are kept.
  ///
  /// ```dart
  /// data.get('scores').entries<int>().or(const {});
  /// data.get('users').entries((u) => u.get<String>('name').required);
  /// ```
  ///
  /// With [read], you build each value from its own [UrdumeValue]; `null`,
  /// an [Exception] or a [TypeError] skips it. Invalid when this value is
  /// not a map.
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
        if (value == null) {
          if (item == null && null is V) {
            result[key] = null as V;
            return;
          }
          if (Urdume.onFailure != null) {
            _skipped<V>(UrdumeOperation.entries, item, key);
          }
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

  /// Like [entries], but also converts each key to [K].
  ///
  /// ```dart
  /// // {"421": {"name": "Zoom"}}
  /// data.get('shoes').mapOf<int, Shoe>().or(const {});
  /// data.get('flags').mapOf<Role, bool>().required;
  /// ```
  ///
  /// An entry whose key does not convert is skipped. When two keys convert to
  /// the same [K], the later one wins.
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
        if (value == null) {
          if (item == null && null is V) {
            result[converted] = null as V;
            return;
          }
          if (Urdume.onFailure != null) {
            _skipped<V>(UrdumeOperation.entries, item, key);
          }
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
          error: _valueless<E>(raw, key, _state, null)._failure(),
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
          'skipped, the key is not a valid ${typeName(K)}',
        ),
      ),
    );
  }

  /// One element of `items`, `entries` or `mapOf`, built by [read]. A reader
  /// that throws an [Exception] or [TypeError], or returns `null`, skips the
  /// element.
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
      } catch (e) {
        if (e is! Exception && e is! TypeError) rethrow;
        return null;
      }
    }
    UrdumeException? error;
    E? value;
    try {
      value = element._private
          ? _readHidden<E>(element, read)
          : quietly(() => read(element));
    } on UrdumeException catch (e) {
      error = e;
    } catch (e) {
      if (e is! Exception && e is! TypeError) rethrow;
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
    return _invalid<R>('expected $shape, got ${shown(raw, hide: _private)}');
  }

  /// Whether this value was read through one of `Urdume.redactKeys`.
  ///
  /// In an app that never uses them it costs one check.
  @pragma('vm:prefer-inline')
  bool get _private => keyed && _throughKey();

  @pragma('vm:never-inline')
  bool _throughKey() {
    final List<RedactKey> keys = redactedKeys;
    return keys.isNotEmpty &&
        _throughAny(
          keys,
          _lastKey(_state.key),
          _nodeAbove(_state.key, _state.parent),
        );
  }

  /// Why this value could not be read as a [T]: missing (and where its path
  /// stopped), JSON `null`, or the explanation of the failed conversion.
  @pragma('vm:never-inline')
  UrdumeException _failure({String? hint}) =>
      _private ? _whyHidden(hint) : _why(hint);

  /// [_why] for a value read through one of `Urdume.redactKeys`.
  @pragma('vm:never-inline')
  UrdumeException _whyHidden(String? hint) {
    hiding++;
    try {
      return _why(hint);
    } finally {
      hiding--;
    }
  }

  @pragma('vm:prefer-inline')
  UrdumeException _why(String? hint) {
    final Object? raw = _state.raw;
    if (raw == null) {
      final String? why = _whyMissing(
        key,
        _nodeAbove(_state.key, _state.parent),
      );
      final String type = typeName(T);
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

/// Runs [read] with values hidden, for an [element] under one of
/// `Urdume.redactKeys`: the reader may read its raw value away from its path.
@pragma('vm:never-inline')
E? _readHidden<E>(
  UrdumeValue<dynamic> element,
  E? Function(UrdumeValue<dynamic> element) read,
) {
  hiding++;
  try {
    return quietly(() => read(element));
  } finally {
    hiding--;
  }
}

/// The [UrdumeException.hint] of `required` on a missing value.
const String _absentHint =
    'use optional, orNull or or(...) if the value can be absent.';

// ── What a terminal does when there is no value ───────────────────────────
//
// Out of line, and given the fields instead of the value, so the compiler
// can drop the value's allocation.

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

/// `required` without a value: `null` for a JSON `null` of a nullable [T],
/// otherwise throws.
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
  if (null is T && !_absent(_lastKey(key), _nodeAbove(key, parent))) {
    return null as T;
  }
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
  /// ```dart
  /// data.get<int>('quantity').onlyInt.required; // 4.9 throws
  /// data.get<int>('quantity').onlyInt.or(0);    // 4.9 gives 0
  /// ```
  ///
  /// `4`, `4.0` and `"4"` still read as `4`.
  UrdumeValue<int> get onlyInt => switch (_state.raw) {
    final double raw when _state.value != null && raw % 1 != 0 => _invalid<int>(
      'expected int, got ${shown(raw, hide: _private)} (has a fractional part)',
    ),
    _ => this,
  };
}
