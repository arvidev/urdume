/// A rule that picks the JSON keys whose values `Urdume.redactKeys` hides in
/// error messages.
///
/// ```dart
/// Urdume.redactKeys = [
///   RedactKey('cpf'),               // `cpf`, `CPF`
///   RedactKey.contains('email'),    // `email`, `userEmail`, `emails`
///   RedactKey.startsWith('card'),   // `card`, `cardNumber`
///   RedactKey.endsWith('token'),    // `token`, `accessToken`
///   RedactKey.regex(r'^(cpf|cnpj)$'),
///   RedactKey.where((key) => key.length == 11),
/// ];
/// ```
///
/// Upper and lower case are the same letter unless `ignoreCase` is `false`.
final class RedactKey {
  /// The key that is [key].
  ///
  /// `RedactKey('email')` also picks `Email` and `EMAIL`, unless
  /// [ignoreCase] is `false`.
  const RedactKey(String key, {bool ignoreCase = true})
    : this._(_Kind.exact, key, ignoreCase, null);

  /// Every key that contains [text].
  const RedactKey.contains(String text, {bool ignoreCase = true})
    : this._(_Kind.contains, text, ignoreCase, null);

  /// Every key that starts with [text].
  const RedactKey.startsWith(String text, {bool ignoreCase = true})
    : this._(_Kind.startsWith, text, ignoreCase, null);

  /// Every key that ends with [text].
  const RedactKey.endsWith(String text, {bool ignoreCase = true})
    : this._(_Kind.endsWith, text, ignoreCase, null);

  /// Every key in which the regular expression [pattern] finds a match.
  ///
  /// It matches anywhere in the key: use `^` and `$` for the whole key, as
  /// in `RedactKey.regex(r'^(cpf|cnpj)$')`. An invalid [pattern] picks every
  /// key: when in doubt, the value is hidden.
  const RedactKey.regex(String pattern, {bool ignoreCase = true})
    : this._(_Kind.regex, pattern, ignoreCase, null);

  /// Every key for which [test] returns `true`.
  ///
  /// It runs only while an error message is being written. If it throws an
  /// [Exception], the key is picked: when in doubt, the value is hidden.
  const RedactKey.where(bool Function(String key) test)
    : this._(_Kind.where, '', false, test);

  const RedactKey._(this._kind, this._text, this._ignoreCase, this._test);

  final _Kind _kind;
  final String _text;
  final bool _ignoreCase;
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
  String toString() {
    if (_kind == _Kind.where) return 'RedactKey.where';
    final String name = _kind == _Kind.exact ? '' : '.${_kind.name}';
    return 'RedactKey$name("$_text"${_ignoreCase ? '' : ', ignoreCase: false'})';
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
