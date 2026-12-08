import 'dart:convert';
import 'dart:isolate';
import 'dart:typed_data';

final Converter<List<int>, Object?> _utf8Json = utf8.decoder.fuse(json.decoder);

/// Decodes [source] in a new isolate. Errors, such as a [FormatException],
/// come back as the returned future's error.
Future<Object?> decodeJsonIsolated(String source) =>
    Isolate.run(() => jsonDecode(source));

/// Decodes UTF-8 JSON [bytes] in a new isolate, like [decodeJsonIsolated].
Future<Object?> decodeJsonBytesIsolated(Uint8List bytes) =>
    Isolate.run(() => _utf8Json.convert(bytes));
