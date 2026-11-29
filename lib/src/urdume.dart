import 'urdume_exception.dart';
import 'urdume_failure.dart';

/// Turns a non-null raw JSON value into the target type, or returns `null`.
typedef _Converter = Object? Function(Object raw);

/// Explains why a raw value did not convert, as an [UrdumeException] whose
/// path is relative to that value. Returns `null` when there is nothing more
/// specific to say than "expected T, got X".
typedef _Explainer = UrdumeException? Function(Object raw);

/// How to read one type: its converter and, for lists, how to explain a
/// failure.
typedef _Entry = ({_Converter convert, _Explainer? explain});

final Map<Type, _Entry> _registry = _builtIns();

Type _typeOf<X>() => X;

/// Global configuration: teaches `get<T>` how to build your own types.
///
/// The registry is shared by the whole isolate. Register once, at app start,
/// before reading any JSON:
///
/// ```dart
/// void main() {
///   Urdume.registerModel(User.fromJson);
///   Urdume.registerEnum(Role.values);
///   runApp(const App());
/// }
/// ```
///
/// Every registration of `T` also covers `T?`, `List<T>` and `List<T>?`.
///
/// It also holds [onFailure], an observer for reads that fail.
abstract final class Urdume {
  /// Called for every read that fails, with everything known about it.
  ///
  /// Fallbacks like `orNull` and `items` keep your app running when data is
  /// wrong, but they also hide the problem. Set a listener to log or monitor
  /// those reads:
  ///
  /// ```dart
  /// Urdume.onFailure = (failure) => log(failure.toString());
  /// ```
  ///
  /// It is called when:
  ///
  /// * any terminal (`orNull`, `or`, `orElse`, `optional`, `required`)
  ///   reads a value that is present but invalid, or that comes from a
  ///   failed source (invalid JSON, a failed `parse` or `where`);
  /// * `required` reads a missing value;
  /// * `items` or `entries` skip an element.
  ///
  /// Missing values read with `orNull`, `or`, `orElse` or `optional` are not
  /// failures and are not reported. Each terminal call reports once, so
  /// reading the same value twice reports twice.
  ///
  /// The listener only observes: it cannot change the result. Reads made
  /// inside the listener are not reported again. An exception thrown by the
  /// listener propagates to the code doing the read.
  ///
  /// When `null` (the default), failures cost nothing extra. [reset] clears
  /// it.
  static void Function(UrdumeFailure failure)? onFailure;

  /// Teaches `get<T>` how to build a [T] from a raw JSON value.
  ///
  /// [convert] receives the raw value (never `null`) and returns a [T], or
  /// `null` when it can't. If it throws an [Exception], the read is treated
  /// as invalid; programming [Error]s propagate.
  ///
  /// ```dart
  /// Urdume.register<Money>((raw) => raw is int ? Money(raw) : null);
  /// data.get<Money>('price').orNull;
  /// ```
  ///
  /// [T] must be non-nullable (register `Money`, not `Money?`), otherwise an
  /// [ArgumentError] is thrown.
  ///
  /// Throws a [StateError] if [T] already has a converter, unless [replace]
  /// is `true`. This also catches extension types: at runtime they *are*
  /// their representation type, so registering `extension type Cents(int _)`
  /// would silently replace the converter for `int`. Read those with
  /// `get<int>(key).parse(Cents.new)` instead.
  static void register<T>(
    T? Function(Object raw) convert, {
    bool replace = false,
  }) => _put<T>(convert, replace: replace);

  /// Teaches `get<T>` to build [T] with a `fromJson` factory.
  ///
  /// The raw value must be a JSON object (a `Map` with `String` keys);
  /// anything else is invalid.
  ///
  /// ```dart
  /// Urdume.registerModel(User.fromJson);
  /// data.get<User>('owner').orNull;
  /// data.get<List<User>>('members').or(const []);
  /// ```
  ///
  /// If `fromJson` itself uses `required` and throws an [UrdumeException],
  /// the error reported by the outer `required` points at the nested field
  /// (e.g. `owner.name`) instead of just saying the model was invalid.
  ///
  /// Same [replace] and non-nullable rules as [register].
  static void registerModel<T>(
    T Function(Map<String, dynamic> json) fromJson, {
    bool replace = false,
  }) => _put<T>(
    replace: replace,
    (raw) => switch (raw) {
      final Map<String, dynamic> map => fromJson(map),
      final Map<dynamic, dynamic> map => switch (_toStringDynamicMap(map)) {
        final Map<String, dynamic> stringMap => fromJson(stringMap),
        null => null,
      },
      _ => null,
    },
  );

