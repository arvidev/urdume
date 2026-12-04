import 'dart:convert';

/// Decodes [source] on the current thread: the web has no `dart:isolate`.
Future<Object?> decodeJsonIsolated(String source) async => jsonDecode(source);
