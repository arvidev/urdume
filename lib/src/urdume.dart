import 'dart:async';

import 'redact_key.dart';
import 'urdume_exception.dart';
import 'urdume_failure.dart';
import 'urdume_value.dart';

/// Turns a non-null raw JSON value into the target type, or returns `null`.
typedef _Converter = Object? Function(Object raw);

final Map<Type, _Converter> _registry = _builtIns();

/// The names types have in messages, set when they are registered or built.
final Map<Type, String> _names = <Type, String>{};

Type _typeOf<X>() => X;

/// Global configuration.
///
/// Register your types once, at app start:
///
/// ```dart
/// Urdume.registerModel(User.fromJson);
/// Urdume.registerEnum(Role.values);
/// ```
///
/// Each registration of `T` also covers `T?` and any nesting of lists and
/// maps of it, such as `Map<String, List<T?>>`.
/// Also here: [onFailure], [redactValues] and [redactKeys].
abstract final class Urdume {
  /// Hides every JSON value in error messages. Paths, types and counts stay.
  ///
  /// ```dart
  /// Urdume.redactValues = kReleaseMode;
  /// ```
  ///
  /// ```text
  /// UrdumeException at user.email: expected int, got String (value hidden)
  /// ```
  ///
  /// Or at build time: `--dart-define=urdume.redactValues=true`.
  ///
  /// Only the text of messages changes: [UrdumeFailure.raw] still has the
  /// value. To hide only some keys, use [redactKeys].
  static bool redactValues = _redactByDefault;

  /// Hides the values of the keys these rules pick in error messages.
  ///
  /// ```dart
  /// Urdume.redactKeys = [
  ///   RedactKey('cpf'),
  ///   RedactKey.contains('email'),
  /// ];
  /// ```
  ///
  /// Or at build time, where `*` stands for any text:
  /// `--dart-define=urdume.redactKeys=cpf,*email*,card*,*token`.
  ///
  /// A rule covers every read made through a key it picks, at any depth, and
  /// the preview of an object or list that holds one. With any rule set,
  /// messages also leave out the text of thrown exceptions and the reason of
  /// an invalid JSON string.
  ///
  /// To hide every value, use [redactValues].
  static List<RedactKey> get redactKeys {
    _touched = true;
    return redactedKeys;
  }

  static set redactKeys(List<RedactKey> keys) {
    _touched = true;
    redactedKeys = keys;
  }

  /// Called for every read that fails.
  ///
  /// ```dart
  /// Urdume.onFailure = (failure) => log(failure.toString());
  /// ```
  ///
  /// Reported: an invalid value read by any terminal, a missing value read by
  /// `required`, and each element skipped by `items`, `entries` or `mapOf`.
  /// A missing value read with `orNull`, `or`, `orElse` or `optional` is not
  /// a failure.
  ///
  /// The listener only observes. If it throws, the exception reaches the code
  /// doing the read.
  static void Function(UrdumeFailure failure)? onFailure;

  /// Teaches `get<T>` how to build a [T] from a raw JSON value.
  ///
  /// ```dart
  /// Urdume.register<Money>((raw) => raw is int ? Money(raw) : null);
  /// ```
  ///
  /// [convert] returns `null` when it can't; an [Exception] or [TypeError]
  /// it throws counts the same. Messages call [T] by [name] when given.
  ///
  /// Throws an [ArgumentError] for a nullable [T], and a [StateError] when
  /// [T] already has a converter, unless [replace] is `true`. An extension
  /// type is its representation type at runtime: read it with
  /// `get<int>(key).parse(Cents.new)` instead of registering it.
  static void register<T>(
    T? Function(Object raw) convert, {
    String? name,
    bool replace = false,
  }) => _put<T>(convert, replace: replace, name: name);

  /// Teaches `get<T>` to build [T] from a JSON object with a `fromJson`.
  ///
  /// ```dart
  /// Urdume.registerModel(User.fromJson);
  /// data.get<User>('owner').orNull;
  /// data.get<List<User>>('members').or(const []);
  /// ```
  ///
  /// When `fromJson` throws an [UrdumeException], the error points at the
  /// field that broke, e.g. `owner.name`. Same rules as [register].
  static void registerModel<T>(
    T Function(Map<String, dynamic> json) fromJson, {
    String? name,
    bool replace = false,
  }) => _put<T>(
    replace: replace,
    name: name,
    (raw) => switch (raw) {
      final Map<String, dynamic> map => fromJson(map),
      final Map<dynamic, dynamic> map => switch (_toStringMap<dynamic>(map)) {
        final Map<String, dynamic> stringMap => fromJson(stringMap),
        null => null,
      },
      _ => null,
    },
  );

  /// Teaches `get<E>` to read an enum from its `name`, or from the key [by]
  /// gives: a `String`, or a number that a JSON number or numeric string
  /// matches.
  ///
  /// ```dart
  /// Urdume.registerEnum(Role.values);                        // "admin"
  /// Urdume.registerEnum(Role.values, caseSensitive: false);  // "ADMIN"
  /// Urdume.registerEnum(Priority.values, by: (p) => p.code); // "P1"
  /// Urdume.registerEnum(Status.values, by: (s) => s.id);     // 1
  /// ```
  ///
  /// Throws an [ArgumentError] when [by] gives something other than a
  /// `String` or a finite number, or when two values have the same key. Same
  /// [name] and [replace] rules as [register].
  static void registerEnum<E extends Enum>(
    List<E> values, {
    Object Function(E value)? by,
    bool caseSensitive = true,
    String? name,
    bool replace = false,
  }) {
    String normalize(String s) => caseSensitive ? s : s.toLowerCase();
    final Map<String, E> lookup = <String, E>{};
    final Map<Object, E> codes = <Object, E>{};
    for (final E value in values) {
      final Object code = by != null ? by(value) : value.name;
      if (code is! String && (code is! num || !code.isFinite)) {
        throw ArgumentError.value(
          code,
          'by',
          'the key of `$value` must be a String or a finite number',
        );
      }
      final Object key = code is String ? normalize(code) : code;
      final Map<Object, E> keys = key is String ? lookup : codes;
      final E? clash = keys[key];
      if (clash != null) {
        throw ArgumentError.value(
          values,
          'values',
          '`$clash` and `$value` both match "$key"',
        );
      }
      keys[key] = value;
    }
    final bool numeric = codes.isNotEmpty;
    _put<E>(
      (raw) => switch (raw) {
        final String s =>
          lookup[normalize(s)] ?? (numeric ? _code(codes, s) : null),
        final num n => codes[n],
        _ => null,
      },
      replace: replace,
      name: name,
    );
  }

