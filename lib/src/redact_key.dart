/// A rule that picks the JSON keys whose values `Urdume.redactKeys` hides in
/// error messages.
///
/// ```dart
/// Urdume.redactKeys = [
///   RedactKey('cpf'),                             // `cpf`, `CPF`
///   RedactKey.contains('email'),                  // `email`, `userEmail`, `emails`
///   RedactKey.startsWith('card'),                 // `card`, `cardNumber`
///   RedactKey.endsWith('token'),                  // `token`, `accessToken`
///   RedactKey.regex(r'^(cpf|cnpj)$'),
///   RedactKey.where((key) => key.length == 11),
///   RedactKey('byEmail', redactChildKeys: true),  // masks dynamic child keys in paths
/// ];
/// ```
///
/// Upper and lower case are the same letter unless `ignoreCase` is `false`.
///
/// Set [redactChildKeys] to `true` for objects indexed by personal data (such
/// as `{"byEmail": {"jane@example.com": ...}}`): direct child keys under a
/// matched key are then masked as `<redacted>` in error paths.
final class RedactKey {
  /// The key that is [key].
  ///
  /// `RedactKey('email')` also picks `Email` and `EMAIL`, unless
  /// [ignoreCase] is `false`.
  const RedactKey(
    String key, {
    bool ignoreCase = true,
    bool redactChildKeys = false,
  }) : this._(_Kind.exact, key, ignoreCase, redactChildKeys, null);

  /// Every key that contains [text].
  const RedactKey.contains(
    String text, {
    bool ignoreCase = true,
    bool redactChildKeys = false,
  }) : this._(_Kind.contains, text, ignoreCase, redactChildKeys, null);

  /// Every key that starts with [text].
  const RedactKey.startsWith(
    String text, {
    bool ignoreCase = true,
    bool redactChildKeys = false,
  }) : this._(_Kind.startsWith, text, ignoreCase, redactChildKeys, null);

  /// Every key that ends with [text].
  const RedactKey.endsWith(
    String text, {
    bool ignoreCase = true,
    bool redactChildKeys = false,
  }) : this._(_Kind.endsWith, text, ignoreCase, redactChildKeys, null);

  /// Every key in which the regular expression [pattern] finds a match.
  ///
  /// It matches anywhere in the key: use `^` and `$` for the whole key, as
  /// in `RedactKey.regex(r'^(cpf|cnpj)$')`. An invalid [pattern] picks every
  /// key: when in doubt, the value is hidden.
  const RedactKey.regex(
    String pattern, {
    bool ignoreCase = true,
    bool redactChildKeys = false,
  }) : this._(_Kind.regex, pattern, ignoreCase, redactChildKeys, null);

  /// Every key for which [test] returns `true`.
  ///
  /// It runs only while an error message is being written. If it throws an
  /// [Exception], the key is picked: when in doubt, the value is hidden.
  const RedactKey.where(
    bool Function(String key) test, {
    bool redactChildKeys = false,
  }) : this._(_Kind.where, '', false, redactChildKeys, test);

  const RedactKey._(
    this._kind,
    this._text,
    this._ignoreCase,
    this.redactChildKeys,
    this._test,
  );

  final _Kind _kind;
  final String _text;
  final bool _ignoreCase;

  /// Whether direct child map keys read under a matched key are masked as
  /// `<redacted>` in error paths.
  ///
  /// Useful for JSON objects keyed by PII such as e-mails or document IDs:
  /// `byEmail.<redacted>.age`.
  final bool redactChildKeys;

  final bool Function(String key)? _test;

  /// Whether this rule picks [key].
  bool matches(String key) {
    if (_test case final bool Function(String key) test) {
      try {
        return test(key);
      } on Exception {
        return true;
      }
    }
    if (_kind == _Kind.regex) {
      final RegExp? regex = _compiled(this);
      return regex == null || regex.hasMatch(key);
    }
    final String text = _ignoreCase ? _text.toLowerCase() : _text;
    final String name = _ignoreCase ? key.toLowerCase() : key;
    return switch (_kind) {
      _Kind.contains => name.contains(text),
      _Kind.startsWith => name.startsWith(text),
      _Kind.endsWith => name.endsWith(text),
      _ => name == text,
    };
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is RedactKey &&
          other._kind == _kind &&
          other._text == _text &&
          other._ignoreCase == _ignoreCase &&
          other.redactChildKeys == redactChildKeys &&
          other._test == _test;

  @override
  int get hashCode =>
      Object.hash(_kind, _text, _ignoreCase, redactChildKeys, _test);

  @override
  String toString() {
    final String child = redactChildKeys ? ', redactChildKeys: true' : '';
    if (_kind == _Kind.where) {
      return redactChildKeys
          ? 'RedactKey.where(redactChildKeys: true)'
          : 'RedactKey.where';
    }
    final String name = _kind == _Kind.exact ? '' : '.${_kind.name}';
    final String caseFlag = _ignoreCase ? '' : ', ignoreCase: false';
    return 'RedactKey$name("$_text"$caseFlag$child)';
  }
}

enum _Kind { exact, contains, startsWith, endsWith, regex, where }

/// The patterns of `RedactKey.regex` rules, compiled once. `false` for an
/// invalid one.
final Expando<Object> _regexes = Expando<Object>();

RegExp? _compiled(RedactKey rule) {
  final Object compiled = _regexes[rule] ??= _compile(rule);
  return compiled is RegExp ? compiled : null;
}

Object _compile(RedactKey rule) {
  try {
    return RegExp(rule._text, caseSensitive: !rule._ignoreCase);
  } on FormatException {
    return false;
  }
}
