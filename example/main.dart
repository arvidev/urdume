// Run with: dart run example/main.dart
//
// A tour of urdume, from the simplest reads to models, collections, errors,
// privacy, failure monitoring and the context. Every comment shows what the
// line prints.
import 'dart:convert';
import 'dart:typed_data';

import 'package:urdume/urdume.dart';

// ── Your types ──────────────────────────────────────────────────────────────

enum Role { admin, member }

enum Status {
  active(1),
  blocked(2);

  const Status(this.code);

  final int code;
}

enum Plan {
  free('P0'),
  pro('P1');

  const Plan(this.code);

  final String code;
}

/// A wrapper type: read it with `parse`, never `register` it.
extension type const UserId(int value) {}

final class Money {
  const Money(this.cents);

  final int cents;

  @override
  String toString() => '\$${(cents / 100).toStringAsFixed(2)}';
}

final class Address {
  const Address({required this.city, this.zip});

  factory Address.fromJson(Map<String, dynamic> json) => Address(
    city: json.get<String>('city').required,
    zip: json.get<String>('zip').orNull,
  );

  final String city;
  final String? zip;

  @override
  String toString() => 'Address($city, ${zip ?? '-'})';
}

final class User {
  const User({
    required this.name,
    required this.age,
    required this.role,
    this.plan,
    this.address,
  });

  /// A plain `fromJson`: no code generation, no casts.
  factory User.fromJson(Map<String, dynamic> json) => User(
    name: json.getAny<String>(['name', 'first_name']).required,
    age: json.get<int>('age').or(0),
    role: json.get<Role>('role').or(Role.member),
    plan: json.get<Plan>('plan').optional,
    address: json.get<Address>('address').orNull,
  );

  final String name;
  final int age;
  final Role role;
  final Plan? plan;
  final Address? address;

  @override
  String toString() => 'User($name, $age, ${role.name}, ${plan?.name})';
}

// ── The JSON ────────────────────────────────────────────────────────────────

const String response = '''
{
  "id": "42", "title": "Urdume Team", "active": "TRUE", "rating": "4.5", "price": 1999, "discount": -5,
  "createdAt": "2026-11-27T10:00:00Z", "updatedAt": 1795773600000, "site": " https://dart.dev ",
  "modifiedAt": "Fri, 27 Nov 2026 10:00:00 GMT", "weight": 2.5, "expiresAt": 1795773600, "nickname": "  ", "byId": {"7": "Ana", "9": "Bia", "x": "?"},
  "tags": ["dart", "json", 3], "ids": [1, "2", "x", 4], "matrix": [[1, 2], [3, "4"]],
  "labels": ["new", "hot", "new"], "bigId": "12345678901234567890", "flag": "0", "nickname": null,
  "status": 2, "statusText": "1", "teams": {"core": [{"name": "Ana"}], "docs": [{"name": "Bia", "age": 25}]},
  "owner": {"name": "Ana", "age": 30, "role": "ADMIN", "plan": "P1", "address": {"city": "Rio", "zip": "20000-000"}},
  "members": [{"name": "Bia", "role": "member"}, {"age": 3}, {"first_name": "Caio", "age": "41"}],
  "scores": {"ana": 10, "bia": "20", "caio": "n/a"},
  "settings": {"theme": "dark", "beta": 1, "limits": {"daily": "100"}}
}
''';

Future<void> main() async {
  // Register your types once, at app start. `name:` is the name messages
  // use, also in release web builds, where class names are minified.
  Urdume.registerEnum(Role.values, caseSensitive: false); // "ADMIN" works
  Urdume.registerEnum(Plan.values, by: (plan) => plan.code); // "P1" -> pro
  Urdume.registerEnum(Status.values, by: (s) => s.code); // 2 or "2"
  Urdume.registerModel(Address.fromJson, name: 'Address');
  Urdume.registerModel(User.fromJson, name: 'User');
  Urdume.register<Money>((raw) => raw is int ? Money(raw) : null);

  // Decode once and keep the root. `.decode` never throws.
  final UrdumeValue<dynamic> root = response.decode;

  decoding();
  basics(root);
  conversions(root);
  navigation(root);
  transforms(root);
  collections(root);
  models(root);
  errors(root);
  privacy(root);
  monitoring(root);
  context();
  await isolated();
}