  /// Whether `get<T>` has a converter for [T], built-in or registered.
  ///
  /// Values that already are a [T] are always accepted, even when this
  /// returns `false`.
  static bool canConvert<T>() => _find(T) != null;

  /// Removes the converter of [T], `T?` and their lists, built-in ones
  /// included. A list of [T] registered on its own stays, and a nested type
  /// that can be built from its parts is built again. Returns whether there
  /// was one.
  static bool unregister<T>() {
    final bool removed = _find(T) != null;
    _forgetDerived();
    if (_bases[nameOf(T)]?.type == T) _bases.remove(nameOf(T));
    for (final Type type in <Type>[
      T,
      _typeOf<T?>(),
      _typeOf<List<T>>(),
      _typeOf<List<T>?>(),
      _typeOf<List<T?>>(),
      _typeOf<List<T?>?>(),
    ]) {
      if (type != T && type != _typeOf<T?>() && _explicit.contains(type)) {
        continue;
      }
      _registry.remove(type);
      _names.remove(type);
      _explicit.remove(type);
    }
    return removed;
  }

  /// Puts everything back: only the built-in converters, no [onFailure],
  /// [redactValues] and [redactKeys] at their build-time defaults, and an
  /// empty context with [autoDisposeContext] on.
  static void reset() {
    _lastType = null;
    _forgetFailure();
    _bases.clear();
    _names.clear();
    _derived.clear();
    _unknown.clear();
    _explicit.clear();
    _registry
      ..clear()
      ..addAll(_builtIns());
    onFailure = null;
    redactValues = _redactByDefault;
    redactedKeys = _keysByDefault();
    _touched = false;
    _contexts.clear();
    autoDisposeContext = true;
  }

  // ── Context ─────────────────────────────────────────────────────────────

  /// Whether a value stored with `decodeInContext` or `storeInContext` is
  /// removed by itself once the code that stored it yields (an `await`, or
  /// the end of the current synchronous run).
  ///
  /// When `false`, values stay until [removeContext], [clearContext] or
  /// [reset]. The context is per isolate.
  static bool autoDisposeContext = true;

  /// The value stored in the context under the first key of [path], and the
  /// rest of [path] read from it like `getPath`, converted to [T].
  ///
  /// ```dart
  /// body.decodeInContext('order');
  /// Urdume.readContext<String>('order.currency').orNull;
  /// ```
  ///
  /// Its path starts with the context key. Never throws for an unknown key:
  /// the value is absent, and `required` says `no context named "order"`. A
  /// malformed path throws an [ArgumentError].
  static UrdumeValue<T> readContext<T>(String path) {
    final Object? route = routeOf(path);
    final Object? first = route is Route ? route.steps[0] : route;
    if (first is int) {
      throw ArgumentError.value(path, 'path', 'invalid path: no context key');
    }
    final String key = first as String? ?? '';
    final UrdumeValue<dynamic> stored =
        _contexts[key]?.value ??
        UrdumeValue<dynamic>(const NoContext()).get<dynamic>(key);
    if (route is! Route) return stored.to<T>();
    return followTail<T>(stored, route);
  }

  /// Removes the value stored under [key]. Returns whether there was one.
  static bool removeContext(String key) => _contexts.remove(key) != null;

  /// Removes every value stored in the context.
  static void clearContext() => _contexts.clear();
}

/// The root of an unknown context: reads from it are absent.
final class NoContext {
  /// The root of an unknown context.
  const NoContext();
}

/// A value stored in the context. Its identity tells a replaced value apart.
final class _Stored {
  _Stored(this.value);

  final UrdumeValue<dynamic> value;
}

final Map<String, _Stored> _contexts = <String, _Stored>{};

/// Throws when [key] cannot be stored: it contains `.`, `[` or `]`, which
/// [Urdume.readContext] would read as a path, or is taken and
/// [forceReplace] is `false`.
void checkContextKey(String key, bool forceReplace) {
  if (key.isNotEmpty && !isSingleKey(key)) {
    throw ArgumentError.value(
      key,
      'key',
      'a context key cannot contain ".", "[" or "]"',
    );
  }
  if (!forceReplace && _contexts.containsKey(key)) {
    throw StateError('context "$key" already exists; pass forceReplace: true');
  }
}

/// Stores [value] under [key], checked with [checkContextKey].
void putInContext(String key, UrdumeValue<dynamic> value) {
  final _Stored stored = _Stored(value);
  _contexts[key] = stored;
  if (Urdume.autoDisposeContext) {
    scheduleMicrotask(() {
      if (identical(_contexts[key], stored)) _contexts.remove(key);
    });
  }
}

/// `--dart-define=urdume.redactValues=true` turns [Urdume.redactValues] on by
/// default.
const bool _redactByDefault = bool.fromEnvironment('urdume.redactValues');

/// `--dart-define=urdume.redactKeys=email,cpf` fills [Urdume.redactKeys] by
/// default.
const String _keysDefine = String.fromEnvironment('urdume.redactKeys');

/// Known when compiling, so a build without the define carries no code to
/// read it.
const bool _keysDefined = _keysDefine != '';

/// The list behind [Urdume.redactKeys].
List<RedactKey> redactedKeys = _keysByDefault();

/// Whether one of [keys] picks [key], which is a JSON key when it is a
/// `String`.
bool picks(List<RedactKey> keys, Object? key) {
  if (key is! String) return false;
  for (int i = 0; i < keys.length; i++) {
    if (keys[i].matches(key)) return true;
  }
  return false;
}

/// Whether one of [keys] with `redactChildKeys` picks [key]: the keys
/// directly under it are then written `<redacted>` in paths.
bool picksChildKeys(List<RedactKey> keys, Object? key) {
  if (key is! String) return false;
  for (int i = 0; i < keys.length; i++) {
    final RedactKey rule = keys[i];
    if (rule.redactChildKeys && rule.matches(key)) return true;
  }
  return false;
}

/// How a key under one of `redactChildKeys` is written in paths.
const String redactedStep = '<redacted>';

/// Whether the app has read or set [Urdume.redactKeys]. From then on it may
/// change the set in place at any time.
bool _touched = false;

/// Whether [redactedKeys] may hold a rule. While `false`, an app pays one
/// check per error message and carries none of the code behind it.
@pragma('vm:prefer-inline')
bool get keyed => _keysDefined || _touched;

