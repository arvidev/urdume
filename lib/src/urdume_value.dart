import 'dart:convert';
import 'dart:typed_data';

import 'decode_json_inline.dart'
    if (dart.library.js_interop) 'decode_json_inline.dart'
    if (dart.library.isolate) 'decode_json_isolated.dart';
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
  ///
  /// With no [keys], the value is absent.
  UrdumeValue<T> getAny<T>(List<String> keys) => keys.isEmpty
      ? UrdumeValue<T>._child(null, null, _AnyOf(this, const <String>[]))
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
  UrdumeValue<dynamic> get decode => decodeJson();

  /// The same as [decode], as a method. [source] labels the payload (such
  /// as `GET /orders`) in exceptions and failures read from it.
  UrdumeValue<dynamic> decodeJson({String? source}) {
    try {
      return UrdumeValue<dynamic>(jsonDecode(this), source: source);
    } on FormatException catch (e) {
      return _invalidJson(this, e, source);
    }
  }

  /// The old name of [decodeJson].
  @Deprecated('Use decodeJson() instead.')
  UrdumeValue<dynamic> staticDecode() => decodeJson();

  /// [decodeJson] in a separate isolate, so a large body doesn't block the
  /// current one. Never throws. Without isolates (the web), it decodes on
  /// the current thread.
  ///
  /// ```dart
  /// final root = await response.body.decodeIsolated();
  /// ```
  Future<UrdumeValue<dynamic>> decodeIsolated({String? source}) async {
    try {
      return UrdumeValue<dynamic>(
        await decodeJsonIsolated(this),
        source: source,
      );
    } on FormatException catch (e) {
      return _invalidJson(this, e, source);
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
/// response.bodyBytes.decode.get<String>('name').orNull;
/// ```
extension UrdumeDecodeBytes on Uint8List {
  /// Decodes these UTF-8 JSON bytes into a root [UrdumeValue]. Never throws:
  /// invalid UTF-8 or JSON fails like [UrdumeDecode.decode].
  UrdumeValue<dynamic> get decode => decodeJson();

  /// The same as [decode], as a method, with a [source] label like
  /// [UrdumeDecode.decodeJson].
  UrdumeValue<dynamic> decodeJson({String? source}) {
    try {
      return UrdumeValue<dynamic>(_utf8Json.convert(this), source: source);
    } on FormatException catch (e) {
      return _invalidJson(this, e, source);
    }
  }

  /// The old name of [decodeJson].
  @Deprecated('Use decodeJson() instead.')
  UrdumeValue<dynamic> staticDecode() => decodeJson();

  /// [decodeJson] in a separate isolate, like [UrdumeDecode.decodeIsolated].
  Future<UrdumeValue<dynamic>> decodeIsolated({String? source}) async {
    try {
      return UrdumeValue<dynamic>(
        await decodeJsonBytesIsolated(this),
        source: source,
      );
    } on FormatException catch (e) {
      return _invalidJson(this, e, source);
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
              source: error.source,
            ),
    )),
  );
  return root;
}

/// [route]'s steps after the first, read from [stored]: the rest of a
/// [Urdume.readContext] path, without parsing it again.
UrdumeValue<T> followTail<T>(UrdumeValue<dynamic> stored, Route route) {
  final Object tail = route.tail;
  if (tail is String) return stored.get<T>(tail);
  if (tail is int) return stored.at<T>(tail);
  return stored._along<T>(tail as Route);
}