/// 0. Decode from a String or straight from bytes. Invalid JSON never throws.
void decoding() {
  section('0. Decoding');
  show(
    "response.decodeJson().get<String>('title').orNull",
    response.decodeJson().get<String>('title').orNull,
  );
  final Uint8List bytes = Uint8List.fromList(utf8.encode(response));
  show(
    "bytes.decode.get<String>('title').orNull",
    bytes.decode.get<String>('title').orNull,
    'decoded straight from UTF-8 bytes',
  );
  show(
    """'{"a": '.decode.get<int>('a').orNull""",
    '{"a": '.decode.get<int>('a').orNull,
    'invalid JSON reads as empty',
  );
  try {
    response.decodeJson(source: 'GET /team').get<int>('title').required;
  } on UrdumeException catch (e) {
    show(
      'decodeJson(source: ...) then a bad read',
      e,
      'labeled with its source',
    );
  }
}

/// 1. Pick a terminal for each field.
void basics(UrdumeValue<dynamic> root) {
  section('1. Basics');
  show("get<String>('title').orNull", root.get<String>('title').orNull);
  show(
    "get<String>('subtitle').orNull",
    root.get<String>('subtitle').orNull,
    'no such key',
  );
  show("get<String>('subtitle').or('-')", root.get<String>('subtitle').or('-'));
  show(
    "get<DateTime>('seenAt').orElse(...)",
    root.get<DateTime>('seenAt').orElse(() => DateTime.utc(2026)),
    'the fallback only runs when needed',
  );
  show("get<String>('title').required", root.get<String>('title').required);
  show("get<int>('discount').optional", root.get<int>('discount').optional);
  show(
    "get<int>('missing').optional",
    root.get<int>('missing').optional,
    'absent is fine for optional',
  );
  show(
    "get('nickname').isAbsent",
    root.get('nickname').isAbsent,
    'the key is there, as null',
  );
  show("get('missing').isAbsent", root.get('missing').isAbsent);
}

/// 2. Lenient conversions for sloppy APIs.
void conversions(UrdumeValue<dynamic> root) {
  section('2. Conversions');
  show("get<int>('id')", root.get<int>('id').required, 'from "42"');
  show("get<bool>('active')", root.get<bool>('active').required, 'from "TRUE"');
  show(
    "get<double>('rating')",
    root.get<double>('rating').required,
    'from "4.5"',
  );
  show("get<String>('price')", root.get<String>('price').required, 'from 1999');
  show(
    "get<DateTime>('createdAt')",
    root.get<DateTime>('createdAt').required,
    'ISO 8601',
  );
  show(
    "get<DateTime>('updatedAt')",
    root.get<DateTime>('updatedAt').required,
    'epoch milliseconds',
  );
  show(
    "get<DateTime>('modifiedAt')",
    root.get<DateTime>('modifiedAt').required,
    'HTTP date',
  );
  show("get<Uri>('site').host", root.get<Uri>('site').required.host, 'trimmed');
  show(
    "get('settings').get<bool>('beta')",
    root.get('settings').get<bool>('beta').required,
    'from 1',
  );
  show("get<bool>('flag')", root.get<bool>('flag').required, 'from "0"');
  show("get<BigInt>('bigId')", root.get<BigInt>('bigId').required);
  show(
    "get<int>('title').orNull",
    root.get<int>('title').orNull,
    '"Urdume Team" is not an int',
  );
  show(
    "get<int>('weight').orNull",
    root.get<int>('weight').orNull,
    '2.5 is not an int',
  );
  show(
    "get<double>('weight').truncated",
    root.get<double>('weight').truncated.required,
    'drops the decimals on purpose',
  );
  show(
    "get<double>('weight').rounded",
    root.get<double>('weight').rounded.required,
    'halves away from zero',
  );
  show(
    "get<DateTime>('expiresAt').fromSeconds",
    root.get<DateTime>('expiresAt').fromSeconds.required,
    'epoch seconds',
  );
  show(
    "get<String>('nickname').blankAsNull.or('-')",
    root.get<String>('nickname').blankAsNull.or('-'),
    '"  " reads as null',
  );
}

