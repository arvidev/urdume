import 'dart:convert';
import 'dart:typed_data';

final Converter<List<int>, Object?> _utf8Json = utf8.decoder.fuse(json.decoder);

/// Decodes [source] on the current thread: there is no `dart:isolate`.
Future<Object?> decodeJsonIsolated(String source) async => jsonDecode(source);

/// Decodes UTF-8 JSON [bytes] on the current thread, like
/// [decodeJsonIsolated].
Future<Object?> decodeJsonBytesIsolated(Uint8List bytes) async =>
    _utf8Json.convert(bytes);
