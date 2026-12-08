import 'package:test/test.dart';
import 'package:urdume/urdume.dart';

enum Status { active, blocked }

enum Priority {
  low('P3'),
  high('P1');

  const Priority(this.code);

  final String code;
}

final class Money {
  const Money(this.cents);

  final int cents;
}

final class User {
  const User(this.name);

  factory User.fromJson(Map<String, dynamic> json) =>
      User(json.get<String>('name').required);

  final String name;
}

extension type const Cents(int value) {}

void main() {
  setUp(Urdume.reset);
  tearDown(Urdume.reset);

  group('register', () {
    test('covers T, T?, List<T> and List<T>?', () {
      Urdume.register<Money>((raw) => raw is int ? Money(raw) : null);
      expect(UrdumeValue<Money>(5).required.cents, 5);
      expect(UrdumeValue<Money?>(5).required!.cents, 5);
      expect(
        UrdumeValue<List<Money>>(<dynamic>[1, 2]).required.map((m) => m.cents),
        [1, 2],
      );
      expect(UrdumeValue<List<Money>?>(<dynamic>[1]).required, hasLength(1));
      expect(UrdumeValue<Money>('x').orNull, isNull);
    });

    test('the converter never sees null', () {
      Urdume.register<Money>((raw) {
        expect(raw, isNotNull);
        return null;
      });
      expect(UrdumeValue<Money>(null).orNull, isNull);
      expect(UrdumeValue<List<Money>>(<dynamic>[null]).orNull, isNull);
    });

    test('rejects nullable types', () {
      expect(() => Urdume.register<Money?>((raw) => null), throwsArgumentError);
      expect(
        () => Urdume.register<dynamic>((raw) => null),
        throwsArgumentError,
      );
      expect(
        () => Urdume.register<Object?>((raw) => null),
        throwsArgumentError,
      );
    });

    test('refuses to replace a converter unless replace: true', () {
      Urdume.register<Money>((raw) => null);
      expect(() => Urdume.register<Money>((raw) => null), throwsStateError);
      expect(() => Urdume.register<int>((raw) => 0), throwsStateError);
      Urdume.register<Money>((raw) => const Money(1), replace: true);
      expect(UrdumeValue<Money>('anything').required.cents, 1);
    });

    test(
      'catches extension types, which are their representation at runtime',
      () {
        expect(() => Urdume.register<Cents>((raw) => null), throwsStateError);
        expect(UrdumeValue<int>(1999).parse(Cents.new).required.value, 1999);
      },
    );

    test('can override a built-in on purpose', () {
      Urdume.register<bool>((raw) => raw == 'yes' ? true : null, replace: true);
      expect(UrdumeValue<bool>('yes').orNull, isTrue);
      expect(UrdumeValue<bool>('true').orNull, isNull);
      expect(
        UrdumeValue<bool>(true).orNull,
        isTrue,
        reason: 'instances pass through',
      );
      expect(UrdumeValue<List<bool>>(<dynamic>['yes']).orNull, [true]);
    });
  });

  group('registerModel', () {
    setUp(() => Urdume.registerModel(User.fromJson));

    test('reads String-keyed maps of any type', () {
      expect(
        UrdumeValue<User>(<String, dynamic>{'name': 'Ana'}).required.name,
        'Ana',
      );
      expect(
        UrdumeValue<User>(<dynamic, dynamic>{'name': 'Ana'}).required.name,
        'Ana',
      );
      expect(
        UrdumeValue<User>(<String, Object?>{'name': 'Ana'}).required.name,
        'Ana',
      );
    });

    test('rejects maps with non-String keys and non-maps', () {
      expect(UrdumeValue<User>(<dynamic, dynamic>{1: 'Ana'}).orNull, isNull);
      expect(UrdumeValue<User>('Ana').orNull, isNull);
      expect(UrdumeValue<User>(<dynamic>[]).orNull, isNull);
    });

    test('a fromJson that throws reads as invalid', () {
      expect(UrdumeValue<User>(<String, dynamic>{}).orNull, isNull);
      expect(
        UrdumeValue<List<User>>(<dynamic>[
          <String, dynamic>{'name': 'Ana'},
          <String, dynamic>{},
        ]).orNull,
        isNull,
      );
    });

    test('same replace rule as register', () {
      expect(() => Urdume.registerModel(User.fromJson), throwsStateError);
      Urdume.registerModel((json) => const User('fixed'), replace: true);
      expect(UrdumeValue<User>(<String, dynamic>{}).required.name, 'fixed');
    });
  });

  group('registerEnum', () {
    test('matches by name, case-sensitive by default', () {
      Urdume.registerEnum(Status.values);
      expect(UrdumeValue<Status>('blocked').orNull, Status.blocked);
      expect(UrdumeValue<Status>('BLOCKED').orNull, isNull);
      expect(UrdumeValue<Status>(' blocked').orNull, isNull);
      expect(UrdumeValue<Status>(1).orNull, isNull);
      expect(
        UrdumeValue<List<Status>>(<dynamic>['active', 'blocked']).required,
        Status.values,
      );
    });

    test('caseSensitive: false matches any letter case', () {
      Urdume.registerEnum(Status.values, caseSensitive: false);
      expect(UrdumeValue<Status>('BLOCKED').orNull, Status.blocked);
      expect(UrdumeValue<Status>('Active').orNull, Status.active);
    });

    test('by: matches a custom wire key', () {
      Urdume.registerEnum(Priority.values, by: (p) => p.code);
      expect(UrdumeValue<Priority>('P1').orNull, Priority.high);
      expect(UrdumeValue<Priority>('high').orNull, isNull);
      expect(UrdumeValue<Priority>('p1').orNull, isNull);
      Urdume.registerEnum(
        Priority.values,
        by: (p) => p.code,
        caseSensitive: false,
        replace: true,
      );
      expect(UrdumeValue<Priority>('p1').orNull, Priority.high);
    });

    test('by: matches a numeric code against a number or numeric string', () {
      Urdume.registerEnum(
        Status.values,
        by: (s) => s.index + 1,
        name: 'Status',
      );
      expect(UrdumeValue<Status>(1).orNull, Status.active);
      expect(UrdumeValue<Status>(2.0).orNull, Status.blocked);
      expect(UrdumeValue<Status>(3).orNull, isNull);
      expect(UrdumeValue<Status>(1.5).orNull, isNull);
      expect(UrdumeValue<Status>('1').orNull, Status.active);
      expect(UrdumeValue<Status>(' 2 ').orNull, Status.blocked);
      expect(UrdumeValue<Status>('2.0').orNull, Status.blocked);
      expect(UrdumeValue<Status>('3').orNull, isNull);
      expect(UrdumeValue<Status>('0x1').orNull, isNull);
      expect(UrdumeValue<Status>('active').orNull, isNull);
      expect(UrdumeValue<Status>(true).orNull, isNull);
      expect(UrdumeValue<List<Status>>(<dynamic>[2, 1]).required, [
        Status.blocked,
        Status.active,
      ]);
      expect(
        () => UrdumeValue<Status>(7).required,
        throwsA(
          isA<UrdumeException>().having(
            (e) => e.message,
            'message',
            'expected Status, got int `7`',
          ),
        ),
      );
    });

    test('by: mixes text and numeric codes', () {
      Urdume.registerEnum(
        Priority.values,
        by: (p) => p == Priority.low ? 3 : p.code,
        caseSensitive: false,
      );
      expect(UrdumeValue<Priority>(3).orNull, Priority.low);
      expect(UrdumeValue<Priority>('p1').orNull, Priority.high);
      expect(UrdumeValue<Priority>('3').orNull, Priority.low);
      expect(UrdumeValue<Priority>('P3').orNull, isNull);
    });

    test('by: a text code wins over a numeric one for the same string', () {
      Urdume.registerEnum(
        Status.values,
        by: (s) => s == Status.active ? '1' : 1,
      );
      expect(UrdumeValue<Status>('1').orNull, Status.active);
      expect(UrdumeValue<Status>(1).orNull, Status.blocked);
    });

    test('rejects two values with the same key', () {
      expect(
        () => Urdume.registerEnum(Status.values, by: (_) => 1),
        throwsArgumentError,
      );
      expect(
        () => Urdume.registerEnum(
          Status.values,
          by: (s) => s == Status.active ? 1 : 1.0,
        ),
        throwsArgumentError,
      );
      expect(
        () => Urdume.registerEnum(Status.values, by: (_) => 'same'),
        throwsArgumentError,
      );
      expect(
        Urdume.canConvert<Status>(),
        isFalse,
        reason: 'nothing registered on failure',
      );
    });

    test('same replace rule as register', () {
      Urdume.registerEnum(Status.values);
      expect(() => Urdume.registerEnum(Status.values), throwsStateError);
    });
  });

  group('canConvert, unregister and reset', () {
    test('canConvert knows built-ins and registered types', () {
      expect(Urdume.canConvert<int>(), isTrue);
      expect(Urdume.canConvert<int?>(), isTrue);
      expect(Urdume.canConvert<List<int>>(), isTrue);
      expect(Urdume.canConvert<List<int>?>(), isTrue);
      expect(Urdume.canConvert<Map<String, dynamic>>(), isTrue);
      expect(Urdume.canConvert<Money>(), isFalse);
      Urdume.register<Money>((raw) => null);
      expect(Urdume.canConvert<Money>(), isTrue);
    });

    test('unregister removes the whole family and reports what it did', () {
      Urdume.register<Money>((raw) => null);
      expect(Urdume.unregister<Money>(), isTrue);
      expect(Urdume.unregister<Money>(), isFalse);
      expect(Urdume.canConvert<Money?>(), isFalse);
      expect(Urdume.canConvert<List<Money>>(), isFalse);
      expect(Urdume.canConvert<List<Money>?>(), isFalse);
      expect(Urdume.unregister<Duration>(), isFalse);
    });

    test('unregister works for built-ins, reset brings them back', () {
      expect(Urdume.unregister<int>(), isTrue);
      expect(UrdumeValue<int>('12').orNull, isNull);
      expect(
        UrdumeValue<int>(12).orNull,
        12,
        reason: 'instances still pass through',
      );
      Urdume.reset();
      expect(UrdumeValue<int>('12').orNull, 12);
    });

    test('a change takes effect right after a read of the same type', () {
      // The last type converted is remembered; every change forgets it.
      expect(UrdumeValue<Money>(5).orNull, isNull);
      Urdume.register<Money>((raw) => raw is int ? Money(raw) : null);
      expect(UrdumeValue<Money>(5).orNull?.cents, 5);
      expect(UrdumeValue<Money>(6).orNull?.cents, 6);

      Urdume.register<Money>(
        (raw) => raw is int ? Money(raw * 100) : null,
        replace: true,
      );
      expect(UrdumeValue<Money>(5).orNull?.cents, 500);

      expect(Urdume.unregister<Money>(), isTrue);
      expect(UrdumeValue<Money>(5).orNull, isNull);

      expect(UrdumeValue<int>('12').orNull, 12);
      Urdume.register<int>((raw) => -1, replace: true);
      expect(UrdumeValue<int>('12').orNull, -1);
      Urdume.reset();
      expect(UrdumeValue<int>('12').orNull, 12);
    });

    test('types read in turns keep their own converters', () {
      Urdume.register<Money>((raw) => raw is int ? Money(raw) : null);
      for (int i = 0; i < 3; i++) {
        expect(UrdumeValue<int>('7').orNull, 7);
        expect(UrdumeValue<Money>(7).orNull?.cents, 7);
        expect(UrdumeValue<double>('7.5').orNull, 7.5);
        expect(UrdumeValue<Duration>(7).orNull, isNull);
        expect(UrdumeValue<double>(double.nan).orNull, isNull);
        expect(UrdumeValue<Object>(double.nan).orNull, isNaN);
      }
    });

    test('reset drops every custom registration and override', () {
      Urdume.registerEnum(Status.values);
      Urdume.register<bool>((raw) => null, replace: true);
      Urdume.reset();
      expect(Urdume.canConvert<Status>(), isFalse);
      expect(UrdumeValue<bool>('true').orNull, isTrue);
    });
  });

  group('unregister', () {
    test('forgets the name given at registration', () {
      Urdume.register<Money>((raw) => null, name: 'Cash');
      expect(
        () => UrdumeValue<Money>(1).required,
        throwsA(
          isA<UrdumeException>().having(
            (e) => e.message,
            'message',
            contains('Cash'),
          ),
        ),
      );
      expect(Urdume.unregister<Money>(), isTrue);
      expect(
        () => UrdumeValue<Money>(1).required,
        throwsA(
          isA<UrdumeException>().having(
            (e) => e.message,
            'message',
            isNot(contains('Cash')),
          ),
        ),
      );
    });

    test('says a built type had a converter, which is built again', () {
      expect(Urdume.canConvert<Set<int>>(), isTrue);
      expect(Urdume.unregister<Set<int>>(), isTrue);
      expect(Urdume.canConvert<Set<int>>(), isTrue);
      expect(Urdume.unregister<Money>(), isFalse);
    });

    test('replacing a type keeps a list of it registered on its own', () {
      Urdume.register<List<int>>((raw) => <int>[999], replace: true);
      Urdume.register<int>((raw) => raw == 'one' ? 1 : null, replace: true);
      expect(UrdumeValue<int>('one').required, 1);
      expect(UrdumeValue<List<int>>('custom').required, <int>[999]);
      expect(Urdume.unregister<int>(), isTrue);
      expect(UrdumeValue<List<int>>('custom').required, <int>[999]);
    });
  });

  group('registerEnum keys', () {
    test('must be a String or a finite number', () {
      for (final Object Function(Status) by in <Object Function(Status)>[
        (s) => s == Status.active,
        (_) => Object(),
        (_) => double.nan,
        (s) => s == Status.active ? double.infinity : 1,
        (s) => s == Status.active ? double.negativeInfinity : 1,
      ]) {
        expect(
          () => Urdume.registerEnum(Status.values, by: by),
          throwsArgumentError,
        );
      }
      expect(Urdume.canConvert<Status>(), isFalse);
    });

    test('a numeric text matches only a finite key', () {
      Urdume.registerEnum(Status.values, by: (s) => s.index + 1);
      expect(UrdumeValue<Status>('2').orNull, Status.blocked);
      expect(UrdumeValue<Status>('Infinity').orNull, isNull);
      expect(UrdumeValue<Status>('NaN').orNull, isNull);
    });
  });
}
