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
  /// Shortcut for `UrdumeValue(this).get<T>(key)`. Never throws; finish the
  /// chain with a terminal such as `orNull`, `or`, or `required`.
  UrdumeValue<T> get<T>(String key) => UrdumeValue<dynamic>(this).get<T>(key);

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
  /// Shortcut for `UrdumeValue(this).getPath<T>(path)`:
  ///
  /// ```dart
  /// data.getPath<String>('owner.address.city').orNull;
  /// ```
  UrdumeValue<T> getPath<T>(String path) =>
      UrdumeValue<dynamic>(this).getPath<T>(path);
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
          'invalid JSON: ${e.message}'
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

/// The path of a value whose last step is [key], read from [parent].
String _pathOf(Object? key, Object? parent) {
  if (key == null) return '';
  // Only the root has no key, and every value with a key has a parent.
  final _State<Object?> state = parent! as _State<Object?>;
  final String base = _pathOf(state.key, state.parent);
  return key is int ? '$base[$key]' : joinPath(base, key as String);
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
  UrdumeValue._child(Object? raw, Object? key, Object? parent)
    : this._((
        raw: raw,
        value: convert<T>(raw),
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
  T? get orNull {
    final T? value = _state.value;
    if (value == null && Urdume.onFailure != null && _isInvalid) {
      _report(UrdumeOperation.orNull, _error);
    }
    return value;
  }

  /// The converted value, or [fallback] when it is missing or invalid.
  ///
  /// ```dart
  /// data.get<int>('age').or(0);
  /// ```
  T or(T fallback) {
    final T? value = _state.value;
    if (value != null) return value;
    if (Urdume.onFailure != null && _isInvalid) {
      _report(UrdumeOperation.or, _error, fallback);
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
  T orElse(T Function() fallback) {
    final T? value = _state.value;
    if (value != null) return value;
    final T computed = fallback();
    if (Urdume.onFailure != null && _isInvalid) {
      _report(UrdumeOperation.orElse, _error, computed);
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
  T get required {
    if (_state.value case final value?) return value;
    if (!_isInvalid && null is T) return null as T;
    final UrdumeException error = _error();
    if (Urdume.onFailure != null) {
      _report(UrdumeOperation.required, () => error);
    }
    throw error;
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
  T? get optional {
    if (_state.value case final value?) return value;
    if (!_isInvalid) return null;
    final UrdumeException error = _error();
    if (Urdume.onFailure != null) {
      _report(UrdumeOperation.optional, () => error);
    }
    throw error;
  }

  /// The raw value as it came from the JSON, before any conversion.
  ///
  /// `null` when the key or index is missing.
  Object? get raw => _state.raw;

  /// Where this value came from, e.g. `user.addresses[0].zip`.
  ///
  /// Empty for the root value.
  String get path => _pathOf(_state.key, _state.parent);

  /// The last step of [path]: the `String` key passed to [get], the `int`
  /// index passed to [at], or `null` for the root value.
  Object? get key => _state.key;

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
  UrdumeValue<R> get<R>(String key) {
    if (_state.error case final UrdumeException error) {
      return UrdumeValue<R>._failed(null, key, _state, error);
    }
    Object? raw;
    if (_state.raw case final Map<dynamic, dynamic> map) {
      try {
        raw = map[key];
      } on Exception {
        raw = null;
      }
    }
    return UrdumeValue<R>._child(raw, key, _state);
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
    UrdumeValue<R>? firstPresent;
    UrdumeValue<R>? first;
    for (final String key in keys) {
      final UrdumeValue<R> candidate = get<R>(key);
      if (candidate._state.value != null) return candidate;
      first ??= candidate;
      if (candidate.raw != null) firstPresent ??= candidate;
    }
    return firstPresent ?? first!;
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
  /// A key that itself contains `.`, `[` or `]` can't be written in a path;
  /// use [get] for that step. A malformed path (`a..b`, `a[`, `a[x]`,
  /// `a[-1]`) is a programming error and throws an [ArgumentError].
  UrdumeValue<R> getPath<R>(String path) {
    final List<Object> steps = stepsOf(path);
    if (steps.isEmpty) return to<R>();
    UrdumeValue<dynamic> current = to<dynamic>();
    final int last = steps.length - 1;
    for (int i = 0; i < last; i++) {
      current = switch (steps[i]) {
        final int index => current.at(index),
        final step => current.get(step as String),
      };
    }
    return switch (steps[last]) {
      final int index => current.at<R>(index),
      final step => current.get<R>(step as String),
    };
  }

  /// The item at [index] inside this list, converted to [R].
  ///
  /// ```dart
  /// data.get('users').at(0).get<String>('name').orNull;
  /// ```
  ///
  /// Missing when this value is not a `List` or [index] is out of range
  /// (negative indexes are out of range too).
  UrdumeValue<R> at<R>(int index) {
    if (_state.error case final UrdumeException error) {
      return UrdumeValue<R>._failed(null, index, _state, error);
    }
    final Object? raw = switch (_state.raw) {
      final List<dynamic> list when index >= 0 && index < list.length =>
        list[index],
      _ => null,
    };
    return UrdumeValue<R>._child(raw, index, _state);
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
  UrdumeValue<R> to<R>() {
    if (_state.error case final UrdumeException error) {
      return UrdumeValue<R>._failed(
        _state.raw,
        _state.key,
        _state.parent,
        error,
      );
    }
    return UrdumeValue<R>._child(_state.raw, _state.key, _state.parent);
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
    return _invalid<R>('could not be parsed into $R');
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
    for (int i = 0; i < raw.length; i++) {
      final E? item = _element<E>(UrdumeOperation.items, raw[i], i, read);
      if (item != null) result.add(item);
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
    for (final MapEntry<dynamic, dynamic> entry in raw.entries) {
      final Object? key = entry.key;
      if (key is! String) continue;
      final V? value = _element<V>(
        UrdumeOperation.entries,
        entry.value,
        key,
        read,
      );
      if (value != null) result[key] = value;
    }
    return UrdumeValue<Map<String, V>>._((
      raw: raw,
      value: result,
      key: _state.key,
      parent: _state.parent,
      error: null,
    ));
  }

  // ── Internals ───────────────────────────────────────────────────────────

  /// Whether a terminal should treat this value as a failure: present but
  /// not converted, or coming from a failed source.
  bool get _isInvalid =>
      _state.value == null && (_state.error != null || _state.raw != null);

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
      key: _state.key,
      raw: _state.raw,
      type: T,
      error: error(),
      fallback: fallback,
    ),
  );

  /// Reads one element for [items] or [entries], reporting it when skipped.
  ///
  /// The element's path is only built when it is reported.
  E? _element<E>(
    UrdumeOperation operation,
    Object? raw,
    Object key,
    E? Function(UrdumeValue<dynamic> element)? read,
  ) {
    final bool observed = Urdume.onFailure != null;
    if (read == null) {
      final E? value = convert<E>(raw);
      if (value == null && observed) {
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
      }
      return value;
    }
    final UrdumeValue<dynamic> element = UrdumeValue<dynamic>._child(
      raw,
      key,
      _state,
    );
    if (!observed) {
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
      error = UrdumeException(element.path, 'skipped, the reader threw $e');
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
    return _invalid<R>(
      'expected $shape, got ${raw.runtimeType} `${preview(raw)}`',
    );
  }

  UrdumeException _failure() {
    final Object? raw = _state.raw;
    if (raw == null) {
      return UrdumeException(path, 'is missing or null, expected $T');
    }
    final UrdumeException nested = explain<T>(raw);
    return UrdumeException(joinPath(path, nested.path), nested.message);
  }
}