/// The rules of [_keysDefine]: a new list each time, so changing
/// [Urdume.redactKeys] in place never changes the default.
List<RedactKey> _keysByDefault() {
  final List<RedactKey> keys = <RedactKey>[];
  // Only a build with the define runs this. `test/redact_defines_test.dart`
  // checks it in a process of its own, which coverage does not follow.
  // coverage:ignore-start
  if (_keysDefined) {
    for (final String item in _keysDefine.split(',')) {
      final String rule = item.trim();
      final bool open = rule.length > 1 && rule.startsWith('*');
      final bool close = rule.length > 1 && rule.endsWith('*');
      final String text = rule.substring(
        open ? 1 : 0,
        rule.length - (close ? 1 : 0),
      );
      if (text.isEmpty) continue;
      keys.add(
        open && close
            ? RedactKey.contains(text)
            : open
            ? RedactKey.endsWith(text)
            : close
            ? RedactKey.startsWith(text)
            : RedactKey(text),
      );
    }
  }
  // coverage:ignore-end
  return keys;
}

/// Above zero while a message is written for a read under one of
/// [Urdume.redactKeys]. Values are then hidden, also in the reads inside a
/// converter or a reader.
int hiding = 0;

/// Whether messages hide values right now. [hiding] is only raised for a
/// read made through a key, so [keyed] is checked first.
@pragma('vm:prefer-inline')
bool get _hides =>
    Urdume.redactValues || (keyed && (hiding > 0 || hidesPending()));

/// Whether numbers are JavaScript numbers (dart2js): every whole `double`
/// is an `int`, and an `int` is only exact up to 2^53.
const bool jsNumbers = identical(0, 0.0);

/// Whether messages leave out text written by other code (a thrown
/// exception, the reason of invalid JSON), which may quote the data.
@pragma('vm:prefer-inline')
bool get omitsOutsideText =>
    Urdume.redactValues || (keyed && redactedKeys.isNotEmpty);

void _put<T>(_Converter convert, {required bool replace, String? name}) {
  if (null is T) {
    throw ArgumentError(
      'Urdume.register: `$T` is nullable; register the non-nullable type. '
      '`T?`, `List<T>` and `List<T>?` are covered automatically.',
    );
  }
  _forgetDerived();
  if (!replace && _registry.containsKey(T)) {
    throw StateError(
      'Urdume.register: a converter for `$T` already exists. '
      'If you are registering an extension type, it is `$T` at runtime and '
      'would replace that converter; use `.parse(...)` for it instead. '
      'To replace it on purpose, pass `replace: true`.',
    );
  }
  _install<T>(_registry, convert, name ?? nameOf(T));
  _explicit
    ..add(T)
    ..add(_typeOf<T?>());
}

/// Types registered by the app, so registering their item type does not
/// replace their list converters.
final Set<Type> _explicit = <Type>{};

/// Registers [convert] for `T` and `T?`, and all-or-nothing lists of `T`
/// and of `T?`, called [name] in messages. A list the app registered on its
/// own is kept.
void _install<T>(
  Map<Type, _Converter> registry,
  _Converter convert,
  String name,
) {
  _lastType = null;
  _forgetFailure();
  _bases[nameOf(T)] = _Shape<T>(name);
  void put(Type type, _Converter entry, String label, {bool list = true}) {
    if (list && _explicit.contains(type)) return;
    registry[type] = entry;
    _names[type] = label;
  }

  put(T, convert, name, list: false);
  put(_typeOf<T?>(), convert, '$name?', list: false);
  put(_typeOf<List<T>>(), _strictList<T>, 'List<$name>');
  put(_typeOf<List<T>?>(), _strictList<T>, 'List<$name>?');
  put(_typeOf<List<T?>>(), _strictList<T?>, 'List<$name?>');
  put(_typeOf<List<T?>?>(), _strictList<T?>, 'List<$name?>?');
}

/// Converts [raw] into [T], or returns `null` when it can't.
///
/// Non-finite doubles are refused for types that have a converter.
@pragma('vm:never-inline')
T? convert<T>(Object? raw) {
  if (raw == null) return null;
  if (raw case final T value) {
    // Checked only for doubles, so the common case costs no registry lookup.
    if (raw is! double || raw.isFinite || _entryOf(T) == null) return value;
    return null;
  }
  final _Converter? entry = _entryOf(T);
  if (entry == null || (raw is double && !raw.isFinite)) return null;
  // Inlined `quietly`: no closures on the conversion path.
  final Object? converted;
  quietDepth++;
  try {
    converted = entry(raw);
  } catch (e) {
    if (e is! Exception && e is! TypeError) rethrow;
    return _rejected<T>(raw, e);
  } finally {
    quietDepth--;
  }
  if (converted is T && converted != null) return converted;
  return _rejected<T>(raw, _broke);
}

/// Remembers why [raw] did not convert into [T] (see [_remember]) and
/// returns `null`.
@pragma('vm:never-inline')
@pragma('dart2js:noInline')
T? _rejected<T>(Object raw, Object? reason) {
  _remember(raw, T, reason);
  _broke = null;
  return null;
}

// ── Why the last conversion failed ────────────────────────────────────────
//
// Kept so a message reuses the reason instead of running the converter
// again.

Object? _failedRaw;
Type? _failedType;
Object? _failedReason;
int _failedHiding = 0;

/// Why the list or map a strict converter just rejected broke, for the
/// [convert] that called it.
_Broke<Object?>? _broke;

/// Remembers that [raw] did not convert into [type], and why: `null` when
/// the converter returned `null`, what it threw, or a [_Broke].
void _remember(Object raw, Type type, Object? reason) {
  _failedRaw = raw;
  _failedType = type;
  _failedReason = reason;
  _failedHiding = hiding;
}

/// Whether the remembered failure is [raw] as [type], under the same
/// [hiding], which changes the nested messages.
bool _remembers(Object? raw, Type type) =>
    identical(raw, _failedRaw) &&
    type == _failedType &&
    hiding == _failedHiding;

void _forgetFailure() {
  _failedRaw = null;
  _failedType = null;
  _failedReason = null;
}

/// The first item, key or value that broke a list or map: [item] did not
/// convert into [E].
final class _Broke<E> {
  const _Broke(
    this.at,
    this.item, {
    this.known = false,
    this.reason,
    this.hidingThen = 0,
    this.isKey = false,
    this.mapKey,
  });

  /// The step to [item]: `[1]` or a key.
  final String at;
  final Object? item;

  /// Whether [reason] is the remembered reason of [item], found with
  /// [hidingThen].
  final bool known;
  final Object? reason;
  final int hidingThen;

  /// Whether [item] is a key.
  final bool isKey;

  /// The map key [item] was under, or `null` for a list item.
  final Object? mapKey;