/// 3. Walk nested objects and lists.
void navigation(UrdumeValue<dynamic> root) {
  section('3. Navigation');
  show(
    "get('owner').get<String>('name')",
    root.get('owner').get<String>('name').required,
  );
  show(
    "get('owner').get('address').get<String>('city')",
    root.get('owner').get('address').get<String>('city').required,
  );
  show(
    "get('members').at(2).get<int>('age')",
    root.get('members').at(2).get<int>('age').required,
  );
  show(
    "get('matrix').at(1).at<int>(1)",
    root.get('matrix').at(1).at<int>(1).required,
  );
  show(
    "get('members').at(9).get<String>('name').orNull",
    root.get('members').at(9).get<String>('name').orNull,
    'no index 9',
  );
  show(
    "get('members').at(2).getAny<String>(['name', 'first_name'])",
    root.get('members').at(2).getAny<String>(['name', 'first_name']).required,
  );

  // A whole path at once, in the format error messages use.
  show(
    "getPath<String>('owner.address.city')",
    root.getPath<String>('owner.address.city').required,
  );
  show(
    "getPath<int>('matrix[1][1]')",
    root.getPath<int>('matrix[1][1]').required,
  );
  show(
    "get<String>('settings.theme').orNull",
    root.get<String>('settings.theme').orNull,
    'get takes one key, not a path',
  );

  final UrdumeValue<int> daily = root.getPath<int>('settings.limits.daily');
  show('daily.path', daily.path);
  show('daily.key', daily.key);
  show('daily.raw', daily.raw, 'the raw String "100"');
  show('daily.required', daily.required, 'the int');
  show(
    'daily.to<String>().required.length',
    daily.to<String>().required.length,
  );
}

/// 4. Parse into your own values and validate.
void transforms(UrdumeValue<dynamic> root) {
  section('4. Transforms');
  show(
    "get<int>('price').parse((cents) => cents / 100)",
    root.get<int>('price').parse((cents) => cents / 100).required,
  );
  show(
    "get<int>('id').parse(UserId.new).value",
    root.get<int>('id').parse(UserId.new).required.value,
  );
  show(
    "get<int>('discount').where((d) => d >= 0).or(0)",
    root.get<int>('discount').where((d) => d >= 0).or(0),
    '-5 is rejected',
  );
  show(
    "get('settings').get<String>('theme').where(...).parse(...)",
    root
        .get('settings')
        .get<String>('theme')
        .where((t) => const ['light', 'dark'].contains(t))
        .parse((t) => t.toUpperCase())
        .required,
  );
}

/// 5. Lists, sets and maps: strict or forgiving.
void collections(UrdumeValue<dynamic> root) {
  section('5. Collections');
  show(
    "get<List<int>>('ids').orNull",
    root.get<List<int>>('ids').orNull,
    '"x" breaks the whole list',
  );
  show(
    "get('ids').items<int>()",
    root.get('ids').items<int>().required,
    'skips "x"',
  );
  show("get<List<String>>('tags')", root.get<List<String>>('tags').required);
  show(
    "get('scores').entries<int>()",
    root.get('scores').entries<int>().required,
    'skips "n/a"',
  );
  show(
    "get('byId').mapOf<int, String>()",
    root.get('byId').mapOf<int, String>().required,
    'keys converted, "x" skipped',
  );
  show(
    "get('matrix').items((row) => row.items<int>().orNull)",
    root.get('matrix').items((row) => row.items<int>().orNull).required,
  );
  show(
    "get('members').items((m) => m.get<String>('name').orNull)",
    root.get('members').items((m) => m.get<String>('name').orNull).required,
  );
  show(
    "get('ids').itemsWhere<int>((i) => i.to<int>().orNull != 2)",
    root.get('ids').itemsWhere<int>((i) => i.to<int>().orNull != 2).required,
    'filtered out, not a failure',
  );
  show(
    "get<Set<String>>('labels')",
    root.get<Set<String>>('labels').required,
    'repeated items kept once',
  );
  show(
    "get<List<List<int>>>('matrix')",
    root.get<List<List<int>>>('matrix').required,
  );
}

/// 6. Models, enums and custom types, like built-ins.
void models(UrdumeValue<dynamic> root) {
  section('6. Models');
  final User owner = root.get<User>('owner').required;
  show("get<User>('owner')", owner);
  show('owner.address', owner.address);
  show(
    "get('owner').get<Role>('role')",
    root.get('owner').get<Role>('role').required,
    'from "ADMIN"',
  );
  show("get<Money>('price')", root.get<Money>('price').required);
  show("get<Status>('status')", root.get<Status>('status').required, 'from 2');
  show(
    "get<Status>('statusText')",
    root.get<Status>('statusText').required,
    'from "1"',
  );
  show(
    "get<Map<String, List<User>>>('teams')",
    root.get<Map<String, List<User>>>('teams').required,
  );
  show(
    "get<List<User>>('members').orNull",
    root.get<List<User>>('members').orNull,
    'members[1] has no name',
  );
  show(
    "get('members').items<User>()",
    root.get('members').items<User>().required,
  );
}