  /// Teaches `get<E>` to read an enum from its `name`, or from a custom key
  /// produced by [by].
  ///
  /// Only `String` raw values match. Set [caseSensitive] to `false` to match
  /// regardless of letter case (e.g. `"ADMIN"` matching `Role.admin`).
  ///
  /// ```dart
  /// Urdume.registerEnum(Role.values);                      // "admin"
  /// Urdume.registerEnum(Role.values, caseSensitive: false); // "ADMIN"
  /// Urdume.registerEnum(Priority.values, by: (p) => p.code); // "P1"
  /// ```
  ///
  /// Throws an [ArgumentError] if two values map to the same key (for
  /// example `a` and `A` with `caseSensitive: false`). Same [replace] rule as
  /// [register].
  static void registerEnum<E extends Enum>(
    List<E> values, {
    String Function(E value)? by,
    bool caseSensitive = true,
    bool replace = false,
  }) {
    String normalize(String s) => caseSensitive ? s : s.toLowerCase();
    final Map<String, E> lookup = <String, E>{};
    for (final E value in values) {
      final String key = normalize(by != null ? by(value) : value.name);
      final E? clash = lookup[key];
      if (clash != null) {
        throw ArgumentError.value(
          values,
          'values',
          '`$clash` and `$value` both match "$key"',
        );
      }
      lookup[key] = value;
    }
    _put<E>(
      (raw) => raw is String ? lookup[normalize(raw)] : null,
      replace: replace,
    );
  }

  /// Whether `get<T>` has a converter for [T], built-in or registered.
  ///
  /// Values that already are a [T] are always accepted, even when this
  /// returns `false`.
  static bool canConvert<T>() => _registry.containsKey(T);

  /// Removes the converter registered for [T] (along with `T?`, `List<T>`
  /// and `List<T>?`).
  ///
  /// Works for built-in types too; use [reset] to bring them back.
  /// Returns `true` if a converter for [T] was present and removed.
  static bool unregister<T>() {
    final bool removed = _registry.containsKey(T);
    _registry
      ..remove(T)
      ..remove(_typeOf<T?>())
      ..remove(_typeOf<List<T>>())
      ..remove(_typeOf<List<T>?>());
    return removed;
  }

  /// Restores the registry to the built-in converters, removing every custom
  /// registration and override, and clears [onFailure].
  ///
  /// Useful in `tearDown` to keep tests isolated.
  static void reset() {
    _registry
      ..clear()
      ..addAll(_builtIns());
    onFailure = null;
  }
}

void _put<T>(_Converter convert, {required bool replace}) {
  if (null is T) {
    throw ArgumentError(
      'Urdume.register: `$T` is nullable; register the non-nullable type. '
      '`T?`, `List<T>` and `List<T>?` are covered automatically.',
    );
  }
  if (!replace && _registry.containsKey(T)) {
    throw StateError(
      'Urdume.register: a converter for `$T` already exists. '
      'If you are registering an extension type, it is `$T` at runtime and '
      'would replace that converter; use `.parse(...)` for it instead. '
      'To replace it on purpose, pass `replace: true`.',
    );
  }
  _install<T>(_registry, convert);
}

/// Registers [convert] for `T` and `T?`, and all-or-nothing lists of `T`.
void _install<T>(Map<Type, _Entry> registry, _Converter convert) {
  final _Entry single = (convert: convert, explain: null);
  final _Entry list = (convert: _strictList<T>, explain: _explainList<T>);
  registry[T] = single;
  registry[_typeOf<T?>()] = single;
  registry[_typeOf<List<T>>()] = list;
  registry[_typeOf<List<T>?>()] = list;
}

/// Converts [raw] into [T], or returns `null` when it can't.
///
/// A value that already is a [T] is returned as is (except non-finite
/// doubles for types with a converter, such as `double` and `num`).
T? convert<T>(Object? raw) {
  if (raw == null) return null;
  if (raw case final T value) {
    // Checked only for doubles, so the common case costs no registry lookup.
    if (raw is! double || raw.isFinite || !_registry.containsKey(T)) {
      return value;
    }
    return null;
  }
  final _Entry? entry = _registry[T];
  if (entry == null || (raw is double && !raw.isFinite)) return null;
  // Inlined `quietly` + `attempt`: no closures on the conversion path.
  final Object? converted;
  _quiet++;
  try {
    converted = entry.convert(raw);
  } on Exception {
    return null;
  } finally {
    _quiet--;
  }
  return converted is T ? converted : null;
}

/// How many [quietly] blocks are running.
int _quiet = 0;

/// Runs [body] without reporting to [Urdume.onFailure].
///
/// Used around converters, explanations, readers and the listener itself:
/// failures inside them are internal steps of an outer read, which reports
/// them once, with the full path.
R quietly<R>(R Function() body) {
  _quiet++;
  try {
    return body();
  } finally {
    _quiet--;
  }
}

