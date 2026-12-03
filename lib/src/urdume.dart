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
/// It also holds [onFailure], an observer for reads that fail, and
/// [redactValues], which keeps JSON values out of error messages.
abstract final class Urdume {
  /// Whether error messages hide the JSON values they would show.
  ///
  /// Error messages quote the value that failed (``got String `jane@x.com` ``)
  /// and list the keys around a missing one. That is great while developing,
  /// but messages end up in logs and crash reporters, and API responses carry
  /// personal data. With `redactValues` on, messages keep the path, the types
  /// and the counts, and drop the values and the keys:
  ///
  /// ```text
  /// UrdumeException at user.email: expected int, got String `jane@x.com`
  /// UrdumeException at user.email: expected int, got String (value hidden)
  /// ```
  ///
  /// Turn it on for release builds, in code:
  ///
  /// ```dart
  /// Urdume.redactValues = kReleaseMode;
  /// ```
  ///
  /// or at build time, so it holds from the first read and in every isolate:
  ///
  /// ```bash
  /// flutter build apk --dart-define=urdume.redactValues=true
  /// ```
  ///
  /// An invalid JSON string (`.decode`) then reports only `invalid JSON` and
  /// the offset: the platform's own reason is left out, because on the web it
  /// quotes the source.
  ///
  /// It only changes the text of messages. [UrdumeFailure.raw] still carries
  /// the raw value to your [onFailure] listener, which decides what to log.
  /// [reset] restores the build-time default (`false` unless defined).
  static bool redactValues = _redactByDefault;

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
    _lastType = null;
    _registry
      ..remove(T)
      ..remove(_typeOf<T?>())
      ..remove(_typeOf<List<T>>())
      ..remove(_typeOf<List<T>?>());
    return removed;
  }

  /// Restores the registry to the built-in converters, removing every custom
  /// registration and override, clears [onFailure] and restores
  /// [redactValues] to its build-time default.
  ///
  /// Useful in `tearDown` to keep tests isolated.
  static void reset() {
    _lastType = null;
    _registry
      ..clear()
      ..addAll(_builtIns());
    onFailure = null;
    redactValues = _redactByDefault;
  }
}

/// `--dart-define=urdume.redactValues=true` turns [Urdume.redactValues] on by
/// default.
const bool _redactByDefault = bool.fromEnvironment('urdume.redactValues');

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
  _lastType = null;
  registry[T] = single;
  registry[_typeOf<T?>()] = single;
  registry[_typeOf<List<T>>()] = list;
  registry[_typeOf<List<T>?>()] = list;
}

/// Converts [raw] into [T], or returns `null` when it can't.
///
/// A value that already is a [T] is returned as is (except non-finite
/// doubles for types with a converter, such as `double` and `num`).
///
/// One call per read. The loops that convert many values in a row use
/// [convertHere] instead.
@pragma('vm:never-inline')
T? convert<T>(Object? raw) {
  if (raw == null) return null;
  if (raw case final T value) {
    // Checked only for doubles, so the common case costs no registry lookup.
    if (raw is! double || raw.isFinite || _entryOf(T) == null) return value;
    return null;
  }
  final _Entry? entry = _entryOf(T);
  if (entry == null || (raw is double && !raw.isFinite)) return null;
  // Inlined `quietly`: no closures on the conversion path.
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

/// [convert] for loops, inlined where it is called: a value that already has
/// the right type costs a type check, with no call and no lookup. Anything
/// else goes to [convert].
@pragma('vm:prefer-inline')
T? convertHere<T>(Object? raw) {
  if (raw == null) return null;
  if (raw case final T value) {
    if (raw is! double || raw.isFinite) return value;
  }
  return convert<T>(raw);
}

/// The last type looked up in the registry, and its entry: converting many
/// values of one type in a row (a list, the fields of a model) skips the map
/// lookup. Cleared whenever the registry changes.
Type? _lastType;
_Entry? _lastEntry;

/// The registry entry for [type], or `null` when it has no converter.
@pragma('vm:prefer-inline')
_Entry? _entryOf(Type type) {
  if (identical(type, _lastType)) return _lastEntry;
  return _lookUp(type);
}

@pragma('vm:never-inline')
_Entry? _lookUp(Type type) {
  final _Entry? entry = _registry[type];
  _lastType = type;
  return _lastEntry = entry;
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
    return UrdumeException('', '${mismatch<T>(raw)}, threw ${thrown(e)}');
  }
  return UrdumeException('', mismatch<T>(raw));
}

