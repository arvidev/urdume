import 'dart:collection';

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

final class Directory {
  const Directory(this.ages);

  factory Directory.fromJson(Map<String, dynamic> json) => Directory({
    for (final String email in json.keys)
      email: json.get(email).get<int>('age').required,
  });

  final Map<String, int> ages;
}

final class Cities {
  const Cities(this.byEmail);

  factory Cities.fromJson(Map<String, dynamic> json) => Cities({
    for (final String email in json.keys)
      email: json.get(email).get('address').get<String>('city').required,
  });

  final Map<String, String> byEmail;
}

/// A type whose converter throws an exception built by hand.
final class Opaque {
  const Opaque();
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
        messageOf(() => data.get('card').get<int>('cvv').required),
        'expected int, got double $hidden (use truncated or rounded)',
      );
      expect(
        messageOf(() => data.get<int>('price').required),
        'expected int, got double `4.9` (use truncated or rounded)',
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

    test('compare by value', () {
      // Built at run time, so `const` does not make them the same object.
      String text(String s) => String.fromCharCodes(s.codeUnits);
      bool test(String key) => key.isEmpty;
      bool other(String key) => key.isNotEmpty;

      final RedactKey rule = RedactKey(text('x'));
      expect(rule, RedactKey(text('x')));
      expect(rule.hashCode, RedactKey(text('x')).hashCode);
      expect(
        RedactKey.contains(text('x'), ignoreCase: false, redactChildKeys: true),
        RedactKey.contains(text('x'), ignoreCase: false, redactChildKeys: true),
      );
      expect(rule, isNot(RedactKey.contains(text('x'))));
      expect(rule, isNot(RedactKey(text('y'))));
      expect(rule, isNot(RedactKey(text('x'), ignoreCase: false)));
      expect(rule, isNot(RedactKey(text('x'), redactChildKeys: true)));
      expect(RedactKey.where(test), RedactKey.where(test));
      expect(RedactKey.where(test).hashCode, RedactKey.where(test).hashCode);
      expect(RedactKey.where(test), isNot(RedactKey.where(other)));
      expect(<RedactKey>{rule, RedactKey(text('x'))}, hasLength(1));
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

  group('inside nested maps and lists', () {
    setUp(() => Urdume.registerModel(Card.fromJson, name: 'Card'));

    test('Map<String, int> hides the value under a listed key', () {
      final Map<String, dynamic> data = {
        'wrapper': {'email': 'secret@example.com'},
      };
      expect(
        errorOf(() => data.get<Map<String, int>>('wrapper').required),
        'UrdumeException at wrapper.email: expected int, got String $hidden',
      );
    });

    test('Map<String, Card> hides what the model reads', () {
      final Map<String, dynamic> data = {
        'wrapper': {
          'card': {'number': '4111-1111'},
        },
      };
      expect(
        errorOf(() => data.get<Map<String, Card>>('wrapper').required),
        'UrdumeException at wrapper.card.number: '
        'expected int, got String $hidden',
      );
    });

    test('List<Map<String, int>> and Map<String, List<Card>>', () {
      expect(
        errorOf(
          () => <String, dynamic>{
            'list': [
              {'email': 'secret@example.com'},
            ],
          }.get<List<Map<String, int>>>('list').required,
        ),
        'UrdumeException at list[0].email: expected int, got String $hidden',
      );
      final List<UrdumeFailure> failures = <UrdumeFailure>[];
      Urdume.onFailure = failures.add;
      expect(
        <String, dynamic>{
          'groups': {
            'card': [
              {'number': '4111-9999'},
            ],
          },
        }.get<Map<String, List<Card>>>('groups').orNull,
        isNull,
      );
      expect(failures.single.error.path, 'groups.card[0].number');
      expect(failures.single.error.toString(), isNot(contains('4111')));
    });

    test('a key that is not listed still shows its value', () {
      expect(
        messageOf(
          () => <String, dynamic>{
            'wrapper': {'age': 'forty'},
          }.get<Map<String, int>>('wrapper').required,
        ),
        'expected int, got String `forty`',
      );
    });
  });

  group('inside parse, where and readers', () {
    test('parse reports once, with the inner path, hidden', () {
      final List<UrdumeFailure> failures = <UrdumeFailure>[];
      Urdume.onFailure = failures.add;
      final Map<String, dynamic> data = {
        'card': {'number': '4111-1111'},
      };
      expect(
        data
            .get<Map<String, dynamic>>('card')
            .parse((m) => m.get<int>('number').required)
            .orNull,
        isNull,
      );
      expect(failures, hasLength(1));
      expect(failures.single.operation, UrdumeOperation.orNull);
      expect(
        failures.single.error.toString(),
        'UrdumeException at card.number: expected int, got String $hidden',
      );
    });

    test('where reports once, hidden', () {
      final List<UrdumeFailure> failures = <UrdumeFailure>[];
      Urdume.onFailure = failures.add;
      expect(
        <String, dynamic>{
          'card': {'cvv': 'secret-cvv'},
        }.get<Map<String, dynamic>>('card').where((m) {
          m.get<int>('cvv').orNull;
          return false;
        }).orNull,
        isNull,
      );
      expect(failures, hasLength(1));
      expect(failures.single.error.message, 'failed validation');
    });

    test('a reader hides values also without a listener', () {
      String? caught;
      <String, dynamic>{
        'cards': [
          {'number': '4111-1111'},
        ],
      }.get('cards').items<Card>((item) {
        try {
          return Card.fromJson(item.raw as Map<String, dynamic>);
        } on UrdumeException catch (e) {
          caught = e.toString();
          return null;
        }
      });
      expect(
        caught,
        'UrdumeException at number: expected int, got String $hidden',
      );
    });

    group('a filter hides values also without a listener', () {
      final Map<String, dynamic> data = {
        'cards': [
          {'number': '4111-1111'},
        ],
        'card': {
          '1': {'number': '4111-1111'},
        },
      };
      const String expected =
          'UrdumeException at number: expected int, got String $hidden';

      // A read of the raw map inside the filter: only the filter hides it.
      (bool Function(UrdumeValue<dynamic>), String? Function()) filter() {
        String? caught;
        bool keep(UrdumeValue<dynamic> element) {
          try {
            (element.raw as Map).get<int>('number').required;
          } on UrdumeException catch (e) {
            caught = e.toString();
          }
          return true;
        }

        return (keep, () => caught);
      }

      test('itemsWhere', () {
        final (keep, caught) = filter();
        data.get('cards').itemsWhere<Object>(keep).orNull;
        expect(caught(), expected);
      });

      test('entriesWhere', () {
        final (keep, caught) = filter();
        data.get('card').entriesWhere<Object>(keep).orNull;
        expect(caught(), expected);
      });

      test('mapOfWhere', () {
        final (keep, caught) = filter();
        data.get('card').mapOfWhere<int, Object>(keep).orNull;
        expect(caught(), expected);
      });
    });
  });

  group('previews that cannot be searched', () {
    test('a map or list that throws hides the preview', () {
      for (final Object container in <Object>[
        _ThrowingValues(),
        _ThrowingKeys(),
        _ThrowingList(),
      ]) {
        expect(
          messageOf(() => UrdumeValue<int>(container).required),
          endsWith(hidden),
          reason: '${container.runtimeType}',
        );
      }
    });

    test('a rule that reads JSON while searching does not break it', () {
      Urdume.redactKeys = [
        RedactKey.where((String key) {
          UrdumeValue<int>(<String, dynamic>{'inner': 'x'}).orNull;
          return key == 'secret';
        }),
      ];
      expect(
        messageOf(
          () => UrdumeValue<int>(<String, dynamic>{
            'ok': 1,
            'secret': 'hunter2',
          }).required,
        ),
        'expected int, got Map $hidden',
      );
    });
  });

  group('redactChildKeys', () {
    setUp(() {
      Urdume.redactKeys = [RedactKey('byEmail', redactChildKeys: true)];
    });

    final Map<String, dynamic> data = {
      'byEmail': {
        'jane@example.com': {'age': 'abc'},
      },
      'scores': {'jane@example.com': 'abc'},
    };

    test('writes the keys under the listed key as <redacted>', () {
      expect(
        errorOf(
          () => data
              .get('byEmail')
              .get('jane@example.com')
              .get<int>('age')
              .required,
        ),
        'UrdumeException at byEmail.<redacted>.age: '
        'expected int, got String $hidden',
      );
      expect(
        errorOf(
          () => data.get<Map<String, Map<String, int>>>('byEmail').required,
        ),
        'UrdumeException at byEmail.<redacted>.age: '
        'expected int, got String $hidden',
      );
    });

    test('a missing key is not named either', () {
      expect(
        messageOf(
          () => data
              .get('byEmail')
              .get('john@example.com')
              .get<int>('age')
              .required,
        ),
        'is missing, expected int '
        '(no key "<redacted>" in byEmail, which has 1 key)',
      );
    });

    test('UrdumeFailure.path and key are masked too', () {
      final List<UrdumeFailure> failures = <UrdumeFailure>[];
      Urdume.onFailure = failures.add;
      data.get('byEmail').entries<int>();
      expect(failures.single.path, 'byEmail.<redacted>');
      expect(failures.single.key, '<redacted>');
      failures.clear();
      data.get('byEmail').get<int>('jane@example.com').orNull;
      expect(failures.single.key, '<redacted>');
      expect(failures.single.error.toString(), isNot(contains('jane')));
    });

    test('keys under other objects stay as they are', () {
      expect(
        errorOf(() => data.get('scores').get<int>('jane@example.com').required),
        'UrdumeException at scores.jane@example.com: '
        'expected int, got String `abc`',
      );
    });

    test('UrdumeValue.path keeps the real key', () {
      expect(
        data.get('byEmail').get('jane@example.com').get('age').path,
        'byEmail.jane@example.com.age',
      );
    });

    test('a registered model or parse masks the keys it reads', () {
      Urdume.registerModel(Directory.fromJson);
      const String expected =
          'UrdumeException at byEmail.<redacted>.age: '
          'expected int, got String $hidden';
      expect(errorOf(() => data.get<Directory>('byEmail').required), expected);
      expect(
        errorOf(
          () => data
              .get<Map<String, dynamic>>('byEmail')
              .parse(Directory.fromJson)
              .required,
        ),
        expected,
      );
      expect(
        errorOf(
          () => data
              .get('byEmail')
              .parse<int>(
                (m) =>
                    (m as Map).get('jane@example.com').get<int>('age').required,
              )
              .required,
        ),
        expected,
      );
      // An exception built by hand, at a key of the object.
      expect(
        errorOf(
          () => data
              .get('byEmail')
              .parse<int>(
                (_) => throw const UrdumeException('jane@example.com.age', 'x'),
              )
              .required,
        ),
        'UrdumeException at byEmail.<redacted>.age: x',
      );
    });

    group('read inside a callback on the listed key', () {
      const String json =
          '{"byEmail":{'
          '"jane@example.com":{"age":"x","address":{"city":"Recife"}},'
          '"bob.b@x.org":{"age":3,"address":{}}}}';
      final Matcher noChildKey = isNot(
        anyOf(contains('jane'), contains('bob.b'), contains('nobody')),
      );

      for (final bool listener in <bool>[false, true]) {
        test('writes no child key${listener ? ', with a listener' : ''}', () {
          final List<UrdumeFailure> failures = <UrdumeFailure>[];
          if (listener) Urdume.onFailure = failures.add;
          final UrdumeValue<dynamic> root = json.decode;
          final UrdumeValue<Map<String, dynamic>> byEmail = root
              .get<Map<String, dynamic>>('byEmail');
          final String missingCity = errorOf(
            () => byEmail
                .parse(
                  (m) => m
                      .get('bob.b@x.org')
                      .get('address')
                      .get<String>('city')
                      .required,
                )
                .required,
          );
          expect(missingCity, noChildKey);
          expect(
            missingCity,
            'UrdumeException at byEmail.<redacted>.address.city: '
            'is missing, expected String '
            '(no key "city" in <redacted>.address, which is empty)\n'
            'Hint: use optional, orNull or or(...) if the value can be absent.',
          );
          final String missingKey = errorOf(
            () => byEmail
                .parse((m) => m.get('nobody@x.org').get<int>('age').required)
                .required,
          );
          expect(missingKey, noChildKey);
          expect(
            missingKey,
            startsWith(
              'UrdumeException at byEmail.<redacted>.age: is missing, '
              'expected int (no key "<redacted>" in the object, which has 2 keys)',
            ),
          );
          String? inWhere;
          root.get('byEmail').where((m) {
            try {
              (m as Map)
                  .get('bob.b@x.org')
                  .get('address')
                  .get<String>('city')
                  .required;
            } on UrdumeException catch (e) {
              inWhere = '$e';
            }
            return true;
          }).required;
          expect(inWhere, startsWith('UrdumeException at <redacted>.address'));
          expect(inWhere, noChildKey);
          if (listener) {
            expect(failures, hasLength(2));
            for (final UrdumeFailure failure in failures) {
              expect('$failure ${failure.error}', noChildKey);
            }
          }
        });
      }

      for (final bool listener in <bool>[false, true]) {
        final String label = listener ? ', with a listener' : '';

        test('a model of the whole object writes no child key$label', () {
          Urdume.registerModel(Cities.fromJson);
          final List<UrdumeFailure> failures = <UrdumeFailure>[];
          if (listener) Urdume.onFailure = failures.add;
          final String text = errorOf(
            () => json.decode.get<Cities>('byEmail').required,
          );
          expect(text, noChildKey);
          expect(
            text,
            'UrdumeException at byEmail.<redacted>.address.city: '
            'is missing, expected String '
            '(no key "city" in <redacted>.address, which is empty)\n'
            'Hint: use optional, orNull or or(...) if the value can be absent.',
          );
          if (listener) {
            expect('${failures.single} ${failures.single.error}', noChildKey);
          }
        });

        test('a typed read of the parsed object writes no child key$label', () {
          final List<UrdumeFailure> failures = <UrdumeFailure>[];
          if (listener) Urdume.onFailure = failures.add;
          final String text = errorOf(
            () => json.decode
                .get<Map<String, dynamic>>('byEmail')
                .parse((m) => UrdumeValue<Map<String, int>>(m).required)
                .required,
          );
          expect(text, noChildKey);
          expect(
            text,
            'UrdumeException at byEmail.<redacted>: '
            'expected int, got Map (value hidden)',
          );
          if (listener) {
            expect('${failures.single} ${failures.single.error}', noChildKey);
          }
        });
      }

      test('a converter that throws its own exception is masked too', () {
        Urdume.register<Opaque>(
          (_) => throw const UrdumeException('jane@example.com.age', 'bad'),
        );
        expect(
          errorOf(() => json.decode.get<Opaque>('byEmail').required),
          'UrdumeException at byEmail.<redacted>.age: bad',
        );
      });

      test('a failure reported from inside a callback has a masked key', () {
        final List<UrdumeFailure> failures = <UrdumeFailure>[];
        json.decode.get('byEmail').where((m) {
          // A listener set inside the callback: the read below is reported.
          Urdume.onFailure = failures.add;
          (m as Map).get<int>('jane@example.com').orNull;
          return true;
        }).orNull;
        expect(failures.single.key, '<redacted>');
        expect('${failures.single} ${failures.single.error}', noChildKey);
      });

      test('a read from a part of it keeps its own relative path', () {
        expect(
          () => json.decode
              .get<Map<String, dynamic>>('byEmail')
              .parse(
                (m) => (m['bob.b@x.org'] as Map<String, dynamic>)
                    .get('address')
                    .get<String>('city')
                    .required,
              )
              .required,
          throwsA(
            isA<UrdumeException>().having(
              (e) => e.path,
              'path',
              'byEmail.address.city',
            ),
          ),
        );
      });
    });

    test('the listener gets them masked too', () {
      Urdume.registerModel(Directory.fromJson);
      final List<UrdumeFailure> failures = <UrdumeFailure>[];
      Urdume.onFailure = failures.add;
      data.get<Directory>('byEmail').orNull;
      data
          .get<Map<String, dynamic>>('byEmail')
          .parse(Directory.fromJson)
          .orNull;
      expect(
        () => data.get<Directory>('byEmail').required,
        throwsA(isA<UrdumeException>()),
      );
      expect(failures, hasLength(3));
      for (final UrdumeFailure failure in failures) {
        expect(failure.path, 'byEmail');
        expect(failure.key, 'byEmail');
        expect(failure.error.path, 'byEmail.<redacted>.age');
        expect('$failure ${failure.error}', isNot(contains('jane')));
      }
    });
  });

  group('RedactKey.where runs only while a message is written', () {
    final Map<String, dynamic> data = {
      'n': 1,
      'list': [1, 2],
      'map': {'a': 1},
    };

    void readAll() {
      int read(UrdumeValue<dynamic> e) => e.to<int>().required;
      bool keep(UrdumeValue<dynamic> e) => read(e) > 0;
      data.get<int>('n').where((n) => n > 0).required;
      data.get<int>('n').parse((n) => n + 1).required;
      data.get('list').items<int>(read).required;
      data.get('map').entries<int>(read).required;
      data.get('map').mapOf<String, int>(read).required;
      data.get('list').itemsWhere<int>(keep).required;
      data.get('map').entriesWhere<int>(keep).required;
      data.get('map').mapOfWhere<String, int>(keep).required;
    }

    for (final bool listener in <bool>[false, true]) {
      final String label = listener ? ', with a listener' : '';

      test('not on reads that succeed$label', () {
        int calls = 0;
        Urdume.redactKeys = [
          RedactKey.where((key) {
            calls++;
            return false;
          }),
        ];
        if (listener) Urdume.onFailure = (_) {};
        readAll();
        expect(calls, 0);
      });

      test('so a rule that throws an Error does not break them$label', () {
        Urdume.redactKeys = [RedactKey.where((key) => throw StateError('x'))];
        if (listener) Urdume.onFailure = (_) {};
        expect(readAll, returnsNormally);
      });
    }

    test('and counts the keys around a missing one read inside', () {
      Urdume.redactKeys = [RedactKey('card')];
      final UrdumeValue<dynamic> card =
          '{"card":{"number":"4111111111111111","cvv":"123"}}'.decode.get(
            'card',
          );
      final UrdumeValue<dynamic> cards =
          '{"card":{"main":{"number":"4111111111111111","cvv":"123"}}}'.decode
              .get('card');
      const String expected =
          'UrdumeException at zzz: is missing, expected int '
          '(no key "zzz" in the object, which has 2 keys)';
      final List<String> caught = <String>[];
      // Not through a converter: the message is written right away.
      int read(Object? raw) {
        try {
          (raw as Map<String, dynamic>).get<int>('zzz').required;
        } on UrdumeException catch (e) {
          caught.add('$e'.split('\n').first);
        }
        return 1;
      }

      card.where((m) => read(m) > 0).required;
      card.parse((m) => read(m)).required;
      cards.entries<int>((e) => read(e.raw)).required;
      cards.entriesWhere<Object>((e) => read(e.raw) > 0).required;
      expect(caught, List<String>.filled(4, expected));
    });

    test('and still hides the values of a read inside that fails', () {
      int calls = 0;
      Urdume.redactKeys = [
        RedactKey.where((key) {
          calls++;
          return key == 'card';
        }),
      ];
      String? caught;
      <String, dynamic>{
        'card': {'number': '4111-1111'},
      }.get('card').where((m) {
        try {
          (m as Map).get<int>('number').required;
        } on UrdumeException catch (e) {
          caught = e.toString();
        }
        return true;
      }).required;
      expect(
        caught,
        'UrdumeException at number: expected int, got String $hidden',
      );
      expect(calls, greaterThan(0));
    });
  });
}

final class _ThrowingValues extends MapView<dynamic, dynamic> {
  _ThrowingValues() : super(const <String, Object?>{'a': 1});

  @override
  dynamic operator [](Object? key) => throw const FormatException('boom');
}

final class _ThrowingKeys extends MapBase<dynamic, dynamic> {
  @override
  dynamic operator [](Object? key) => throw const FormatException('boom');

  @override
  void operator []=(dynamic key, dynamic value) {}

  @override
  void clear() {}

  @override
  Iterable<dynamic> get keys => throw const FormatException('boom');

  @override
  dynamic remove(Object? key) => null;
}

final class _ThrowingList extends ListBase<dynamic> {
  @override
  int get length => 2;

  @override
  set length(int value) {}

  @override
  dynamic operator [](int index) => throw const FormatException('boom');

  @override
  void operator []=(int index, dynamic value) {}
}