/// Sends the failure built by [failure] to [Urdume.onFailure], unless there
/// is no listener or a [quietly] block is running.
void notify(UrdumeFailure Function() failure) {
  final void Function(UrdumeFailure failure)? listener = Urdume.onFailure;
  if (listener == null || _quiet > 0) return;
  quietly(() => listener(failure()));
}

/// Why [raw] (not `null`) did not convert into [T], with a path relative to
/// [raw]. Only called after a conversion failed, so the happy path never pays
/// for it.
UrdumeException explain<T>(Object raw) => Urdume.onFailure == null
    ? _explain<T>(raw)
    : quietly(() => _explain<T>(raw));

UrdumeException _explain<T>(Object raw) {
  final _Entry? entry = _registry[T];
  if (entry == null || (raw is double && !raw.isFinite)) {
    return UrdumeException('', mismatch<T>(raw));
  }
  if (entry.explain case final _Explainer explainer) {
    return explainer(raw) ?? UrdumeException('', mismatch<T>(raw));
  }
  try {
    entry.convert(raw);
  } on UrdumeException catch (nested) {
    return nested;
  } on Exception catch (e) {
    return UrdumeException('', '${mismatch<T>(raw)}, threw $e');
  }
  return UrdumeException('', mismatch<T>(raw));
}

/// `expected T, got X `raw``, plus a hint when it helps.
String mismatch<T>(Object raw) {
  final String base = 'expected $T, got ${raw.runtimeType} `${preview(raw)}`';
  if (raw is double && !raw.isFinite) return '$base (not a finite number)';
  if (raw is! T && !Urdume.canConvert<T>()) {
    return '$base (no converter registered for $T; see Urdume.register)';
  }
  return base;
}

/// Joins a parent path and a child path relative to it.
String joinPath(String parent, String child) {
  if (child.isEmpty) return parent;
  if (parent.isEmpty) return child;
  return child.startsWith('[') ? '$parent$child' : '$parent.$child';
}

/// The last paths read with `getPath`, already split into steps.
///
/// Paths are usually string literals, so a few entries cover a whole app.
/// It is cleared when full, which bounds the memory to [_maxCachedPaths]
/// small lists even when paths are built at runtime.
final Map<String, List<Object>> _steps = <String, List<Object>>{};
const int _maxCachedPaths = 64;

/// [parsePath], remembering the result for the next read of the same path.
List<Object> stepsOf(String path) {
  if (_steps[path] case final List<Object> steps) return steps;
  final List<Object> steps = parsePath(path);
  if (_steps.length >= _maxCachedPaths) _steps.clear();
  return _steps[path] = steps;
}

const int _dot = 0x2E; // .
const int _open = 0x5B; // [
const int _close = 0x5D; // ]

/// Splits a path like `owner.address.city` or `members[1].name` into its
/// steps: `String` keys and `int` indexes.
///
/// Throws an [ArgumentError] for a malformed path: an empty key (`a..b`,
/// `.a`, `a.`), an unclosed or misplaced bracket, or an index that is not a
/// plain non-negative integer (`[x]`, `[-1]`, `[01]`).
List<Object> parsePath(String path) {
  Never bad(String reason) =>
      throw ArgumentError.value(path, 'path', 'invalid path: $reason');

  final List<Object> steps = <Object>[];
  final int length = path.length;
  int i = 0;
  bool afterDot = false;
  while (i < length) {
    switch (path.codeUnitAt(i)) {
      case _open:
        if (afterDot) bad('expected a key after "." at $i');
        final int end = path.indexOf(']', i);
        if (end < 0) bad('unclosed "[" at $i');
        // A plain non-negative integer: digits only, no leading zero.
        int index = 0;
        bool valid = end > i + 1;
        for (int d = i + 1; valid && d < end; d++) {
          final int digit = path.codeUnitAt(d) - 0x30;
          final bool leadingZero = d == i + 1 && digit == 0 && end > i + 2;
          valid = digit >= 0 && digit <= 9 && !leadingZero;
          index = index * 10 + digit;
        }
        // Beyond 15 digits the sum above may overflow (on the web too).
        if (valid && end - i - 1 > 15) {
          final String digits = path.substring(i + 1, end);
          final int? parsed = int.tryParse(digits);
          valid = parsed != null && '$parsed' == digits;
          index = parsed ?? 0;
        }
        if (!valid) {
          bad('"[${path.substring(i + 1, end)}]" is not a list index');
        }
        steps.add(index);
        i = end + 1;
        if (i < length) {
          final int next = path.codeUnitAt(i);
          if (next != _dot && next != _open) bad('expected "." or "[" at $i');
        }
      case _dot:
        if (steps.isEmpty || afterDot || i == length - 1) {
          bad('empty key at $i');
        }
        afterDot = true;
        i++;
        continue;
      case _close:
        bad('unexpected "]" at $i');
      default:
        int end = i + 1;
        while (end < length) {
          final int c = path.codeUnitAt(end);
          if (c == _dot || c == _open || c == _close) break;
          end++;
        }
        steps.add(path.substring(i, end));
        i = end;
        if (i < length && path.codeUnitAt(i) == _close) {
          bad('unexpected "]" at $i');
        }
    }
    afterDot = false;
  }
  return steps;
}

