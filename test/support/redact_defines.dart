// Run by `test/redact_defines_test.dart` in a process of its own, with
// `-Durdume.redactKeys=...` or `-Durdume.redactValues=true`.
import 'package:urdume/urdume.dart';

void main() {
  final Map<String, dynamic> data = {
    'email': 'jane@example.com',
    'userEmail': 'jane@example.com',
    'cardNumber': '4111-1111',
    'accessToken': 'abc',
    'age': 'forty',
  };
  print('rules: ${Urdume.redactKeys}');
  for (final String key in data.keys) {
    try {
      data.get<int>(key).required;
    } on UrdumeException catch (e) {
      print(
        '$key: ${e.message.endsWith('(value hidden)') ? 'hidden' : 'shown'}',
      );
    }
  }
  Urdume.redactKeys.clear();
  Urdume.redactValues = false;
  Urdume.reset();
  print('after reset: ${Urdume.redactKeys.length} ${Urdume.redactValues}');
}