/// `expected T, got X `raw``, plus a hint when it helps.
String mismatch<T>(Object raw) {
  final String type = nameOf(T);
  final String base = 'expected $type, got ${shown(raw)}';
  if (raw is double && !raw.isFinite) return '$base (not a finite number)';
  if (raw is! T && !Urdume.canConvert<T>()) {
    return '$base (no converter registered for $type; see Urdume.register)';
  }
  return base;
}

/// Joins a parent path and a child path relative to it.
String joinPath(String parent, String child) {
  if (child.isEmpty) return parent;
  if (parent.isEmpty) return child;
  return child.startsWith('[') ? '$parent$child' : '$parent.$child';
}

/// A path split into its steps: `String` keys and `int` indexes.
final class Route {
  const Route(this.steps);

  final List<Object> steps;
}

/// The last paths read with `getPath`, already turned into routes.
///
/// Paths are usually string literals, so a few entries cover a whole app.
/// It is cleared when full, which bounds the memory to [_maxCached] small
/// lists even when paths are built at runtime.
final Map<String, Object> _routes = <String, Object>{};
const int _maxCached = 64;

/// The last path given to [routeOf] and its route: reading the same literal
/// path in a loop skips even the map lookup.
String _lastPath = '';
Object? _lastRoute;

/// Where [path] leads, remembered for the next read of the same path:
///
/// * `null` for the empty path, which is the value itself;
/// * a `String` for a path that is a single key, read like `get(key)`;
/// * a [Route] for any other path.
///
/// Throws an [ArgumentError] for a malformed path, like [parsePath].
Object? routeOf(String path) {
  if (identical(path, _lastPath)) return _lastRoute;
  Object? route = _routes[path];
  if (route == null && path.isNotEmpty) {
    final List<Object> steps = parsePath(path);
    final Object first = steps[0];
    route = steps.length == 1 && first is String ? first : Route(steps);
    if (_routes.length >= _maxCached) _routes.clear();
    _routes[path] = route;
  }
  _lastPath = path;
  return _lastRoute = route;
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

/// The names of the types already shown in an error message.
///
/// Building the name of a type is slow, hundreds of nanoseconds, and the
/// same few types fail over and over. Cleared when full, like [_routes].
final Map<Type, String> _typeNames = <Type, String>{};

/// The name of [type], as `'$type'` gives it.
String nameOf(Type type) {
  final String? known = _typeNames[type];
  if (known != null) return known;
  if (_typeNames.length >= _maxCached) _typeNames.clear();
  return _typeNames[type] = type.toString();
}

const int _maxPreview = 60;

/// [text], shortened so error messages stay readable.
String _shorten(String text) => text.length <= _maxPreview
    ? text
    : '${text.substring(0, _maxPreview - 1)}…';

/// [raw] for an error message: its type and a preview of its value, or only
/// its type when [Urdume.redactValues] is on.
String shown(Object raw) => Urdume.redactValues
    ? '${nameOf(raw.runtimeType)} (value hidden)'
    : '${nameOf(raw.runtimeType)} `${_shorten(raw.toString())}`';

/// An exception thrown by user code, for an error message. Its text may quote
/// data, so only its type is shown when [Urdume.redactValues] is on.
String thrown(Object error) =>
    Urdume.redactValues ? nameOf(error.runtimeType) : '$error';

/// The keys of a non-empty [map] for an error message: `"a", "b"`, or only
/// how many there are when [Urdume.redactValues] is on.
String keysOf(Map<dynamic, dynamic> map) {
  final int count = map.length;
  if (Urdume.redactValues) return count == 1 ? '1 key' : '$count keys';
  // Stops as soon as the preview is full, however many keys there are.
  final StringBuffer keys = StringBuffer();
  for (final Object? key in map.keys) {
    if (keys.isNotEmpty) keys.write(', ');
    keys.write(key is String ? '"$key"' : key);
    if (keys.length > _maxPreview) break;
  }
  return _shorten(keys.toString());
}

/// What kind of JSON value [raw] is, in words: `a JSON object`, `a string`...
String kindOf(Object raw) => switch (raw) {
  Map<dynamic, dynamic>() => 'a JSON object',
  List<dynamic>() => 'a JSON array',
  String() => 'a string',
  num() => 'a number',
  bool() => 'a boolean',
  _ => 'a ${nameOf(raw.runtimeType)}',
};

/// All-or-nothing list: `null` if any item can't be converted.
List<E>? _strictList<E>(Object raw) {
  final List<E> items = <E>[];
  // Lists (what `jsonDecode` produces) are read by index, without an
  // iterator.
  if (raw is List<Object?>) {
    for (int i = 0; i < raw.length; i++) {
      final E? value = convertHere<E>(raw[i]);
      if (value == null) return null;
      items.add(value);
    }
    return items;
  }
  if (raw is! Iterable<Object?>) return null;
  for (final Object? item in raw) {
    final E? value = convertHere<E>(item);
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
        return UrdumeException(at, 'is null, expected ${nameOf(E)}');
      }
      final UrdumeException nested = explain<E>(item);
      return UrdumeException(
        joinPath(at, nested.path),
        nested.message,
        hint: nested.hint,
      );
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

const int _dash = 0x2D; // -
const int _plus = 0x2B; // +
const int _colon = 0x3A; // :
const int _comma = 0x2C; // ,
const int _space = 0x20;

/// ISO 8601 first (the common case), then the HTTP and e-mail formats.
///
/// Both have a fast reader for their usual shape ([_isoDate], [_fixDate]),
/// which skips the regular expressions [DateTime.tryParse] and [_httpDate]
/// are built on. Whatever the fast readers do not recognize takes the same
/// route as before, so the result is the same for every string.
DateTime? _dateTime(String s) {
  if (s.isEmpty) return null;
  // ISO 8601 starts with a digit or a sign; a name (weekday, month) cannot
  // be ISO, so it goes straight to the HTTP formats.
  final int first = s.codeUnitAt(0);
  if (first ^ 0x30 > 9 && first != _plus && first != _dash) {
    return _fixDate(s) ?? _httpDate(s);
  }
  return _isoDate(s) ?? DateTime.tryParse(s) ?? _httpDate(s);
}

/// The two digits at [i] and `i + 1` of [s] as a number, or `-1`.
@pragma('vm:prefer-inline')
int _twoDigits(String s, int i) {
  final int tens = s.codeUnitAt(i) ^ 0x30;
  final int ones = s.codeUnitAt(i + 1) ^ 0x30;
  return tens <= 9 && ones <= 9 ? tens * 10 + ones : -1;
}

/// Reads the usual shapes of ISO 8601 without a regular expression:
///
/// ```text
/// 2026-11-27
/// 2026-11-27T10:00:00          (or a space instead of T)
/// 2026-11-27T10:00:00.123456   (any number of digits; "," works too)
/// ...followed by Z, +02:00, +0200 or +02
/// ```
///
/// Returns exactly what [DateTime.tryParse] returns for these strings, and
/// `null` for anything else (other valid shapes included), which the caller
/// then hands to [DateTime.tryParse].
DateTime? _isoDate(String s) {
  final int length = s.length;
  if (length < 10 || s.codeUnitAt(4) != _dash || s.codeUnitAt(7) != _dash) {
    return null;
  }
  final int century = _twoDigits(s, 0);
  final int yearOfCentury = _twoDigits(s, 2);
  final int month = _twoDigits(s, 5);
  final int day = _twoDigits(s, 8);
  if (century < 0 || yearOfCentury < 0 || month < 0 || day < 0) return null;
  final int year = century * 100 + yearOfCentury;
  if (length == 10) return DateTime(year, month, day);

  final int separator = s.codeUnitAt(10);
  if (length < 19 ||
      (separator != 0x54 /* T */ && separator != _space) ||
      s.codeUnitAt(13) != _colon ||
      s.codeUnitAt(16) != _colon) {
    return null;
  }
  final int hour = _twoDigits(s, 11);
  int minute = _twoDigits(s, 14);
  final int second = _twoDigits(s, 17);
  if (hour < 0 || minute < 0 || second < 0) return null;

  // Fraction of a second: the first six digits are the microseconds, the
  // rest is beyond DateTime's precision.
  int i = 19;
  int micros = 0;
  if (i < length) {
    final int mark = s.codeUnitAt(i);
    if (mark == _dot || mark == _comma) {
      final int start = ++i;
      int scale = 100000;
      while (i < length) {
        final int digit = s.codeUnitAt(i) ^ 0x30;
        if (digit > 9) break;
        micros += digit * scale;
        scale ~/= 10;
        i++;
      }
      if (i == start) return null;
    }
  }
  final int millisecond = micros ~/ 1000;
  final int microsecond = micros % 1000;
  if (i == length) {
    return DateTime(
      year,
      month,
      day,
      hour,
      minute,
      second,
      millisecond,
      microsecond,
    );
  }

  // Time zone: Z, or an offset, which moves the minutes like
  // [DateTime.parse] does. One space may come before it.
  if (s.codeUnitAt(i) == _space && i + 1 < length) i++;
  final int zone = s.codeUnitAt(i);
  if (zone == 0x5A /* Z */ || zone == 0x7A /* z */ ) {
    if (i + 1 != length) return null;
  } else if (zone == _plus || zone == _dash) {
    if (i + 3 > length) return null;
    final int zoneHours = _twoDigits(s, i + 1);
    if (zoneHours < 0) return null;
    i += 3;
    int zoneMinutes = 0;
    if (i < length) {
      if (s.codeUnitAt(i) == _colon) i++;
      if (i + 2 != length) return null;
      zoneMinutes = _twoDigits(s, i);
      if (zoneMinutes < 0) return null;
    }
    final int offset = zoneHours * 60 + zoneMinutes;
    minute += zone == _dash ? offset : -offset;
  } else {
    return null;
  }
  return DateTime.utc(
    year,
    month,
    day,
    hour,
    minute,
    second,
    millisecond,
    microsecond,
  );
}

/// Reads the one format HTTP servers must send (RFC 9110 "IMF-fixdate"),
/// without a regular expression:
///
/// ```text
/// Sun, 06 Nov 1994 08:49:37 GMT
/// ```
///
/// Returns `null` for anything else, which the caller hands to [_httpDate].
DateTime? _fixDate(String s) {
  if (s.length != 29 ||
      s.codeUnitAt(3) != _comma ||
      s.codeUnitAt(4) != _space ||
      s.codeUnitAt(7) != _space ||
      s.codeUnitAt(11) != _space ||
      s.codeUnitAt(16) != _space ||
      s.codeUnitAt(19) != _colon ||
      s.codeUnitAt(22) != _colon ||
      !s.endsWith(' GMT')) {
    return null;
  }
  // The weekday is not checked against the date, only that it is a name.
  for (int i = 0; i < 3; i++) {
    final int letter = s.codeUnitAt(i) | 0x20;
    if (letter < 0x61 || letter > 0x7A) return null;
  }
  final int day = _twoDigits(s, 5);
  final int century = _twoDigits(s, 12);
  final int yearOfCentury = _twoDigits(s, 14);
  final int hour = _twoDigits(s, 17);
  final int minute = _twoDigits(s, 20);
  final int second = _twoDigits(s, 23);
  if (day < 0 || century < 0 || yearOfCentury < 0) return null;
  if (hour < 0 || minute < 0 || second < 0) return null;
  // The month as its three letters in lower case, packed into one number.
  // Anything beyond `z` is not a letter, and would not fit in its byte.
  final int m1 = s.codeUnitAt(8) | 0x20;
  final int m2 = s.codeUnitAt(9) | 0x20;
  final int m3 = s.codeUnitAt(10) | 0x20;
  if (m1 > 0x7A || m2 > 0x7A || m3 > 0x7A) return null;
  final int month = switch (m1 << 16 | m2 << 8 | m3) {
    0x6A616E => 1, // jan
    0x666562 => 2, // feb
    0x6D6172 => 3, // mar
    0x617072 => 4, // apr
    0x6D6179 => 5, // may
    0x6A756E => 6, // jun
    0x6A756C => 7, // jul
    0x617567 => 8, // aug
    0x736570 => 9, // sep
    0x6F6374 => 10, // oct
    0x6E6F76 => 11, // nov
    0x646563 => 12, // dec
    _ => 0,
  };
  if (month == 0 || hour > 23 || minute > 59 || second > 59) return null;
  final DateTime time = DateTime.utc(
    century * 100 + yearOfCentury,
    month,
    day,
    hour,
    minute,
    second,
  );
  return time.day == day ? time : null;
}

/// RFC 1123 / RFC 2822 (`Wed, 21 Oct 2015 07:28:00 GMT`, the HTTP `Date`
/// header, RSS `pubDate`, e-mail `Date`) and RFC 850
/// (`Wednesday, 21-Oct-15 07:28:00 GMT`). The weekday and the seconds are
/// optional; without a zone the time is UTC.
final RegExp _rfc1123 = RegExp(
  r'^(?:[A-Za-z]{3,9},\s*)?(\d{1,2})[ -]([A-Za-z]{3})[ -](\d{4}|\d{2})'
  r'\s+(\d{2}):(\d{2})(?::(\d{2}))?(?:\s*(GMT|UTC|UT|Z|[+-]\d{4}))?$',
);

/// ANSI C `asctime()`: `Sun Nov  6 08:49:37 1994`, always UTC.
final RegExp _asctime = RegExp(
  r'^[A-Za-z]{3} ([A-Za-z]{3}) +(\d{1,2}) (\d{2}):(\d{2}):(\d{2}) (\d{4})$',
);

const List<String> _months = <String>[
  'jan', 'feb', 'mar', 'apr', 'may', 'jun', //
  'jul', 'aug', 'sep', 'oct', 'nov', 'dec',
];

DateTime? _httpDate(String s) {
  if (_rfc1123.firstMatch(s) case final RegExpMatch m) {
    final String digits = m[3]!;
    int year = int.parse(digits);
    // RFC 2822: two-digit years 00-49 are 20xx, 50-99 are 19xx.
    if (digits.length == 2) year += year < 50 ? 2000 : 1900;
    return _utc(year, m[2]!, m[1]!, m[4]!, m[5]!, m[6], m[7]);
  }
  if (_asctime.firstMatch(s) case final RegExpMatch m) {
    return _utc(int.parse(m[6]!), m[1]!, m[2]!, m[3]!, m[4]!, m[5], null);
  }
  return null;
}

/// The UTC instant of a matched date, or `null` when a field is out of range
/// (`31 Feb`, `25:00`, an unknown month or offset).
DateTime? _utc(
  int year,
  String monthName,
  String dayText,
  String hourText,
  String minuteText,
  String? secondText,
  String? zone,
) {
  final int month = _months.indexOf(monthName.toLowerCase()) + 1;
  final int day = int.parse(dayText);
  final int hour = int.parse(hourText);
  final int minute = int.parse(minuteText);
  final int second = secondText == null ? 0 : int.parse(secondText);
  if (month == 0 || hour > 23 || minute > 59 || second > 59) return null;
  final DateTime time = DateTime.utc(year, month, day, hour, minute, second);
  if (time.day != day) return null;
  // A numeric zone like +0200 means local time is 2 hours ahead of UTC.
  if (zone == null || zone.length < 5) return time;
  final int zoneHours = int.parse(zone.substring(1, 3));
  final int zoneMinutes = int.parse(zone.substring(3));
  if (zoneHours > 23 || zoneMinutes > 59) return null;
  final Duration offset = Duration(hours: zoneHours, minutes: zoneMinutes);
  return zone.startsWith('-') ? time.add(offset) : time.subtract(offset);
}

/// [num.tryParse], which tries an `int` first and then a `double`. No `int`
/// has a decimal point, so with one the first try is skipped.
num? _num(String s) => s.contains('.') ? double.tryParse(s) : num.tryParse(s);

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
      final String s => switch (_num(s.trim())) {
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
      final String s => _dateTime(s.trim()),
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
