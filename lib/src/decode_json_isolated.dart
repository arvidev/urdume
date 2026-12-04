import 'dart:convert';
import 'dart:isolate';

/// Decodes [source] in a new isolate. Errors, such as a [FormatException],
/// come back as the returned future's error.
Future<Object?> decodeJsonIsolated(String source) =>
    Isolate.run(() => jsonDecode(source));