/// 7. Errors say where, why and what to do.
void errors(UrdumeValue<dynamic> root) {
  section('7. Errors');
  attempt(
    "getPath<String>('owner.phone.number').required",
    () => root.getPath<String>('owner.phone.number').required,
  );
  attempt(
    "getPath<String>('members[5].name').optional",
    () => root.getPath<String>('members[5].name').optional,
  );
  attempt(
    "getPath<int>('members[5].age').required",
    () => root.getPath<int>('members[5].age').required,
  );
  attempt("get<int>('title').required", () => root.get<int>('title').required);
  attempt(
    "get('scores').get<int>('caio').optional",
    () => root.get('scores').get<int>('caio').optional,
  );
  attempt(
    "get<List<User>>('members').required",
    () => root.get<List<User>>('members').required,
  );
  attempt(
    "get<int>('discount').where((d) => d >= 0).required",
    () => root.get<int>('discount').where((d) => d >= 0).required,
  );
  attempt(
    "get<int>('discount').where(..., reason: 'must not be negative').required",
    () => root
        .get<int>('discount')
        .where((d) => d >= 0, reason: 'must not be negative')
        .required,
  );
  attempt(
    """'{"name": '.decode.get<String>('name').required""",
    () => '{"name": '.decode.get<String>('name').required,
  );
}

/// 8. Keep personal data out of messages that reach logs.
void privacy(UrdumeValue<dynamic> root) {
  section('8. Privacy');
  note('Urdume.redactValues = true: every value is hidden');
  Urdume.redactValues = true;
  attempt("get<int>('title').required", () => root.get<int>('title').required);
  attempt(
    "getPath<int>('owner.phone').required",
    () => root.getPath<int>('owner.phone').required,
  );
  Urdume.redactValues = false;

  note("Urdume.redactKeys = [RedactKey('name'), RedactKey.contains('addr')]");
  Urdume.redactKeys = [RedactKey('name'), RedactKey.contains('addr')];
  attempt(
    "getPath<int>('owner.name').required",
    () => root.getPath<int>('owner.name').required,
  );
  attempt(
    "getPath<int>('owner.address.zip').required",
    () => root.getPath<int>('owner.address.zip').required,
  );
  attempt("get<int>('title').required", () => root.get<int>('title').required);
  Urdume.redactKeys = [];
}

/// 9. See the failures that fallbacks would hide.
void monitoring(UrdumeValue<dynamic> root) {
  section('9. Monitoring');
  Urdume.onFailure = (failure) => result('logged $failure');

  note("get<int>('title').or(0)");
  root.get<int>('title').or(0);

  note("get('ids').items<int>()");
  root.get('ids').items<int>();

  note("get<String>('subtitle').orNull");
  root.get<String>('subtitle').orNull;
  result('nothing logged  (missing is expected)');

  Urdume.onFailure = null;
}

/// 10. Keep a JSON at hand and read it from anywhere, by name.
void context() {
  section('10. Context');
  note("response.decodeInContext('order')");
  response.decodeInContext('order');
  show(
    "Urdume.readContext<String>('order.title')",
    Urdume.readContext<String>('order.title').required,
  );
  show(
    "Urdume.readContext<int>('order.members[2].age')",
    Urdume.readContext<int>('order.members[2].age').required,
  );
  attempt(
    "Urdume.readContext<String>('cart.id').required",
    () => Urdume.readContext<String>('cart.id').required,
  );

  // Removed on its own once this code yields, or now:
  note("Urdume.removeContext('order')");
  Urdume.removeContext('order');
  show(
    "Urdume.readContext<String>('order.title').orNull",
    Urdume.readContext<String>('order.title').orNull,
  );
}

/// 11. Decode a large body without blocking the current isolate.
Future<void> isolated() async {
  section('11. Decoding in another isolate');
  final UrdumeValue<dynamic> root = await response.decodeIsolated();
  show(
    "(await response.decodeIsolated()).get('owner').get<String>('name')",
    root.get('owner').get<String>('name').required,
  );
}

/// Prints [code], then [value] and why it is that, when [why] is given.
void show(String code, Object? value, [String? why]) {
  note(code);
  result('$value${why == null ? '' : '  ($why)'}');
}

/// Prints [code], then what [read] throws, or that it returned.
void attempt(String code, Object? Function() read) {
  note(code);
  try {
    result('${read()}  (no error)');
  } on UrdumeException catch (e) {
    result('throws $e');
  }
}

/// Prints a command that has no result to show.
void note(String code) => print('  command: $code');

/// Prints the result of the last command; other lines line up under it.
void result(String text) =>
    print('  result: ${text.replaceAll('\n', '\n          ')}');

void section(String title) => print('\n── $title ──');
