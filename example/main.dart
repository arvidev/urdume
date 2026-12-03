// Run with: dart run example/main.dart
//
// A tour of urdume, from the simplest reads to models, collections, errors,
// privacy and failure monitoring. Every comment shows what the line prints.
import 'package:urdume/urdume.dart';

// ── Your types ──────────────────────────────────────────────────────────────

enum Role { admin, member }

enum Plan {
  free('P0'),
  pro('P1');

  const Plan(this.code);

  final String code;
}

/// A zero-cost wrapper: read it with `parse`, never `register` it.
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
  "modifiedAt": "Fri, 27 Nov 2026 10:00:00 GMT", "weight": 2.5, "byId": {"7": "Ana", "9": "Bia", "x": "?"},
  "tags": ["dart", "json", 3], "ids": [1, "2", "x", 4], "matrix": [[1, 2], [3, "4"]],
  "owner": {"name": "Ana", "age": 30, "role": "ADMIN", "plan": "P1", "address": {"city": "Rio", "zip": "20000-000"}},
  "members": [{"name": "Bia", "role": "member"}, {"age": 3}, {"first_name": "Caio", "age": "41"}],
  "scores": {"ana": 10, "bia": "20", "caio": "n/a"},
  "settings": {"theme": "dark", "beta": 1, "limits": {"daily": "100"}}
}
''';

void main() {
  // Register your types once, at app start.
  Urdume.registerEnum(Role.values, caseSensitive: false); // "ADMIN" works
  Urdume.registerEnum(Plan.values, by: (plan) => plan.code); // "P1" -> pro
  Urdume.registerModel(Address.fromJson);
  Urdume.registerModel(User.fromJson);
  Urdume.register<Money>((raw) => raw is int ? Money(raw) : null);

  // Decode once and keep the root. `.decode` never throws.
  final UrdumeValue<dynamic> root = response.decode;

  basics(root);
  conversions(root);
  navigation(root);
  transforms(root);
  collections(root);
  models(root);
  errors(root);
  privacy(root);
  monitoring(root);
}

/// 1. Pick a terminal for each field.
void basics(UrdumeValue<dynamic> root) {
  section('1. Basics');
  print(root.get<String>('title').orNull); // Urdume Team
  print(root.get<String>('subtitle').orNull); // null
  print(root.get<String>('subtitle').or('-')); // -
  // 2026-01-01 00:00:00.000Z: the fallback only runs when needed
  print(root.get<DateTime>('seenAt').orElse(() => DateTime.utc(2026)));
  print(root.get<String>('title').required); // Urdume Team
  print(root.get<int>('discount').optional); // -5
  print(root.get<int>('missing').optional); // null
}

/// 2. Lenient conversions for sloppy APIs.
void conversions(UrdumeValue<dynamic> root) {
  section('2. Conversions');
  print(root.get<int>('id').required); // 42 (from "42")
  print(root.get<bool>('active').required); // true (from "TRUE")
  print(root.get<double>('rating').required); // 4.5 (from "4.5")
  print(root.get<String>('price').required); // 1999 (from 1999)
  print(root.get<DateTime>('createdAt').required); // 2026-11-27 10:00:00.000Z
  print(root.get<DateTime>('updatedAt').required); // same, from epoch ms
  print(root.get<DateTime>('modifiedAt').required); // same, from an HTTP date
  print(root.get<Uri>('site').required.host); // dart.dev (trimmed)
  print(root.get('settings').get<bool>('beta').required); // true (from 1)
  print(root.get<int>('title').orNull); // null: "Urdume Team" is not an int
  print(root.get<int>('weight').required); // 2 (2.5 truncated, like toInt)
  print(
    root.get<int>('weight').onlyInt.orNull,
  ); // null: onlyInt keeps decimals out
}

/// 3. Walk nested objects and lists.
void navigation(UrdumeValue<dynamic> root) {
  section('3. Navigation');
  print(root.get('owner').get<String>('name').required); // Ana
  print(root.get('owner').get('address').get<String>('city').required); // Rio
  print(root.get('members').at(2).get<int>('age').required); // 41
  print(root.get('matrix').at(1).at<int>(1).required); // 4
  print(root.get('members').at(9).get<String>('name').orNull); // null
  final UrdumeValue<dynamic> caio = root.get('members').at(2);
  print(caio.getAny<String>(['name', 'first_name']).required); // Caio

  // A whole path at once, in the format error messages use.
  print(root.getPath<String>('owner.address.city').required); // Rio
  print(root.getPath<int>('matrix[1][1]').required); // 4
  print(root.get<String>('settings.theme').orNull); // null: get takes one key

  final UrdumeValue<int> daily = root.getPath<int>('settings.limits.daily');
  print(daily.path); // settings.limits.daily
  print(daily.key); // daily
  print(daily.raw); // 100 (the raw String "100")
  print(daily.required); // 100 (the int)
  print(daily.to<String>().required.length); // 3
}

/// 4. Parse into your own values and validate.
void transforms(UrdumeValue<dynamic> root) {
  section('4. Transforms');
  print(root.get<int>('price').parse((cents) => cents / 100).required); // 19.99
  print(root.get<int>('id').parse(UserId.new).required.value); // 42
  print(root.get<int>('discount').where((d) => d >= 0).or(0)); // 0: rejected
  print(
    root
        .get('settings')
        .get<String>('theme')
        .where((t) => const ['light', 'dark'].contains(t))
        .parse((t) => t.toUpperCase())
        .required,
  ); // DARK
}

/// 5. Lists and maps: strict or forgiving.
void collections(UrdumeValue<dynamic> root) {
  section('5. Collections');
  print(root.get<List<int>>('ids').orNull); // null: "x" breaks the whole list
  print(root.get('ids').items<int>().required); // [1, 2, 4]
  print(root.get<List<String>>('tags').required); // [dart, json, 3]
  print(root.get('scores').entries<int>().required); // {ana: 10, bia: 20}
  print(root.get('byId').mapOf<int, String>().required); // {7: Ana, 9: Bia}
  print(
    root.get('matrix').items((row) => row.items<int>().orNull).required,
  ); // [[1, 2], [3, 4]]
  print(
    root.get('members').items((m) => m.get<String>('name').orNull).required,
  ); // [Bia]
}

/// 6. Models, enums and custom types, like built-ins.
void models(UrdumeValue<dynamic> root) {
  section('6. Models');
  final User owner = root.get<User>('owner').required;
  print(owner); // User(Ana, 30, admin, pro)
  print(owner.address); // Address(Rio, 20000-000)
  print(root.get('owner').get<Role>('role').required); // Role.admin
  print(root.get<Money>('price').required); // $19.99
  print(root.get<List<User>>('members').orNull); // null: members[1] has no name
  // [User(Bia, 0, member, null), User(Caio, 41, member, null)]
  print(root.get('members').items<User>().required);
}

/// 7. Errors say where, why and what to do.
void errors(UrdumeValue<dynamic> root) {
  section('7. Errors');
  attempt(() => root.getPath<String>('owner.phone.number').required);
  // UrdumeException at owner.phone.number: is missing, expected String (no key "phone" in owner, which has "name", "age", "role", "plan", "address")
  // Hint: use optional, orNull or or(...) if the value can be absent.

  attempt(() => root.getPath<String>('members[5].name').optional);
  // nothing: optional accepts a missing value

  attempt(() => root.getPath<int>('members[5].age').required);
  // UrdumeException at members[5].age: is missing, expected int (no index 5 in members, which has 3 items)
  // Hint: use optional, orNull or or(...) if the value can be absent.

  attempt(() => root.get<int>('title').required);
  // UrdumeException at title: expected int, got String `Urdume Team`

  attempt(() => root.get('scores').get<int>('caio').optional);
  // UrdumeException at scores.caio: expected int, got String `n/a`

  attempt(() => root.get<List<User>>('members').required);
  // UrdumeException at members[1].name: is missing, expected String (no key "name" in the object, which has "age")
  // Hint: use optional, orNull or or(...) if the value can be absent.

  attempt(() => root.get<int>('discount').where((d) => d >= 0).required);
  // UrdumeException at discount: failed validation

  attempt(() => '{"name": '.decode.get<String>('name').required);
  // UrdumeException at <root>: invalid JSON: Unexpected end of input (offset 9)
}

/// 8. Keep personal data out of messages that reach logs.
void privacy(UrdumeValue<dynamic> root) {
  section('8. Privacy');
  Urdume.redactValues = true; // e.g. kReleaseMode in a Flutter app

  attempt(() => root.get<int>('title').required);
  // UrdumeException at title: expected int, got String (value hidden)

  attempt(() => root.getPath<int>('owner.phone').required);
  // UrdumeException at owner.phone: is missing, expected int (no key "phone" in owner, which has 5 keys)
  // Hint: use optional, orNull or or(...) if the value can be absent.

  Urdume.redactValues = false;
}

/// 9. See the failures that fallbacks would hide.
void monitoring(UrdumeValue<dynamic> root) {
  section('9. Monitoring');
  Urdume.onFailure = (failure) => print('[log] $failure');

  root.get<int>('title').or(0);
  // [log] UrdumeFailure(or) at title: expected int, got String `Urdume Team`

  root.get('ids').items<int>();
  // [log] UrdumeFailure(items) at ids[2]: expected int, got String `x`

  root.get<String>('subtitle').orNull; // missing is expected: nothing logged

  Urdume.onFailure = null;
}

/// Prints the exception thrown by [read].
void attempt(void Function() read) {
  try {
    read();
  } on UrdumeException catch (e) {
    print(e);
  }
}

void section(String title) => print('\n$title');