  /// Why [item] broke. With [maskKey], a map key is written `<redacted>`.
  UrdumeException why(bool maskKey) {
    final String step = maskKey && (isKey || mapKey != null)
        ? redactedStep
        : at;
    if (isKey) {
      return UrdumeException(step, 'the key is not a valid ${typeName(E)}');
    }
    final Object? item = this.item;
    if (item == null) {
      return UrdumeException(step, 'is null, expected ${typeName(E)}');
    }
    // A value under one of `Urdume.redactKeys` is explained with values
    // hidden, so a remembered reason found without hiding is not reused.
    final bool hide = keyed && mapKey != null && picks(redactedKeys, mapKey);
    final bool maskChildren =
        keyed && mapKey != null && picksChildKeys(redactedKeys, mapKey);
    if (hide) hiding++;
    try {
      if (known && hiding == hidingThen) {
        _remember(item, E, reason);
      } else {
        _forgetFailure();
      }
      final UrdumeException nested = explain<E>(item, maskKeys: maskChildren);
      return UrdumeException(
        joinPath(step, nested.path),
        nested.message,
        hint: nested.hint,
      );
    } finally {
      if (hide) hiding--;
    }
  }
}

/// A [_Broke] at [at] for [item], with the remembered reason when it is
/// [item]'s.
_Broke<E> _brokeAt<E>(String at, Object? item, [Object? mapKey]) =>
    item != null && _remembers(item, E)
    ? _Broke<E>(
        at,
        item,
        known: true,
        reason: _failedReason,
        hidingThen: _failedHiding,
        mapKey: mapKey,
      )
    : _Broke<E>(at, item, mapKey: mapKey);

/// [convert] inlined for loops: a value of the right type costs only a type
/// check.
@pragma('vm:prefer-inline')
T? convertHere<T>(Object? raw) {
  if (raw == null) return null;
  if (raw case final T value) {
    if (raw is! double || raw.isFinite) return value;
  }
  return convert<T>(raw);
}

/// The last type looked up and its entry, so a run of one type skips the
/// map lookup. Cleared when the registry changes.
Type? _lastType;
_Converter? _lastEntry;

/// The converter for [type], or `null` when it has none.
@pragma('vm:prefer-inline')
_Converter? _entryOf(Type type) {
  if (identical(type, _lastType)) return _lastEntry;
  return _lookUp(type);
}

@pragma('vm:never-inline')
_Converter? _lookUp(Type type) {
  final _Converter? entry = _registry[type] ?? _build(type);
  _lastType = type;
  return _lastEntry = entry;
}

/// How many [quietly] blocks are running: while above zero, nothing is
/// reported to [Urdume.onFailure].
int quietDepth = 0;

/// Runs [body] without reporting to [Urdume.onFailure]: the outer read
/// reports once, with the full path.
R quietly<R>(R Function() body) {
  quietDepth++;
  try {
    return body();
  } finally {
    quietDepth--;
  }
}

/// Sends the failure built by [failure] to [Urdume.onFailure], unless there
/// is no listener or a [quietly] block is running.
void notify(UrdumeFailure Function() failure) {
  final void Function(UrdumeFailure failure)? listener = Urdume.onFailure;
  if (listener == null || quietDepth > 0) return;
  quietly(() => listener(failure()));
}

/// Why [raw] did not convert into [T], with a path relative to [raw]. With
/// [maskKeys], the keys of [raw] are written `<redacted>`.
UrdumeException explain<T>(Object raw, {bool maskKeys = false}) {
  // [hiding] must be known before a remembered reason is reused.
  if (keyed) hidesPending();
  if (maskKeys) {
    // The converter runs again, so what it reads from [raw] is written with
    // the keys of [raw] masked.
    _forgetFailure();
    return maskingKeysOf(raw, () => quietly(() => _explain<T>(raw, true)));
  }
  return Urdume.onFailure == null
      ? _explain<T>(raw, maskKeys)
      : quietly(() => _explain<T>(raw, maskKeys));
}

UrdumeException _explain<T>(Object raw, bool maskKeys) {
  // The reason of the read that failed, unless another failure came since:
  // then the converter runs again to find it.
  if (!_remembers(raw, T)) convert<T>(raw);
  if (!_remembers(raw, T)) return UrdumeException('', mismatch<T>(raw));
  return switch (_failedReason) {
    final _Broke<Object?> broke => broke.why(maskKeys),
    final UrdumeException nested when maskKeys => UrdumeException(
      maskedChildPath(nested, raw),
      nested.message,
      hint: nested.hint,
      source: nested.source,
    ),
    final UrdumeException nested => nested,
    final Object error => UrdumeException(
      '',
      '${mismatch<T>(raw)}, threw ${thrown(error)}',
    ),
    null => UrdumeException('', mismatch<T>(raw)),
  };
}

/// `expected T, got X `raw``, plus a hint when it helps.
String mismatch<T>(Object raw) {
  final String type = typeName(T);
  final String base = 'expected $type, got ${shown(raw)}';
  if (raw is double && !raw.isFinite) return '$base (not a finite number)';
  if (raw is double &&
      (T == int || T == _typeOf<int?>()) &&
      toInt64(raw) != null) {
    return '$base (use truncated or rounded)';
  }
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
  /// A route through [steps].
  Route(this.steps);

  /// The keys and indexes, in order.
  final List<Object> steps;

  /// The route after the first step, as [routeOf] would give it: built once,
  /// for [Urdume.readContext].
  late final Object tail = steps.length == 2
      ? steps[1]
      : Route(steps.sublist(1));
}

/// The last paths read with `getPath`, already split. Cleared when full.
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

/// Whether [path] is a single key: not empty, with no `.`, `[` or `]`.
@pragma('vm:prefer-inline')
@pragma('dart2js:prefer-inline')
bool isSingleKey(String path) {
  if (path.isEmpty) return false;
  for (int i = 0; i < path.length; i++) {
    final int c = path.codeUnitAt(i);
    if (c == _dot || c == _open || c == _close) return false;
  }
  return true;
}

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

/// The names of types already shown in a message: building one is slow.
/// Cleared when full.
final Map<Type, String> _typeNames = <Type, String>{};

/// The name of [type], as `'$type'` gives it. Nested types are built from
/// it; messages use [typeName].
String nameOf(Type type) {
  final String? known = _typeNames[type];
  if (known != null) return known;
  if (_typeNames.length >= _maxCached) _typeNames.clear();
  return _typeNames[type] = type.toString();
}