const int _maxPreview = 60;

/// [raw] as text, shortened so error messages stay readable.
String preview(Object raw) {
  final String text = raw.toString();
  return text.length <= _maxPreview
      ? text
      : '${text.substring(0, _maxPreview - 1)}…';
}

/// All-or-nothing list: `null` if any item can't be converted.
List<E>? _strictList<E>(Object raw) {
  if (raw is! Iterable<Object?>) return null;
  final List<E> items = <E>[];
  for (final Object? item in raw) {
    final E? value = convert<E>(item);
    if (value == null) return null;
    items.add(value);
  }
  return items;
}

/// Points at the first item that broke [_strictList].
UrdumeException? _explainList<E>(Object raw) {
  if (raw is! Iterable<Object?>) return null;
  int index = 0;
  for (final Object? item in raw) {
    if (convert<E>(item) == null) {
      final String at = '[$index]';
      if (item == null) {
        return UrdumeException(at, 'is missing or null, expected $E');
      }
      final UrdumeException nested = explain<E>(item);
      return UrdumeException(joinPath(at, nested.path), nested.message);
    }
    index++;
  }
  return null;
}

Map<String, dynamic>? _toStringDynamicMap(Map<dynamic, dynamic> map) {
  final Map<String, dynamic> result = <String, dynamic>{};
  for (final MapEntry<dynamic, dynamic> entry in map.entries) {
    final Object? key = entry.key;
    if (key is! String) return null;
    result[key] = entry.value;
  }
  return result;
}

Map<String, Object?>? _toStringObjectMap(Map<dynamic, dynamic> map) {
  final Map<String, Object?> result = <String, Object?>{};
  for (final MapEntry<dynamic, dynamic> entry in map.entries) {
    final Object? key = entry.key;
    if (key is! String) return null;
    result[key] = entry.value;
  }
  return result;
}

/// Largest absolute epoch in milliseconds that [DateTime] accepts.
const int _maxEpochMilliseconds = 8640000000000000;

/// The built-in converters.
///
/// Raw non-finite doubles never reach them: [convert] rejects those first.
Map<Type, _Entry> _builtIns() {
  final Map<Type, _Entry> map = <Type, _Entry>{};
  void put<T>(_Converter convert) => _install<T>(map, convert);

  put<int>(
    (raw) => switch (raw) {
      final num n => n.toInt(),
      final String s => int.tryParse(s.trim()),
      _ => null,
    },
  );
  put<double>(
    (raw) => switch (raw) {
      final num n => n.toDouble(),
      final String s => switch (double.tryParse(s.trim())) {
        final double d when d.isFinite => d,
        _ => null,
      },
      _ => null,
    },
  );
  // Every num already is a num, so only strings reach this converter.
  put<num>(
    (raw) => switch (raw) {
      final String s => switch (num.tryParse(s.trim())) {
        final num n when n.isFinite => n,
        _ => null,
      },
      _ => null,
    },
  );
  put<bool>(
    (raw) => switch (raw) {
      final String s => switch (s.trim().toLowerCase()) {
        'true' => true,
        'false' => false,
        _ => null,
      },
      1 => true,
      0 => false,
      _ => null,
    },
  );
  put<String>((raw) => raw is num ? raw.toString() : null);
  put<DateTime>(
    (raw) => switch (raw) {
      final String s => DateTime.tryParse(s.trim()),
      // Epoch is an instant: read it as UTC, like an ISO string ending in Z.
      final int ms when ms.abs() <= _maxEpochMilliseconds =>
        DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true),
      _ => null,
    },
  );
  put<Uri>((raw) => raw is String ? Uri.tryParse(raw.trim()) : null);
  put<Map<String, dynamic>>(
    (raw) => raw is Map ? _toStringDynamicMap(raw) : null,
  );
  put<Map<String, Object?>>(
    (raw) => raw is Map ? _toStringObjectMap(raw) : null,
  );
  return map;
}