UrdumeValue<dynamic> _invalidJson(
  Object input,
  FormatException e,
  String? source,
) {
  final int? offset = e.offset;
  return UrdumeValue<dynamic>._failed(
    input,
    null,
    source == null ? null : _Root(input, source),
    UrdumeException(
      '',
      // The reason is the platform's text, and JavaScript engines quote
      // the source in it, so it is left out when values are redacted.
      omitsOutsideText
          ? (offset == null ? 'invalid JSON' : 'invalid JSON (offset $offset)')
          : 'invalid JSON: ${e.message}'
                '${offset == null ? '' : ' (offset $offset)'}',
      source: source,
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
/// message can list them, or when it was given no keys at all. Otherwise
/// the same as [node].
final class _AnyOf {
  const _AnyOf(this.node, this.keys);

  final Object node;

  final List<String> keys;
}

/// The parent of a root value read from a payload labeled [source].
final class _Root {
  const _Root(this.raw, this.source);

  final Object? raw;

  final String source;
}

/// The parent of a blank string turned into `null` by `blankAsNull`. Its
/// real parent is [node], and [raw] is the blank string.
final class _Blank {
  const _Blank(this.node, this.raw);

  final Object? node;

  final Object? raw;
}

/// The parent of a `DateTime` read from a number that went through `where`
/// or `parse`, after which `fromSeconds` can't read it again, or through
/// `fromSeconds` itself, when [inSeconds]. Its real parent is [node].
final class _Settled {
  const _Settled(this.node, {this.inSeconds = false});

  final Object? node;

  final bool inSeconds;
}

/// [parent] without a [_Settled] around it.
Object? _unsettled(Object? parent) => parent is _Settled ? parent.node : parent;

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
  _Blank(:final Object node) || _Settled(:final Object node) => _keyOf(node),
  _ => null,
};

/// The raw JSON value of [node]. For a value `blankAsNull` turned into
/// `null`, the blank string.
Object? _rawOf(Object node) => switch (node) {
  final _State<Object?> state =>
    state.parent is _Blank ? (state.parent! as _Blank).raw : state.raw,
  final _Trail trail => trail.raw,
  final _AnyOf any => _rawOf(any.node),
  final _Root root => root.raw,
  final _Blank blank => blank.node == null ? null : _rawOf(blank.node!),
  final _Settled settled => settled.node == null ? null : _rawOf(settled.node!),
  _ => node,
};

/// The node [node] was read from (`null` at the root).
Object? _parentOf(Object node) => switch (node) {
  final _State<Object?> state => _nodeAbove(state.key, state.parent),
  final _Trail trail => trail.parent,
  final _AnyOf any => _parentOf(any.node),
  _Blank(:final Object node) || _Settled(:final Object node) => _parentOf(node),
  _ => null,
};

/// The label of the payload [node] was read from, if it has one.
String? _sourceOf(Object? node) {
  while (true) {
    switch (node) {
      case final _Root root:
        return root.source;
      case final _State<Object?> state:
        node = state.parent;
      case final _Trail trail:
        node = trail.base;
      case final _AnyOf any:
        node = any.node;
      case final _Blank blank:
        node = blank.node;
      case final _Settled settled:
        node = settled.node;
      default:
        return null;
    }
  }
}

/// [error] labeled with [source], unless it already has a label.
UrdumeException _sourced(UrdumeException error, String? source) =>
    source == null || error.source != null
    ? error
    : UrdumeException(
        error.path,
        error.message,
        hint: error.hint,
        source: source,
      );

/// The path of a value whose last step is [key], read from [parent].
String _pathOf(Object? key, Object? parent) {
  if (key == null) {
    // `getAny([])`: the path of the value it was called on.
    return parent is _AnyOf ? _pathOf(_keyOf(parent), _parentOf(parent)) : '';
  }
  // Only the root has no key, and every value with a key has a parent.
  final String base = _pathOf(_keyOf(parent!), _parentOf(parent));
  return key is int ? '$base[$key]' : joinPath(base, key as String);
}

/// [_pathOf] for messages: a key under a `RedactKey` with `redactChildKeys`
/// is written `<redacted>`.
String _errorPath(Object? key, Object? parent) =>
    keyed && redactedKeys.isNotEmpty
    ? _maskedPath(key, parent)
    : _pathOf(key, parent);

String _maskedPath(Object? key, Object? parent) {
  if (key == null) {
    return parent is _AnyOf
        ? _maskedPath(_keyOf(parent), _parentOf(parent))
        : '';
  }
  final Object? above = _keyOf(parent!);
  final Object? top = _parentOf(parent);
  final String base = _maskedPath(above, top);
  if (key is int) return '$base[$key]';
  return joinPath(
    base,
    _masksBelow(above, top, parent) ? redactedStep : key as String,
  );
}

/// [key] for an [UrdumeFailure]: `<redacted>` under a `RedactKey` with
/// `redactChildKeys`.
Object? _failureKey(Object? key, Object? parent) =>
    key is String &&
        parent != null &&
        keyed &&
        _masksBelow(_keyOf(parent), _parentOf(parent), parent)
    ? redactedStep
    : key;

/// Whether the keys right under the node [node], read with [key] from
/// [above], are written `<redacted>`: [key] has `redactChildKeys`, or [node]
/// is a root that holds the raw value of one of those (see [_masksRaw]).
bool _masksBelow(Object? key, Object? above, Object node) =>
    picksChildKeys(redactedKeys, key) ||
    ((above == null || above is _Root) && _masksRaw(_rawOf(node)));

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

// ── Values whose callbacks are running ────────────────────────────────────
//
// `where`, `parse`, readers and filters run code that may write a message.
// Whether their value is under one of `Urdume.redactKeys` is only checked
// when one is written.

/// The states of the running callbacks, innermost last.
final List<_State<Object?>> _pending = <_State<Object?>>[];

/// Whether each checked state of [_pending], from the first, raised
/// [hiding].
final List<bool> _raised = <bool>[];

/// Raw values whose keys are written `<redacted>` while a message is
/// written about them, besides those of [_pending]: see [explain].
final List<Object> _maskedRoots = <Object>[];

/// Whether [raw] is the raw value of a running callback whose key has
/// `redactChildKeys`, or in [_maskedRoots]: reads that start from it write
/// the keys right under it `<redacted>`. Compared by identity.
bool _masksRaw(Object? raw) {
  if (raw is! Map<dynamic, dynamic>) return false;
  for (int i = _maskedRoots.length - 1; i >= 0; i--) {
    if (identical(_maskedRoots[i], raw)) return true;
  }
  for (int i = _pending.length - 1; i >= 0; i--) {
    final _State<Object?> state = _pending[i];
    if ((identical(state.raw, raw) || identical(state.value, raw)) &&
        picksChildKeys(redactedKeys, _lastKey(state.key))) {
      return true;
    }
  }
  return false;
}

/// Runs [body] with the keys right under [raw] written `<redacted>`.
R maskingKeysOf<R>(Object raw, R Function() body) {
  _maskedRoots.add(raw);
  try {
    return body();
  } finally {
    _maskedRoots.removeLast();
  }
}

/// Checks the running callbacks not checked yet: each one whose value is
/// under one of `Urdume.redactKeys` raises [hiding] until it ends. Returns
/// whether values are hidden.
@pragma('vm:prefer-inline')
bool hidesPending() => _raised.length < _pending.length && _checkPending();

@pragma('vm:never-inline')
bool _checkPending() {
  final List<RedactKey> keys = redactedKeys;
  while (_raised.length < _pending.length) {
    final _State<Object?> state = _pending[_raised.length];
    final bool hides =
        keys.isNotEmpty &&
        _throughAny(
          keys,
          _lastKey(state.key),
          _nodeAbove(state.key, state.parent),
        );
    if (hides) hiding++;
    _raised.add(hides);
  }
  return hiding > 0;
}

/// Ends the innermost callback.
void _endPending() {
  _pending.removeLast();
  if (_raised.length > _pending.length && _raised.removeLast()) hiding--;
}

// ── Where an exception was thrown ─────────────────────────────────────────

/// The JSON a value that threw came from (a map or list), and the first
/// step of its path. Set by `required` and `optional`.
final Expando<(Object, Object?)> _thrownFrom = Expando<(Object, Object?)>();

/// The root raw value of the value with these fields, and the first step
/// below it (`null` for the root itself).
(Object?, Object?) _rootOf(Object? raw, Object? key, Object? parent) {
  Object? step = _lastKey(key);
  Object? node = _nodeAbove(key, parent);
  if (node == null) return (raw, null);
  while (true) {
    final Object? above = _parentOf(node!);
    if (above == null) return (_rawOf(node), step);
    step = _keyOf(node);
    node = above;
  }
}

/// [error], noted as thrown by the value with these fields.
UrdumeException _tagged(
  UrdumeException error,
  Object? raw,
  Object? key,
  Object? parent,
) {
  final (Object? root, Object? step) = _rootOf(raw, key, parent);
  if (root is Map<dynamic, dynamic> || root is List<dynamic>) {
    _thrownFrom[error] = (root!, step);
  }
  return error;
}

/// The path of [error], thrown from inside [raw] (or [value], what was made
/// of it), with its first key written `<redacted>`. An exception thrown by a
/// value of another JSON keeps its path. For one built by hand, that key is
/// the longest key of [raw] the path starts with.
String maskedChildPath(UrdumeException error, Object? raw, [Object? value]) {
  final String path = error.path;
  final (Object, Object?)? from = _thrownFrom[error];
  Object? first;
  if (from != null) {
    if (!identical(from.$1, raw) && !identical(from.$1, value)) return path;
    first = from.$2;
  }
  if (from == null) {
    if (raw is Map<dynamic, dynamic>) {
      try {
        for (final Object? key in raw.keys) {
          if (key is String &&
              _startsWithKey(path, key) &&
              (first == null || key.length > (first as String).length)) {
            first = key;
          }
        }
      } on Exception {
        // Keeps what was found so far.
      }
    }
  }
  return first is String && _startsWithKey(path, first)
      ? '$redactedStep${path.substring(first.length)}'
      : path;
}

/// Whether the first step of [path] is [key].
bool _startsWithKey(String path, String key) {
  if (key.isEmpty || !path.startsWith(key)) return false;
  if (path.length == key.length) return true;
  final int next = path.codeUnitAt(key.length);
  return next == 0x2E || next == 0x5B; // . or [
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
  if (parent == null || parent is _Root || parent is _Blank) return false;
  if (parent is _AnyOf && parent.keys.isEmpty) return true;
  while (_rawOf(parent!) == null) {
    final Object? above = _parentOf(parent);
    if (above == null || above is _Root) return true;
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
  while (parent != null && parent is! _Root && _rawOf(parent) == null) {
    key = _keyOf(parent);
    parent = _parentOf(parent);
    self = false;
  }
  if (parent is _AnyOf && parent.keys.isEmpty) return 'no keys given';
  if (parent == null || parent is _Root) {
    return self ? null : 'the root is null';
  }
  final Object container = _rawOf(parent)!;
  final Object? parentKey = _keyOf(parent);
  final String path = _errorPath(parentKey, _parentOf(parent));
  final String isNull = '${_errorPath(key, parent)} is null';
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
  final bool mask = keyed && _masksBelow(parentKey, _parentOf(parent), parent);
  final String shownName = mask ? redactedStep : name;
  try {
    if (container.containsKey(name)) return self ? null : isNull;
    final String what = parent is! _AnyOf
        ? 'no key "$shownName"'
        : mask
        ? 'none of the keys'
        : 'none of ${parent.keys.map((k) => '"$k"').join(', ')}';
    return '$what in $where, which '
        '${container.isEmpty ? 'is empty' : 'has ${keysOf(container)}'}';
  } on Exception {
    return 'could not read the key "$shownName" from $where';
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
  /// final root = UrdumeValue(jsonDecode(body), source: 'GET /users');
  /// root.at(0).get<String>('name').orNull;
  /// ```
  ///
  /// [source] labels the payload in exceptions and failures read from it.
  UrdumeValue(Object? raw, {String? source})
    : this._((
        raw: raw,
        value: convertHere<T>(raw),
        key: null,
        parent: source == null ? null : _Root(raw, source),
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
  /// reports it. With none of [keys] there, it is absent at the first; with
  /// no [keys], it is absent.
  UrdumeValue<R> getAny<R>(List<String> keys) {
    if (keys.isEmpty) {
      if (_state.error case final UrdumeException error) {
        return UrdumeValue<R>._failed(null, _state.key, _state.parent, error);
      }
      return UrdumeValue<R>._child(
        null,
        null,
        _AnyOf(_state, const <String>[]),
      );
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
      parent: here ? _unsettled(_state.parent) : _state,
      error: error,
    ));
  }

  /// [getPath] with an already split [route].
  UrdumeValue<R> _along<R>(Route route) {
    final UrdumeException? error = _state.error;
    final Object? raw = error == null
        ? _steps(_state.raw, route.steps, route.steps.length - 1)
        : null;
    return UrdumeValue<R>._((
      raw: raw,
      value: error == null ? convertHere<R>(raw) : null,
      key: route,
      parent: _state,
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
      parent: _unsettled(_state.parent),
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
  /// the result is invalid; an [UrdumeException] it throws keeps its path.
  /// With a nullable [T], JSON `null` reaches [parser] too, and `null` back
  /// is a `null` [R] when [R] is nullable.
  UrdumeValue<R> parse<R>(R? Function(T value) parser) {
    final T? value = _state.value;
    if (value == null) return _parseNull<R>(parser);
    if (keyed || Urdume.onFailure != null) return _parse<R>(value, parser);
    final R? parsed;
    try {
      parsed = parser(value);
    } on UrdumeException catch (e) {
      return _sameRoot(e) ? _threw<R>(e) : _invalidAt<R>(e);
    } catch (e) {
      if (e is! Exception && e is! TypeError) rethrow;
      return _threw<R>(e);
    }
    if (parsed == null) {
      return _invalid<R>('could not be parsed into ${typeName(R)}');
    }
    return _parsed<R>(parsed);
  }

  /// A valid [R] at this path, built by `parse`.
  @pragma('vm:prefer-inline')
  UrdumeValue<R> _parsed<R>(R parsed) => UrdumeValue<R>._((
    raw: _state.raw,
    value: parsed,
    key: _state.key,
    parent: parsed is DateTime && _state.raw is num
        ? _Settled(_unsettled(_state.parent))
        : _state.parent,
    error: null,
  ));

  /// An invalid [R]: the parser threw [error].
  UrdumeValue<R> _threw<R>(Object error) => _invalid<R>(
    'could not be parsed into ${typeName(R)}, threw ${thrown(error)}',
  );

  /// Whether [error] was thrown by a value of the same JSON as this one,
  /// but not from inside it: its path is then already whole.
  bool _sameRoot(UrdumeException error) {
    final Object? root = _thrownFrom[error]?.$1;
    return root != null &&
        !identical(root, _state.raw) &&
        identical(root, _rootOf(_state.raw, _state.key, _state.parent).$1);
  }

  /// [parse] without a value: JSON `null` of a nullable [T] is parsed.
  @pragma('vm:never-inline')
  UrdumeValue<R> _parseNull<R>(R? Function(T value) parser) {
    if (!_holdsNull) return _empty<R>();
    return _parse<R>(null as T, parser);
  }

  /// [parse] run quietly, so reads inside [parser] report through this
  /// value once, and hiding values under one of `Urdume.redactKeys`.
  @pragma('vm:never-inline')
  UrdumeValue<R> _parse<R>(T value, R? Function(T value) parser) {
    final bool quiet = Urdume.onFailure != null;
    final bool pending = keyed;
    R? parsed;
    if (quiet) quietDepth++;
    if (pending) _pending.add(_state);
    try {
      parsed = parser(value);
    } on UrdumeException catch (e) {
      return _sameRoot(e) ? _threw<R>(e) : _invalidAt<R>(e);
    } catch (e) {
      if (e is! Exception && e is! TypeError) rethrow;
      return _threw<R>(e);
    } finally {
      if (quiet) quietDepth--;
      if (pending) _endPending();
    }
    if (parsed != null) return _parsed<R>(parsed);
    if (value == null && null is R) {
      return UrdumeValue<R>._child(null, _state.key, _state.parent);
    }
    return _invalid<R>('could not be parsed into ${typeName(R)}');
  }

  /// [test] run quietly, and hiding values under one of `Urdume.redactKeys`.
  @pragma('vm:never-inline')
  bool _guardedTest(T value, bool Function(T value) test) {
    final bool quiet = Urdume.onFailure != null;
    final bool pending = keyed;
    if (quiet) quietDepth++;
    if (pending) _pending.add(_state);
    try {
      return test(value);
    } catch (e) {
      if (e is! Exception && e is! TypeError) rethrow;
      return false;
    } finally {
      if (quiet) quietDepth--;
      if (pending) _endPending();
    }
  }

  /// Keeps the value only if it passes [test].
  ///
  /// ```dart
  /// data.get<int>('age').where((a) => a >= 0).required;
  /// ```
  ///
  /// A rejected value is invalid, and so is everything read from it. Its
  /// message says [reason] when given. With a nullable [T], JSON `null` is
  /// tested too.
  UrdumeValue<T> where(bool Function(T value) test, {String? reason}) {
    final T? value = _state.value;
    if (value == null) return _whereNull(test, reason);
    bool passed;
    if (!keyed && Urdume.onFailure == null) {
      try {
        passed = test(value);
      } catch (e) {
        if (e is! Exception && e is! TypeError) rethrow;
        passed = false;
      }
    } else {
      passed = _guardedTest(value, test);
    }
    if (!passed) return _rejected(reason);
    return value is DateTime && _state.raw is num ? _settled() : this;
  }

  /// This value, after which `fromSeconds` can't read it again.
  UrdumeValue<T> _settled() => _state.parent is _Settled
      ? this
      : UrdumeValue<T>._((
          raw: _state.raw,
          value: _state.value,
          key: _state.key,
          parent: _Settled(_state.parent),
          error: null,
        ));

  /// [where] without a value: JSON `null` of a nullable [T] is tested.
  @pragma('vm:never-inline')
  UrdumeValue<T> _whereNull(bool Function(T value) test, String? reason) {
    if (!_holdsNull) return _empty<T>();
    return _guardedTest(null as T, test) ? this : _rejected(reason);
  }

  UrdumeValue<T> _rejected(String? reason) => _invalid<T>(
    reason == null ? 'failed validation' : 'failed validation: $reason',
  );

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
  ]) => _items<E>(read, null);

  /// [items], keeping only the items [test] accepts. A rejected item is not
  /// a failure: it does not reach `Urdume.onFailure`.
  ///
  /// ```dart
  /// data.get('orders').itemsWhere<Order>(
  ///   (o) => o.get<String>('status').orNull != 'draft',
  /// ).or(const []);
  /// ```
  UrdumeValue<List<E>> itemsWhere<E>(
    bool Function(UrdumeValue<dynamic> item) test, [
    E? Function(UrdumeValue<dynamic> item)? read,
  ]) => _items<E>(read, test);

  UrdumeValue<List<E>> _items<E>(
    E? Function(UrdumeValue<dynamic> item)? read,
    bool Function(UrdumeValue<dynamic> item)? test,
  ) {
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
    if (read == null && test == null) {
      // The common case, with no check per item.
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
      _itemsWith<E>(raw, result, read, test);
    }
    return UrdumeValue<List<E>>._((
      raw: raw,
      value: result,
      key: _state.key,
      parent: _state.parent,
      error: null,
    ));
  }

  /// The items of [raw] that [test] keeps, built by [read], into [result].
  void _itemsWith<E>(
    List<dynamic> raw,
    List<E> result,
    E? Function(UrdumeValue<dynamic> item)? read,
    bool Function(UrdumeValue<dynamic> item)? test,
  ) {
    for (int i = 0; i < raw.length; i++) {
      final Object? item = raw[i];
      if (test != null && !_keeps(UrdumeOperation.items, item, i, test)) {
        continue;
      }
      if (read != null) {
        final E? value = _readElement<E>(UrdumeOperation.items, item, i, read);
        if (value != null) result.add(value);
        continue;
      }
      final E? value = convertHere<E>(item);
      if (value != null) {
        result.add(value);
      } else if (item == null && null is E) {
        result.add(null as E);
      } else if (Urdume.onFailure != null) {
        _skipped<E>(UrdumeOperation.items, item, i);
      }
    }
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
  ]) => read == null
      ? _plainEntries<V>()
      : _entries<String, V>(UrdumeOperation.entries, read, null);

  /// [entries] with no reader: the common case, with no check per entry.
  UrdumeValue<Map<String, V>> _plainEntries<V>() {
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
      final V? value = convertHere<V>(item);
      if (value != null) {
        result[key] = value;
      } else if (item == null && null is V) {
        result[key] = null as V;
      } else if (Urdume.onFailure != null) {
        _skipped<V>(UrdumeOperation.entries, item, key);
      }
    });
    return UrdumeValue<Map<String, V>>._((
      raw: raw,
      value: result,
      key: _state.key,
      parent: _state.parent,
      error: null,
    ));
  }

  /// [entries], keeping only the values [test] accepts. A rejected entry is
  /// not a failure: it does not reach `Urdume.onFailure`.
  UrdumeValue<Map<String, V>> entriesWhere<V>(
    bool Function(UrdumeValue<dynamic> value) test, [
    V? Function(UrdumeValue<dynamic> value)? read,
  ]) => _entries<String, V>(UrdumeOperation.entries, read, test);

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
  ]) => _entries<K, V>(UrdumeOperation.mapOf, read, null);

  /// [mapOf], keeping only the values [test] accepts. A rejected entry is not
  /// a failure: it does not reach `Urdume.onFailure`.
  UrdumeValue<Map<K, V>> mapOfWhere<K, V>(
    bool Function(UrdumeValue<dynamic> value) test, [
    V? Function(UrdumeValue<dynamic> value)? read,
  ]) => _entries<K, V>(UrdumeOperation.mapOf, read, test);

  /// [entries] (keys kept as they are) and [mapOf] (keys converted to [K]).
  UrdumeValue<Map<K, V>> _entries<K, V>(
    UrdumeOperation operation,
    V? Function(UrdumeValue<dynamic> value)? read,
    bool Function(UrdumeValue<dynamic> value)? test,
  ) {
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
    final bool convertKeys = operation == UrdumeOperation.mapOf;
    final Map<K, V> result = <K, V>{};
    // `forEach` visits a map without allocating an entry for each key.
    raw.forEach((Object? key, Object? item) {
      if (key is! String) return;
      if (test != null && !_keeps(operation, item, key, test)) return;
      final K? converted;
      if (convertKeys) {
        converted = convertHere<K>(key);
        if (converted == null) {
          if (Urdume.onFailure != null) _skippedKey<K>(key, item);
          return;
        }
      } else {
        converted = key as K;
      }
      final V? value;
      if (read != null) {
        value = _readElement<V>(operation, item, key, read);
      } else {
        value = convertHere<V>(item);
        if (value == null) {
          if (item == null && null is V) {
            result[converted as K] = null as V;
            return;
          }
          if (Urdume.onFailure != null) _skipped<V>(operation, item, key);
        }
      }
      if (value != null) result[converted as K] = value;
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

  /// Whether this value is a JSON `null` that a nullable [T] accepts.
  bool get _holdsNull =>
      null is T &&
      _state.raw == null &&
      _state.error == null &&
      !_absent(_lastKey(_state.key), _nodeAbove(_state.key, _state.parent));

  /// The path of this value in messages.
  String get _errorPathHere =>
      _errorPath(_lastKey(_state.key), _nodeAbove(_state.key, _state.parent));

  /// The exception for this value: the inherited one, or a fresh
  /// explanation.
  UrdumeException _error() => _state.error ?? _failure();

  void _report(
    UrdumeOperation operation,
    UrdumeException Function() error, [
    Object? fallback,
  ]) => notify(() {
    final String? source = _sourceOf(_state.parent);
    return UrdumeFailure(
      operation: operation,
      path: _errorPathHere,
      key: _failureKey(key, _nodeAbove(_state.key, _state.parent)),
      raw: _state.raw,
      type: T,
      error: _sourced(error(), source),
      fallback: fallback,
      source: source,
    );
  });

  /// Reports an element that `items`, `entries` or `mapOf` skipped because
  /// it did not convert to [E].
  void _skipped<E>(UrdumeOperation operation, Object? raw, Object key) =>
      notify(() {
        final String? source = _sourceOf(_state);
        return UrdumeFailure(
          operation: operation,
          path: _errorPath(key, _state),
          key: _failureKey(key, _state),
          raw: raw,
          type: E,
          error: _sourced(
            _valueless<E>(raw, key, _state, null)._failure(),
            source,
          ),
          source: source,
        );
      });

  /// Reports an entry that `mapOf` skipped because its key did not convert
  /// to [K].
  void _skippedKey<K>(String key, Object? raw) => notify(() {
    final String at = _errorPath(key, _state);
    final String? source = _sourceOf(_state);
    return UrdumeFailure(
      operation: UrdumeOperation.mapOf,
      path: at,
      key: _failureKey(key, _state),
      raw: raw,
      type: K,
      error: UrdumeException(
        at,
        'skipped, the key is not a valid ${typeName(K)}',
        source: source,
      ),
      source: source,
    );
  });

  /// Reports an element that `items`, `entries` or `mapOf` skipped, with
  /// [error] as the reason.
  void _skippedBecause(
    UrdumeOperation operation,
    Object? raw,
    Object key,
    Type type,
    UrdumeException Function(String at) error,
  ) => notify(() {
    final String at = _errorPath(key, _state);
    final String? source = _sourceOf(_state);
    return UrdumeFailure(
      operation: operation,
      path: at,
      key: _failureKey(key, _state),
      raw: raw,
      type: type,
      error: _sourced(error(at), source),
      source: source,
    );
  });

  /// Whether [test] keeps the element of `itemsWhere`, `entriesWhere` or
  /// `mapOfWhere` at [key]. One that throws an [Exception] or [TypeError] is
  /// skipped and reported.
  bool _keeps(
    UrdumeOperation operation,
    Object? raw,
    Object key,
    bool Function(UrdumeValue<dynamic> element) test,
  ) {
    final UrdumeValue<dynamic> element = UrdumeValue<dynamic>._child(
      raw,
      key,
      _state,
    );
    final bool pending = keyed;
    Object? thrownError;
    quietDepth++;
    if (pending) _pending.add(element._state);
    try {
      return test(element);
    } catch (e) {
      if (e is! Exception && e is! TypeError) rethrow;
      thrownError = e;
    } finally {
      quietDepth--;
      if (pending) _endPending();
    }
    if (Urdume.onFailure != null) {
      final Object error = thrownError;
      _skippedBecause(
        operation,
        raw,
        key,
        bool,
        (at) =>
            UrdumeException(at, 'skipped, the filter threw ${thrown(error)}'),
      );
    }
    return false;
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
    // Under one of `Urdume.redactKeys`, the reader may read the raw value
    // away from its path: its messages hide values too.
    final bool pending = keyed;
    UrdumeException? error;
    E? value;
    quietDepth++;
    if (pending) _pending.add(element._state);
    try {
      value = read(element);
    } on UrdumeException catch (e) {
      error = e;
    } catch (e) {
      if (e is! Exception && e is! TypeError) rethrow;
      error = UrdumeException(
        element._errorPathHere,
        'skipped, the reader threw ${thrown(e)}',
      );
    } finally {
      quietDepth--;
      if (pending) _endPending();
    }
    if (value == null && Urdume.onFailure != null) {
      _skippedBecause(
        operation,
        raw,
        key,
        E,
        (at) =>
            error ?? UrdumeException(at, 'skipped, the reader returned null'),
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
    UrdumeException(_errorPathHere, message),
  );

  /// An invalid [R] for [error], thrown from inside this value: its path
  /// continues this one.
  UrdumeValue<R> _invalidAt<R>(UrdumeException error) => UrdumeValue<R>._failed(
    _state.raw,
    _state.key,
    _state.parent,
    UrdumeException(
      joinPath(
        _errorPathHere,
        keyed && picksChildKeys(redactedKeys, key)
            ? maskedChildPath(error, _state.raw, _state.value)
            : error.path,
      ),
      error.message,
      hint: error.hint,
      source: error.source,
    ),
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
    final Object? above = _nodeAbove(_state.key, _state.parent);
    final String at = _errorPath(key, above);
    if (raw == null) {
      final String type = typeName(T);
      if (_state.parent is _Blank) {
        return UrdumeException(at, 'is blank, expected $type', hint: hint);
      }
      final String? why = _whyMissing(key, above);
      return UrdumeException(
        at,
        why == null
            ? 'is null, expected $type'
            : 'is missing, expected $type ($why)',
        hint: hint,
      );
    }
    final UrdumeException nested = explain<T>(
      raw,
      maskKeys:
          keyed &&
          (picksChildKeys(redactedKeys, key) ||
              ((above == null || above is _Root) && _masksRaw(raw))),
    );
    return UrdumeException(
      joinPath(at, nested.path),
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
  final UrdumeException failure = _sourced(
    value._failure(hint: _absentHint),
    _sourceOf(parent),
  );
  if (Urdume.onFailure != null) {
    value._report(UrdumeOperation.required, () => failure);
  }
  throw _tagged(failure, raw, key, parent);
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
  final UrdumeException failure = _sourced(value._error(), _sourceOf(parent));
  if (Urdume.onFailure != null) value._report(operation, () => failure);
  throw _tagged(failure, raw, key, parent);
}

/// The old way to reject decimals in `int`.
extension UrdumeOnlyInt on UrdumeValue<int> {
  /// No effect: `get<int>` already rejects decimals. To turn one into an
  /// `int`, read it as a `double` and use `truncated` or `rounded`.
  @Deprecated('get<int> already rejects decimals; remove onlyInt.')
  UrdumeValue<int> get onlyInt => this;
}

/// Turns a number into an `int` on purpose.
extension UrdumeNum<T extends num?> on UrdumeValue<T> {
  /// The number without its fractional part: `4.9` gives `4`, `-2.5` gives
  /// `-2`.
  ///
  /// ```dart
  /// data.get<double>('price').truncated.or(0);
  /// ```
  ///
  /// Invalid outside the 64-bit range.
  UrdumeValue<int> get truncated => _whole(false);

  /// The nearest `int`, halves away from zero: `4.5` gives `5`, `-2.5` gives
  /// `-3`. Invalid outside the 64-bit range.
  UrdumeValue<int> get rounded => _whole(true);

  UrdumeValue<int> _whole(bool round) {
    final num? value = _state.value;
    if (value == null) return _empty<int>();
    // On the web a whole double is an int: its range is checked too.
    final int? whole = value is int && !jsNumbers
        ? value
        : toInt64(round ? value.roundToDouble() : value.toDouble());
    if (whole == null) {
      return _invalid<int>(
        'expected int, got ${shown(value, hide: _private)} '
        '(outside the 64-bit range)',
      );
    }
    return UrdumeValue<int>._((
      raw: _state.raw,
      value: whole,
      key: _state.key,
      parent: _state.parent,
      error: null,
    ));
  }
}

/// Epoch seconds for `DateTime`.
extension UrdumeDateTime<T extends DateTime?> on UrdumeValue<T> {
  /// Reads a JSON number as seconds since the epoch, instead of the
  /// milliseconds `get<DateTime>` assumes. A fraction is kept to the
  /// microsecond.
  ///
  /// ```dart
  /// data.get<DateTime>('exp').fromSeconds.required; // 1795773600
  /// ```
  ///
  /// A date written as text is left as it is. Use it right after `get`:
  /// after `where` or `parse`, a number is invalid.
  UrdumeValue<T> get fromSeconds {
    final Object? raw = _state.raw;
    if (raw is! num || _state.error != null) return this;
    final Object? parent = _state.parent;
    if (parent is _Settled) {
      if (parent.inSeconds) return this;
      return _invalid<T>(
        'fromSeconds must come right after get, before where or parse',
      );
    }
    final DateTime? time = fromEpochSeconds(raw);
    if (time == null) {
      return _invalid<T>(
        'expected ${typeName(T)}, got ${shown(raw, hide: _private)} '
        '(not a valid epoch in seconds)',
      );
    }
    return UrdumeValue<T>._((
      raw: raw,
      value: time as T,
      key: _state.key,
      parent: _Settled(parent, inSeconds: true),
      error: null,
    ));
  }
}

/// Blank strings, common in older APIs.
extension UrdumeString<T extends String?> on UrdumeValue<T> {
  /// Reads an empty or whitespace-only string as JSON `null`: `orNull` and
  /// `or` give the fallback without reporting a failure, and `required`
  /// says `is blank`.
  ///
  /// ```dart
  /// data.get<String>('nickname').blankAsNull.or('-');
  /// ```
  UrdumeValue<T> get blankAsNull {
    final String? value = _state.value;
    if (value == null || !_isBlank(value)) return this;
    return UrdumeValue<T>._((
      raw: null,
      value: null,
      key: _state.key,
      parent: _Blank(_state.parent, _state.raw),
      error: null,
    ));
  }
}

/// Whether [s] is empty or only whitespace, without trimming the usual
/// text that starts with a visible ASCII character.
bool _isBlank(String s) {
  if (s.isEmpty) return true;
  final int first = s.codeUnitAt(0);
  if (first > 0x20 && first < 0x7F) return false;
  return s.trim().isEmpty;
}