/// The name of [type] in messages: the same on every platform for the
/// built-in types and the ones registered with a `name`, else [nameOf].
String typeName(Type type) {
  final String? known = _names[type];
  if (known != null) return known;
  _find(type); // Names the nested types it builds.
  return _names[type] ?? nameOf(type);
}

/// The type of a JSON value [raw] in messages.
String _jsonType(Object raw) => switch (raw) {
  String() => 'String',
  int() => 'int',
  double() => 'double',
  bool() => 'bool',
  List<dynamic>() => 'List',
  Map<dynamic, dynamic>() => 'Map',
  _ => _names[raw.runtimeType] ?? nameOf(raw.runtimeType),
};

const int _maxPreview = 60;

/// [text], shortened so error messages stay readable.
String _shorten(String text) => text.length <= _maxPreview
    ? text
    : '${text.substring(0, _maxPreview - 1)}…';

/// [raw] for an error message: its type and a preview of its value, or only
/// its type when [hide] is true, when values are hidden, or when the preview
/// would show the value of one of [Urdume.redactKeys].
String shown(Object raw, {bool hide = false}) {
  if (!hide && !_hides && !(keyed && _previewShowsKey(raw))) {
    final String? preview = _preview(raw);
    if (preview != null) return '${_jsonType(raw)} `$preview`';
  }
  return '${_jsonType(raw)} (value hidden)';
}

/// The start of what `toString` gives for [raw], or `null` when reading it
/// throws. A map or list is written here, only as far as the preview goes,
/// so a deep one does not overflow the stack.
String? _preview(Object raw) {
  try {
    if (raw is! Map<dynamic, dynamic> && raw is! List<dynamic>) {
      return _shorten(raw.toString());
    }
    final StringBuffer out = StringBuffer();
    _write(out, raw, <Object>[]);
    return _shorten(out.toString());
  } on Exception {
    return null;
  }
}

/// Writes [raw] into [out] like its `toString`, until [out] is longer than
/// a preview. [open] holds the maps and lists being written: one that holds
/// itself is written `{...}` or `[...]`, as `toString` does.
void _write(StringBuffer out, Object? raw, List<Object> open) {
  if (raw is! Map<dynamic, dynamic> && raw is! List<dynamic>) {
    out.write(raw);
    return;
  }
  if (out.length > _maxPreview) return;
  final bool map = raw is Map<dynamic, dynamic>;
  for (int i = 0; i < open.length; i++) {
    if (identical(open[i], raw)) {
      out.write(map ? '{...}' : '[...]');
      return;
    }
  }
  open.add(raw!);
  out.write(map ? '{' : '[');
  if (raw is Map<dynamic, dynamic>) {
    bool first = true;
    for (final Object? key in raw.keys) {
      if (out.length > _maxPreview) break;
      if (!first) out.write(', ');
      first = false;
      _write(out, key, open);
      out.write(': ');
      _write(out, raw[key], open);
    }
  } else if (raw is List<dynamic>) {
    for (int i = 0; i < raw.length && out.length <= _maxPreview; i++) {
      if (i > 0) out.write(', ');
      _write(out, raw[i], open);
    }
  }
  out.write(map ? '}' : ']');
  open.removeLast();
}

/// Whether the preview of [raw] could show the value of one of
/// [Urdume.redactKeys]: [raw] is an object or list that holds one in the
/// part of it that fits in a preview.
bool _previewShowsKey(Object raw) {
  final List<RedactKey> keys = redactedKeys;
  if (keys.isEmpty) return false;
  return _holdsKey(raw, keys, _maxPreview) < 0;
}

/// Looks for one of [keys] in [raw], over at most [unseen] entries and
/// items: those past [_maxPreview] are never shown, and the limit also ends
/// the search in a structure that contains itself.
///
/// Returns `-1` when it finds one, or when [raw] can't be searched (another
/// iterable, or a map or list that throws): the preview is then hidden.
/// Otherwise returns how many entries are left to look at.
int _holdsKey(Object? raw, List<RedactKey> keys, int unseen) {
  try {
    if (raw is Map<dynamic, dynamic>) {
      for (final Object? key in raw.keys) {
        if (--unseen < 0) return 0;
        if (picks(keys, key)) return -1;
        unseen = _holdsKey(raw[key], keys, unseen);
        if (unseen < 0) return -1;
      }
      return unseen;
    }
    if (raw is List<dynamic>) {
      for (int i = 0; i < raw.length; i++) {
        if (--unseen < 0) return 0;
        unseen = _holdsKey(raw[i], keys, unseen);
        if (unseen < 0) return -1;
      }
      return unseen;
    }
  } on Exception {
    return -1;
  }
  // Any other iterable prints its last items after the first ones, however
  // many are in between, so it is not searched: it counts as holding a key.
  return raw is Iterable<dynamic> ? -1 : unseen;
}

/// An exception thrown by user code, for an error message. Its text may quote
/// data, so only its type is shown when [omitsOutsideText].
String thrown(Object error) =>
    omitsOutsideText ? nameOf(error.runtimeType) : '$error';

