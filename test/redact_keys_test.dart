import 'package:test/test.dart';
import 'package:urdume/urdume.dart';

final class Money {
  const Money(this.cents);
  final int cents;
}

final class Card {
  const Card(this.number);

  factory Card.fromJson(Map<String, dynamic> json) =>
      Card(json.get<int>('number').required);

  final int number;
}

final class User {
  const User(this.email, this.age);

  factory User.fromJson(Map<String, dynamic> json) =>
      User(json.get<int>('email').required, json.get<int>('age').required);

  final int email;
  final int age;
}

/// The message of the exception `read` throws.
String messageOf(Object? Function() read) {
  try {
    read();
  } on UrdumeException catch (e) {
    return e.message;
  }
  fail('expected an UrdumeException');
}

/// The exception `read` throws, as text: path, message and hint.
String errorOf(Object? Function() read) {
  try {
    read();
  } on UrdumeException catch (e) {
    return e.toString();
  }
  fail('expected an UrdumeException');
}

const String hidden = '(value hidden)';

void main() {
  setUp(() {
    Urdume.reset();
    Urdume.redactKeys = [
      RedactKey('email'),
      RedactKey('card'),
      RedactKey('cards'),
    ];
  });
  tearDown(Urdume.reset);

  final Map<String, dynamic> data = {
    'email': 'jane@example.com',
    'emails': 'jane@example.com, joe@example.com',
    'Email': 'JANE@EXAMPLE.COM',
    'age': 'forty',
    'price': 4.9,
    'user': {'email': 'jane@example.com', 'phone': '555-0100'},
    'prefs': {'theme': 'dark'},
    'users': [
      {'email': 'jane@example.com', 'age': 40},
    ],
    'people': [
      {'email': 7, 'age': 'forty'},
    ],
    'card': {
      'number': '4111-1111',
      'cvv': 4.9,
      'holder': {'name': 'Jane Roe'},
    },
    'cards': [
      {'number': '4111-1111'},
    ],
  };

  group('the list of keys', () {
    test('is empty by default, and reset empties it again', () {
      Urdume.reset();
      expect(Urdume.redactKeys, isEmpty);
      Urdume.redactKeys = [RedactKey('email')];
      Urdume.reset();
      expect(Urdume.redactKeys, isEmpty);
    });

    test('can be changed in place, without changing the default', () {
      Urdume.reset();
      Urdume.redactKeys.add(RedactKey('age'));
      expect(
        messageOf(() => data.get<int>('age').required),
        'expected int, got String $hidden',
      );
      Urdume.reset();
      expect(Urdume.redactKeys, isEmpty);
      expect(
        messageOf(() => data.get<int>('age').required),
        'expected int, got String `forty`',
      );
    });

    test('follows the list it was given, changed later', () {
      final List<RedactKey> mine = <RedactKey>[];
      Urdume.redactKeys = mine;
      expect(
        messageOf(() => data.get<int>('age').required),
        'expected int, got String `forty`',
      );
      mine.add(RedactKey('age'));
      expect(
        messageOf(() => data.get<int>('age').required),
        'expected int, got String $hidden',
      );
      mine.clear();
      expect(
        messageOf(() => data.get<int>('age').required),
        'expected int, got String `forty`',
      );
    });

    test('with no keys, nothing is hidden', () {
      Urdume.reset();
      expect(
        messageOf(() => data.get<int>('email').required),
        'expected int, got String `jane@example.com`',
      );
      expect(messageOf(() => data.get<int>('user').required), contains('jane'));
    });
  });

  group('a read through a listed key hides its value', () {
    test('the key itself, and only that key', () {
      expect(
        messageOf(() => data.get<int>('email').required),
        'expected int, got String $hidden',
      );
      expect(
        messageOf(() => data.get<int>('age').required),
        'expected int, got String `forty`',
      );
    });

    test('a plain rule picks that key, in any case, and no other', () {
      expect(
        messageOf(() => data.get<int>('emails').required),
        contains('joe@example.com'),
      );
      expect(
        messageOf(() => data.get<int>('Email').required),
        'expected int, got String $hidden',
      );
    });

    test('at any depth, with get, at and getPath', () {
      for (final String Function() message in <String Function()>[
        () => messageOf(() => data.get('user').get<int>('email').required),
        () => messageOf(() => data.getPath<int>('user.email').required),
        () => messageOf(() => data.getPath<int>('users[0].email').required),
        () =>
            messageOf(() => data.get('users').at(0).get<int>('email').required),
        () => messageOf(
          () => UrdumeValue<dynamic>(data).getPath<int>('user.email').required,
        ),
        () => messageOf(() => data.getAny<int>(['mail', 'email']).required),
        () => messageOf(() => data.get<int>('email').optional),
      ]) {
        expect(message(), 'expected int, got String $hidden');
      }
    });

    test('everything below it too', () {
      for (final String Function() message in <String Function()>[
        () => messageOf(() => data.get('card').get<int>('number').required),
        () => messageOf(() => data.getPath<int>('card.number').required),
        () => messageOf(() => data.getPath<int>('card.holder.name').required),
        () => messageOf(() => data.getPath<int>('cards[0].number').required),
        () => messageOf(
          () => data.get('cards').at(0).get<int>('number').required,
        ),
        () => messageOf(
          () => data.getPath('card.holder').get<int>('name').required,
        ),
        () => messageOf(
          () => data.get('card').getPath<int>('holder.name').required,
        ),
      ]) {
        expect(message(), 'expected int, got String $hidden');
      }
    });

    test('the keys around a missing value are counted, not listed', () {
      expect(
        messageOf(() => data.get('card').get<int>('pin').required),
        'is missing, expected int (no key "pin" in card, which has 3 keys)',
      );
      expect(
        messageOf(() => data.getPath<int>('card.holder.age').required),
        'is missing, expected int '
        '(no key "age" in card.holder, which has 1 key)',
      );
      // Not under a listed key: the names of the keys stay.
      expect(
        messageOf(() => data.get('user').get<int>('name').required),
        'is missing, expected int '
        '(no key "name" in user, which has "email", "phone")',
      );
    });

    test('the other shapes of message', () {
      expect(
        messageOf(() => data.get('email').items<int>().required),
        'expected a JSON array, got String $hidden',
      );
      expect(
        messageOf(() => data.get('age').items<int>().required),
        'expected a JSON array, got String `forty`',
      );
      expect(
        messageOf(() => data.get('card').get<int>('cvv').onlyInt.required),
        'expected int, got double $hidden (has a fractional part)',
      );
      expect(
        messageOf(() => data.get<int>('price').onlyInt.required),
        'expected int, got double `4.9` (has a fractional part)',
      );
      expect(
        messageOf(
          () =>
              data.get<String>('email').parse(int.tryParse).to<int>().required,
        ),
        'could not be parsed into int',
      );
      expect(
        messageOf(() => data.get('email').where((_) => false).required),
        'failed validation',
      );
      expect(
        messageOf(
          () => data.get('email').to<int>().where((_) => true).required,
        ),
        'expected int, got String $hidden',
      );
    });
  });

  group('rules', () {
    String at(String key) => messageOf(() => data.get<int>(key).required);
    List<bool> hides(List<RedactKey> rules) {
      Urdume.redactKeys = rules;
      return <String>[
        'email',
        'emails',
        'Email',
        'age',
      ].map((key) => at(key).endsWith(hidden)).toList();
    }

    test('ignore case unless told not to', () {
      expect(hides([RedactKey('EMAIL')]), [true, false, true, false]);
      expect(hides([RedactKey.contains('MAIL')]), [true, true, true, false]);
      expect(hides([RedactKey.startsWith('EM')]), [true, true, true, false]);
      expect(hides([RedactKey.endsWith('AILS')]), [false, true, false, false]);
      expect(hides([RedactKey.regex('^E.*L\$')]), [true, false, true, false]);
    });

    test('with ignoreCase off, case counts', () {
      expect(hides([RedactKey('email', ignoreCase: false)]), [
        true,
        false,
        false,
        false,
      ]);
      expect(hides([RedactKey.contains('em', ignoreCase: false)]), [
        true,
        true,
        false,
        false,
      ]);
      expect(hides([RedactKey.startsWith('E', ignoreCase: false)]), [
        false,
        false,
        true,
        false,
      ]);
      expect(hides([RedactKey.endsWith('ail', ignoreCase: false)]), [
        true,
        false,
        true,
        false,
      ]);
      expect(hides([RedactKey.regex('^e', ignoreCase: false)]), [
        true,
        true,
        false,
        false,
      ]);
    });

    test('regex finds a match anywhere in the key', () {
      expect(hides([RedactKey.regex('mail')]), [true, true, true, false]);
      expect(hides([RedactKey.regex(r'^(age|emails)$')]), [
        false,
        true,
        false,
        true,
      ]);
    });

    test('an invalid regex hides the value', () {
      expect(hides([RedactKey.regex('(')]), [true, true, true, true]);
      expect(hides([RedactKey.regex('(', ignoreCase: false)]), [
        true,
        true,
        true,
        true,
      ]);
    });

    test('where, and a test that throws hides the value', () {
      expect(hides([RedactKey.where((key) => key.length == 3)]), [
        false,
        false,
        false,
        true,
      ]);
      expect(
        hides([RedactKey.where((key) => throw const FormatException('oops'))]),
        [true, true, true, true],
      );
    });

    test('any rule of the list is enough, below it and in previews too', () {
      Urdume.redactKeys = [RedactKey('nope'), RedactKey.endsWith('mail')];
      expect(at('email'), endsWith(hidden));
      expect(at('user'), endsWith(hidden));
      expect(
        messageOf(() => data.getPath<int>('user.email').required),
        'expected int, got String $hidden',
      );
      Urdume.redactKeys = [RedactKey.startsWith('car')];
      expect(
        messageOf(() => data.getPath<int>('cards[0].number').required),
        'expected int, got String $hidden',
      );
      expect(at('age'), isNot(endsWith(hidden)));
    });

    test('matches and toString', () {
      expect(const RedactKey('a').matches('A'), isTrue);
      expect(const RedactKey('a').matches('ab'), isFalse);
      expect(const RedactKey.contains('b').matches('abc'), isTrue);
      expect(RedactKey.where((key) => key.isEmpty).matches(''), isTrue);
      expect(
        <RedactKey>[
          const RedactKey('a'),
          const RedactKey('a', ignoreCase: false),
          const RedactKey.contains('a'),
          const RedactKey.startsWith('a', ignoreCase: false),
          const RedactKey.endsWith('a'),
          const RedactKey.regex('a+'),
          RedactKey.where((key) => true),
        ].join(' '),
        'RedactKey("a") RedactKey("a", ignoreCase: false) '
        'RedactKey.contains("a") '
        'RedactKey.startsWith("a", ignoreCase: false) '
        'RedactKey.endsWith("a") RedactKey.regex("a+") RedactKey.where',
      );
    });
  });

  group('the preview of an object or list that holds a listed key', () {
    test('is hidden', () {
      for (final String key in <String>['user', 'users']) {
        final String message = messageOf(() => data.get<int>(key).required);
        expect(message, endsWith(hidden), reason: key);
        expect(message, isNot(contains('jane')), reason: key);
      }
      expect(
        messageOf(() => data.get('user').items<int>().required),
        allOf(startsWith('expected a JSON array, got '), endsWith(hidden)),
      );
    });

    test('is kept when it holds none', () {
      expect(
        messageOf(() => data.get<int>('prefs').required),
        endsWith('`{theme: dark}`'),
      );
      expect(
        messageOf(() => UrdumeValue<int>(<Object?>[1, 'two', null]).required),
        endsWith('`[1, two, null]`'),
      );
    });

    test('is kept when the key is past the part that is shown', () {
      final Map<String, dynamic> wide = <String, dynamic>{
        for (int i = 0; i < 80; i++) 'k$i': i,
        'email': 'jane@example.com',
      };
      final List<dynamic> long = <dynamic>[
        for (int i = 0; i < 80; i++) i,
        {'email': 'jane@example.com'},
      ];
      for (final Object value in <Object>[wide, long]) {
        final String message = messageOf(
          () => UrdumeValue<int>(value).required,
        );
        expect(message, endsWith('…`'));
        expect(message, isNot(contains('jane')));
      }
    });

    test('is hidden however deep the key is, within the part shown', () {
      final Object deep = <dynamic>[
        1,
        <dynamic>[
          {
            'a': {'email': 'jane@example.com'},
          },
        ],
      ];
      final String message = messageOf(() => UrdumeValue<int>(deep).required);
      expect(message, endsWith(hidden));
      expect(message, isNot(contains('jane')));
    });

    test('is hidden for an iterable that is not a list', () {
      // It prints its last items right after the first ones, so a key far
      // from the start would still be shown.
      final Iterable<Object?> lazy = Iterable<Object?>.generate(
        70,
        (int i) => i < 69
            ? i
            : {'email': 'jane@example.com', 'name': 'Jane Roe Example'},
      );
      for (final Object value in <Object>[
        lazy,
        <String, dynamic>{'all': lazy},
        <int>{1, 2, 3},
      ]) {
        final String message = messageOf(
          () => UrdumeValue<int>(value).required,
        );
        expect(message, endsWith(hidden));
        expect(message, isNot(contains('jane')));
      }
      Urdume.redactKeys = [];
      expect(
        messageOf(() => UrdumeValue<int>(lazy).required),
        contains('jane@example.com'),
      );
    });

    test('a structure that contains itself does not hang', () {
      final Map<String, dynamic> loop = <String, dynamic>{};
      loop['self'] = loop;
      expect(
        messageOf(() => UrdumeValue<int>(loop).required),
        endsWith('`{self: {...}}`'),
      );
    });
  });

  group('models', () {
    setUp(() {
      Urdume.registerModel(Card.fromJson);
      Urdume.registerModel(User.fromJson);
    });

    test('read from under a listed key hide what their fromJson reads', () {
      expect(
        errorOf(() => data.get<Card>('card').required),
        'UrdumeException at card.number: expected int, got String $hidden',
      );
      expect(
        errorOf(() => data.get<List<Card>>('cards').required),
        'UrdumeException at cards[0].number: '
        'expected int, got String $hidden',
      );
    });

    test('hide a listed field wherever the model is', () {
      expect(
        errorOf(() => data.get<User>('user').required),
        'UrdumeException at user.email: expected int, got String $hidden',
      );
      expect(
        errorOf(() => data.get<List<User>>('users').required),
        'UrdumeException at users[0].email: '
        'expected int, got String $hidden',
      );
      // `email` reads fine here, so the field that fails is not a listed one.
      expect(
        errorOf(() => data.get<List<User>>('people').required),
        'UrdumeException at people[0].age: expected int, got String `forty`',
      );
    });
  });

  group('text written by other code is left out', () {
    test('what a converter threw', () {
      Urdume.register<Money>(
        (raw) => throw FormatException('bad money: $raw'),
        name: 'Money',
      );
      expect(
        messageOf(() => data.get<Money>('age').required),
        'expected Money, got String `forty`, threw ${const FormatException().runtimeType}',
      );
      Urdume.redactKeys = [];
      expect(
        messageOf(() => data.get<Money>('age').required),
        'expected Money, got String `forty`, '
        'threw FormatException: bad money: forty',
      );
    });

    test('what a reader threw', () {
      final List<UrdumeFailure> failures = <UrdumeFailure>[];
      Urdume.onFailure = failures.add;
      data
          .get('prefs')
          .entries<String>((v) => throw FormatException('bad ${v.raw}'));
      expect(
        failures.single.error.message,
        'skipped, the reader threw ${const FormatException().runtimeType}',
      );
    });

    test('the reason of invalid JSON', () {
      for (final String body in <String>['jane@example.com', '{"a": 1,}', '']) {
        expect(
          messageOf(() => body.decode.get<String>('a').required),
          matches(RegExp(r'^invalid JSON( \(offset \d+\))?$')),
          reason: body,
        );
      }
      Urdume.redactKeys = [];
      expect(
        messageOf(() => '{"a": 1,}'.decode.required),
        startsWith('invalid JSON: '),
      );
    });
  });

  group('the observer', () {
    late List<UrdumeFailure> failures;

    setUp(() {
      failures = <UrdumeFailure>[];
      Urdume.onFailure = failures.add;
    });

    test('still gets the raw value', () {
      data.get<int>('email').orNull;
      expect(failures.single.raw, 'jane@example.com');
      expect(failures.single.error.message, 'expected int, got String $hidden');
      expect(failures.single.toString(), isNot(contains('jane')));
    });

    test('gets hidden messages for the elements that were skipped', () {
      data.get('user').entries<int>();
      expect(failures.map((f) => '${f.path}: ${f.error.message}'), [
        'user.email: expected int, got String $hidden',
        'user.phone: expected int, got String `555-0100`',
      ]);
    });

    test('gets hidden messages from a reader that reads on its own', () {
      // The reader leaves the path behind: `Card.fromJson` only knows
      // `number`, not that it is under `cards`.
      Card? onItsOwn(UrdumeValue<dynamic> v) =>
          Card.fromJson(v.raw as Map<String, dynamic>);
      data.get('cards').items<Card>(onItsOwn);
      expect(failures.single.error.message, 'expected int, got String $hidden');
      failures.clear();
      Urdume.redactKeys = [RedactKey('email')];
      data.get('cards').items<Card>(onItsOwn);
      expect(
        failures.single.error.message,
        'expected int, got String `4111-1111`',
      );
    });
  });

  test('with redactValues on, every value is hidden anyway', () {
    Urdume.redactValues = true;
    expect(
      messageOf(() => data.get<int>('age').required),
      'expected int, got String $hidden',
    );
    expect(
      messageOf(() => data.get('user').get<int>('name').required),
      'is missing, expected int (no key "name" in user, which has 2 keys)',
    );
  });
}