/// The keys of a non-empty [map] for an error message: `"a", "b"`, or only
/// how many there are when values are hidden.
String keysOf(Map<dynamic, dynamic> map) {
  final int count = map.length;
  if (_hides) return count == 1 ? '1 key' : '$count keys';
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

/// All-or-nothing list: `null` if any item can't be converted. With a
/// nullable [E], `null` items are kept.
List<E>? _strictList<E>(Object raw) {
  if (raw is! Iterable<Object?>) return null;
  final List<E> items = <E>[];
  final bool keepsNull = null is E;
  // Lists (what `jsonDecode` produces) are read by index, without an
  // iterator.
  if (raw is List<Object?> && !keepsNull) {
    for (int i = 0; i < raw.length; i++) {
      final E? value = convertHere<E>(raw[i]);
      if (value == null) return _brokeList<E>(i, raw[i]);
      items.add(value);
    }
    return items;
  }
  int i = 0;
  for (final Object? item in raw) {
    final E? value = convertHere<E>(item);
    if (value != null) {
      items.add(value);
    } else if (item == null && keepsNull) {
      items.add(null as E);
    } else {
      return _brokeList<E>(i, item);
    }
    i++;
  }
  return items;
}

/// Records that [item], at [index], broke a list of [E] (see [_broke]).
@pragma('vm:never-inline')
@pragma('dart2js:noInline')
List<E>? _brokeList<E>(int index, Object? item) {
  _broke = _brokeAt<E>('[$index]', item);
  return null;
}

/// [_strictList] as a set: repeated items are kept once.
Set<E>? _strictSet<E>(Object raw) => _strictList<E>(raw)?.toSet();

/// All-or-nothing map: `null` if any key or value can't be converted. A
/// `null` value is kept when [V] is nullable, and a `null` key when [K] is.
/// `String` keys must already be strings: a number is not turned into one.
Map<K, V>? _strictMap<K, V>(Object raw) {
  if (raw is! Map<dynamic, dynamic>) return null;
  final Map<K, V> result = <K, V>{};
  final bool stringKeys = K == String || K == _typeOf<String?>();
  for (final MapEntry<dynamic, dynamic> entry in raw.entries) {
    final Object? rawKey = entry.key;
    final K? key = stringKeys && rawKey is! String
        ? null
        : convertHere<K>(rawKey);
    if (key == null && (rawKey != null || null is! K)) {
      _broke = _Broke<K>('$rawKey', rawKey, isKey: true);
      return null;
    }
    final Object? item = entry.value;
    final V? value = convertHere<V>(item);
    if (value == null && (item != null || null is! V)) {
      _broke = _brokeAt<V>('$rawKey', item, rawKey);
      return null;
    }
    result[key as K] = value as V;
  }
  return result;
}

// ── Nested types, built from the known ones ───────────────────────────────

/// The known types by name, the parts a nested type is built from.
final Map<String, _Shape<Object?>> _bases = <String, _Shape<Object?>>{};

/// Types built by [_derive]. Dropped when the registry changes.
final Set<Type> _derived = <Type>{};

/// Types [_derive] could not build, so they are not tried again.
final Set<Type> _unknown = <Type>{};

/// The entry for [type]: registered, or built from known types.
_Converter? _find(Type type) => _registry[type] ?? _build(type);

/// [_derive] for a type not tried yet.
@pragma('vm:never-inline')
_Converter? _build(Type type) => _unknown.contains(type) ? null : _derive(type);

/// How many unknown types are remembered before the list starts over.
const int _maxUnknown = 256;

/// Drops the built types: the parts they were made of may change.
void _forgetDerived() {
  for (final Type type in _derived) {
    _registry.remove(type);
    _names.remove(type);
  }
  _derived.clear();
  _unknown.clear();
  _lastType = null;
  _forgetFailure();
}

/// Builds the entry of a nested type like `Map<String, List<User?>>` from
/// its name, once.
@pragma('vm:never-inline')
_Converter? _derive(Type type) {
  final _TypeName reader = _TypeName(nameOf(type));
  final _Shape<Object?>? shape = reader.read();
  if (shape != null && reader.done && shape.type == type) {
    return _registry[type];
  }
  if (_unknown.length >= _maxUnknown) _unknown.clear();
  _unknown.add(type);
  return null;
}

/// A type the registry can read, called [name] in messages, and the types
/// built from it.
final class _Shape<T> {
  const _Shape(this.name);

  final String name;

  Type get type => T;

  _Shape<T?> nullable() => _Shape<T?>(null is T ? name : '$name?');

  _Shape<List<T>> list() {
    final String list = 'List<$name>';
    _learn<List<T>>(_strictList<T>, list);
    return _Shape<List<T>>(list);
  }

  _Shape<Set<T>> set() {
    final String set = 'Set<$name>';
    _learn<Set<T>>(_strictSet<T>, set);
    return _Shape<Set<T>>(set);
  }

  /// A map with keys of this type and values of [value]'s type.
  _Shape<Object?> mapTo(_Shape<Object?> value) => value._valuesOf<T>(name);

  _Shape<Map<K, T>> _valuesOf<K>(String key) {
    final String map = 'Map<$key, $name>';
    _learn<Map<K, T>>(_strictMap<K, T>, map);
    return _Shape<Map<K, T>>(map);
  }
}

/// Registers [convert] for `X` and `X?`, called [name] and `name?`, unless
/// they already have one.
void _learn<X>(_Converter convert, String name) {
  for (final Type type in <Type>[X, _typeOf<X?>()]) {
    if (_registry.containsKey(type)) continue;
    _registry[type] = convert;
    _names[type] = type == X ? name : '$name?';
    _derived.add(type);
  }
}

/// The names `List`, `Set` and `Map` have in type names. Release web builds
/// minify them, so they are read from the platform.
final String _listName = _outer(nameOf(_typeOf<List<Object?>>()));
final String _setName = _outer(nameOf(_typeOf<Set<Object?>>()));
final String _mapName = _outer(nameOf(_typeOf<Map<Object?, Object?>>()));

String _outer(String name) {
  final int open = name.indexOf('<');
  return (open < 0 ? name : name.substring(0, open)).trim();
}

/// Reads a type name such as `Map<String, List<int>?>` into a [_Shape],
/// registering the nested types on the way.
final class _TypeName {
  _TypeName(this.text);

  final String text;
  int _at = 0;

  bool get done => _at == text.length;

  /// The index of the `>` that closes the `<` at [open], or `-1`.
  int _closing(int open) {
    int depth = 0;
    for (int i = open; i < text.length; i++) {
      final int c = text.codeUnitAt(i);
      if (c == 0x3C) depth++; // <
      if (c == 0x3E && --depth == 0) return i; // >
    }
    return -1;
  }

  _Shape<Object?>? read() {
    final int start = _at;
    while (_at < text.length && !'<>,?'.contains(text[_at])) {
      _at++;
    }
    final String name = text.substring(start, _at).trim();
    _Shape<Object?>? shape;
    if (_at < text.length && text[_at] == '<') {
      // A registered generic type (`Box<Payload>`) is used whole: its
      // arguments may not be known on their own.
      final int close = _closing(_at);
      if (close < 0) return null;
      final _Shape<Object?>? known =
          _bases[text.substring(start, close + 1).trim()];
      if (known != null) {
        _at = close + 1;
        shape = known;
      } else {
        if (name != _listName && name != _setName && name != _mapName) {
          return null;
        }
        _at++;
        final List<_Shape<Object?>> args = <_Shape<Object?>>[];
        while (true) {
          final _Shape<Object?>? arg = read();
          if (arg == null || _at == text.length) return null;
          args.add(arg);
          // After an argument comes `,` or the closing `>`.
          if (text[_at++] == '>') break;
        }
        shape = name == _listName && args.length == 1
            ? args[0].list()
            : name == _setName && args.length == 1
            ? args[0].set()
            : name == _mapName && args.length == 2
            ? args[0].mapTo(args[1])
            : null;
      }
    } else {
      shape = _bases[name];
    }
    if (shape != null && _at < text.length && text[_at] == '?') {
      _at++;
      return shape.nullable();
    }
    return shape;
  }
}

/// [map] as a map with `String` keys, or `null` when a key is not one.
Map<String, V>? _toStringMap<V>(Map<dynamic, dynamic> map) {
  final Map<String, V> result = <String, V>{};
  for (final MapEntry<dynamic, dynamic> entry in map.entries) {
    final Object? key = entry.key;
    if (key is! String) return null;
    result[key] = entry.value as V;
  }
  return result;
}

const int _dash = 0x2D; // -
const int _plus = 0x2B; // +
const int _colon = 0x3A; // :
const int _comma = 0x2C; // ,
const int _space = 0x20;

/// ISO 8601 first, then the HTTP and e-mail formats. [_isoDate] and
/// [_fixDate] read the usual shapes without a regular expression. A field
/// out of range (`2026-02-31`, `25:00`) makes the date invalid.
DateTime? _dateTime(String s) {
  if (s.isEmpty) return null;
  // ISO 8601 starts with a digit or a sign; a name (weekday, month) cannot
  // be ISO, so it goes straight to the HTTP formats.
  final int first = s.codeUnitAt(0);
  if (first ^ 0x30 > 9 && first != _plus && first != _dash) {
    return _fixDate(s) ?? _httpDate(s);
  }
  final DateTime? iso = _isoDate(s);
  if (identical(iso, _badIso)) return null;
  return iso ?? _otherIsoDate(s) ?? _httpDate(s);
}

/// What [_isoDate] returns for an ISO 8601 date with a field out of range
/// or a bad ending: no other format can read it, so they are not tried.
final DateTime _badIso = DateTime.utc(0);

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
/// Returns `null` for any other shape, which goes to [DateTime.tryParse],
/// and [_badIso] for these shapes with a field out of range.
DateTime? _isoDate(String s) {
  final int length = s.length;
  if (length < 10 || s.codeUnitAt(4) != _dash || s.codeUnitAt(7) != _dash) {
    return null;
  }
  final int century = _twoDigits(s, 0);
  final int yearOfCentury = _twoDigits(s, 2);
  final int month = _twoDigits(s, 5);
  final int day = _twoDigits(s, 8);
  if (century < 0 || yearOfCentury < 0) return null;
  final int year = century * 100 + yearOfCentury;
  if (!_validDay(year, month, day)) {
    return month >= 0 && day >= 0 ? _badIso : null;
  }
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
  if (!_validTime(hour, minute, second)) {
    return hour >= 0 && minute >= 0 && second >= 0 ? _badIso : null;
  }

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
      if (i == start) return _badIso;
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
    if (i + 1 != length) return _badIso;
  } else if (zone == _plus || zone == _dash) {
    if (i + 3 > length) return _badIso;
    final int zoneHours = _twoDigits(s, i + 1);
    if (zoneHours < 0 || zoneHours > 23) return _badIso;
    i += 3;
    int zoneMinutes = 0;
    if (i < length) {
      if (s.codeUnitAt(i) == _colon) i++;
      if (i + 2 != length) return _badIso;
      zoneMinutes = _twoDigits(s, i);
      if (zoneMinutes < 0 || zoneMinutes > 59) return _badIso;
    }
    final int offset = zoneHours * 60 + zoneMinutes;
    minute += zone == _dash ? offset : -offset;
  } else {
    return _badIso;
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

/// Whether [month] and [day] exist in [year]. `-1` (not digits) never does.
@pragma('vm:prefer-inline')
bool _validDay(int year, int month, int day) =>
    month >= 1 &&
    month <= 12 &&
    day >= 1 &&
    (day <= 28 || day <= _daysIn(year, month));

/// Whether a time of day is in range. `-1` (not digits) never is.
@pragma('vm:prefer-inline')
bool _validTime(int hour, int minute, int second) =>
    hour >= 0 &&
    hour <= 23 &&
    minute >= 0 &&
    minute <= 59 &&
    second >= 0 &&
    second <= 59;

int _daysIn(int year, int month) => switch (month) {
  2 => year % 4 == 0 && (year % 100 != 0 || year % 400 == 0) ? 29 : 28,
  4 || 6 || 9 || 11 => 30,
  _ => 31,
};

/// The format of [DateTime.parse].
final RegExp _iso = RegExp(
  r'^([+-]?\d{4,6})-?(\d\d)-?(\d\d)'
  r'(?:[ T](\d\d)(?::?(\d\d)(?::?(\d\d)(?:[.,](\d+))?)?)?'
  r'( ?[zZ]| ?([-+])(\d\d)(?::?(\d\d))?)?)?$',
);

/// [DateTime.tryParse] for the shapes [_isoDate] does not read, or `null`
/// when a field is out of range.
DateTime? _otherIsoDate(String s) {
  final RegExpMatch? m = _iso.firstMatch(s);
  if (m == null) return null;
  int field(int group) => int.parse(m[group] ?? '0');
  if (!_validDay(field(1), field(2), field(3)) ||
      !_validTime(field(4), field(5), field(6)) ||
      field(10) > 23 ||
      field(11) > 59) {
    return null;
  }
  return DateTime.tryParse(s);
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
/// optional; without a zone the time is UTC. Any letter case.
final RegExp _rfc1123 = RegExp(
  r'^(?:[A-Za-z]{3,9},\s*)?(\d{1,2})[ -]([A-Za-z]{3})[ -](\d{4}|\d{2})'
  r'\s+(\d{2}):(\d{2})(?::(\d{2}))?(?:\s*(GMT|UTC|UT|Z|[+-]\d{4}))?$',
  caseSensitive: false,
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

/// [_parseInt] of [s]. Plain decimal text (`42`, `-7`) is read straight
/// from the characters; up to 15 digits, so it is exact on the web.
int? _int(String s) {
  final int length = s.length;
  if (length == 0 || length > 15) return _parseInt(s);
  final int start = s.codeUnitAt(0) == 0x2D ? 1 : 0; // -
  if (start == length) return null;
  int value = 0;
  for (int i = start; i < length; i++) {
    final int digit = s.codeUnitAt(i) ^ 0x30;
    if (digit > 9) return _parseInt(s);
    value = value * 10 + digit;
  }
  return start == 1 ? -value : value;
}

/// [int.tryParse] of [s] trimmed, decimal only. On the web, `null` beyond
/// ±(2^53 − 1), where an `int` is no longer exact.
int? _parseInt(String s) {
  final int? n = int.tryParse(s.trim(), radix: 10);
  if (jsNumbers && n != null && (n > _maxSafe || n < -_maxSafe)) return null;
  return n;
}

/// The largest integer a JavaScript number holds exactly.
const int _maxSafe = 9007199254740991;

/// [num.tryParse], decimal only: an `int` first, then a `double`. No `int`
/// has a decimal point, so with one the first try is skipped.
num? _num(String s) => s.contains('.')
    ? double.tryParse(s)
    : int.tryParse(s, radix: 10) ?? double.tryParse(s);

/// `true` for `"true"` and `"1"`, `false` for `"false"` and `"0"`, in any
/// case and trimmed, else `null`.
bool? _bool(String s) {
  final bool? word = _boolWord(s);
  if (word != null) return word;
  final String trimmed = s.trim();
  return trimmed.length == s.length ? null : _boolWord(trimmed);
}

/// [_bool] of untrimmed text, without allocating.
bool? _boolWord(String s) {
  switch (s.length) {
    case 1:
      final int c = s.codeUnitAt(0);
      return c == 0x31 ? true : (c == 0x30 ? false : null); // 1, 0
    case 4:
      // `| 0x20` turns an ASCII upper case letter into lower case.
      return (s.codeUnitAt(0) | 0x20) == 0x74 && // t
              (s.codeUnitAt(1) | 0x20) == 0x72 && // r
              (s.codeUnitAt(2) | 0x20) == 0x75 && // u
              (s.codeUnitAt(3) | 0x20) ==
                  0x65 // e
          ? true
          : null;
    case 5:
      return (s.codeUnitAt(0) | 0x20) == 0x66 && // f
              (s.codeUnitAt(1) | 0x20) == 0x61 && // a
              (s.codeUnitAt(2) | 0x20) == 0x6C && // l
              (s.codeUnitAt(3) | 0x20) == 0x73 && // s
              (s.codeUnitAt(4) | 0x20) ==
                  0x65 // e
          ? false
          : null;
  }
  return null;
}

/// [d] truncated to an `int`, or `null` when it is outside the 64-bit range.
int? toInt64(double d) =>
    d >= -9223372036854775808.0 && d < 9223372036854775808.0 ? d.toInt() : null;

/// The enum value whose numeric key the text [s] holds, if finite.
E? _code<E>(Map<Object, E> codes, String s) {
  final num? n = _num(s.trim());
  return n != null && n.isFinite ? codes[n] : null;
}

/// [BigInt.tryParse] of [s] trimmed, decimal only.
BigInt? _bigInt(String s) => BigInt.tryParse(s.trim(), radix: 10);

/// Largest absolute epoch in milliseconds that [DateTime] accepts.
const int _maxEpochMilliseconds = 8640000000000000;

/// The UTC instant [ms] milliseconds after the epoch, or `null` when out of
/// range. A fraction is kept to the microsecond.
DateTime? fromEpochMilliseconds(num ms) {
  if (!ms.isFinite || ms.abs() > _maxEpochMilliseconds) return null;
  if (ms is int) return DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true);
  return _epoch(ms.truncate(), 1000, ms);
}

/// [fromEpochMilliseconds] for [seconds].
DateTime? fromEpochSeconds(num seconds) {
  if (!seconds.isFinite || seconds.abs() * 1000 > _maxEpochMilliseconds) {
    return null;
  }
  if (seconds is int) {
    return DateTime.fromMillisecondsSinceEpoch(seconds * 1000, isUtc: true);
  }
  return _epoch(seconds.truncate(), 1000000, seconds);
}

/// The instant [time] units of [micros] microseconds after the epoch, where
/// [whole] is its whole part. Only the fraction is scaled in floating point,
/// so a whole [time] is exact.
DateTime _epoch(int whole, int micros, num time) {
  final int fraction = ((time - whole) * micros).round();
  final int ms = whole * (micros ~/ 1000) + fraction ~/ 1000;
  final int micro = fraction.remainder(1000);
  if (micro == 0) return DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true);
  // A JavaScript number holds microseconds this far from 1970 only roughly.
  return jsNumbers
      ? DateTime.utc(1970, 1, 1, 0, 0, 0, ms, micro)
      : DateTime.fromMicrosecondsSinceEpoch(ms * 1000 + micro, isUtc: true);
}

/// The built-in converters.
///
/// Raw non-finite doubles never reach them: [convert] rejects those first.
Map<Type, _Converter> _builtIns() {
  final Map<Type, _Converter> map = <Type, _Converter>{};
  // Read as they are, with no converter: parts for nested types.
  _bases[nameOf(_typeOf<dynamic>())] = const _Shape<dynamic>('dynamic');
  _bases[nameOf(Object)] = const _Shape<Object>('Object');
  _names[_typeOf<dynamic>()] = 'dynamic';
  _names[Object] = 'Object';
  _names[_typeOf<Object?>()] = 'Object?';
  void put<T>(String name, _Converter convert) =>
      _install<T>(map, convert, name);

  // A double is never truncated: `truncated` and `rounded` do it on purpose.
  put<int>('int', (raw) => raw is String ? _int(raw) : null);
  put<double>(
    'double',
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
    'num',
    (raw) => switch (raw) {
      final String s => switch (_num(s.trim())) {
        final num n when n.isFinite => n,
        _ => null,
      },
      _ => null,
    },
  );
  put<bool>(
    'bool',
    (raw) => switch (raw) {
      final String s => _bool(s),
      1 => true,
      0 => false,
      _ => null,
    },
  );
  put<String>('String', (raw) => raw is num ? raw.toString() : null);
  put<DateTime>(
    'DateTime',
    (raw) => switch (raw) {
      final String s => _dateTime(s.trim()),
      // Epoch milliseconds are an instant: read as UTC, like an ISO string
      // ending in Z. `fromSeconds` reads seconds.
      final int ms when ms.abs() <= _maxEpochMilliseconds =>
        DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true),
      final double ms => fromEpochMilliseconds(ms),
      _ => null,
    },
  );
  put<Uri>('Uri', (raw) {
    if (raw is! String) return null;
    final String text = raw.trim();
    return text.isEmpty ? null : Uri.tryParse(text);
  });
  put<BigInt>(
    'BigInt',
    (raw) => switch (raw) {
      final int n => BigInt.from(n),
      final double d when d % 1 == 0 => BigInt.from(d),
      final String s => _bigInt(s),
      _ => null,
    },
  );
  put<Map<String, dynamic>>(
    'Map<String, dynamic>',
    (raw) => raw is Map ? _toStringMap<dynamic>(raw) : null,
  );
  put<Map<String, Object?>>(
    'Map<String, Object?>',
    (raw) => raw is Map ? _toStringMap<Object?>(raw) : null,
  );
  return map;
}
