import 'package:test/test.dart';
import 'package:urdume/urdume.dart';

final class Card {
  const Card(this.title);

  final String title;

  @override
  bool operator ==(Object other) => other is Card && other.title == title;

  @override
  int get hashCode => title.hashCode;
}

void main() {
  setUp(Urdume.reset);
  tearDown(Urdume.reset);

  final Map<String, dynamic> data = {
    'ids': [1, '2', 'x', null, 3.9],
    'cards': [
      {'title': 'A'},
      {'nope': true},
      'junk',
      {'title': 'B'},
    ],
    'scores': <dynamic, dynamic>{
      'ana': 10,
      'bia': '20',
      'bad': 'x',
      'nil': null,
      99: 1,
    },
    'empty': <dynamic>[],
    'emptyObj': <String, dynamic>{},
    'str': 'hi',
  };

  group('items', () {
    test('converts each item and skips the ones that fail, keeping order', () {
      expect(data.get('ids').items<int>().required, [1, 2]);
      expect(data.get('ids').items<String>().required, ['1', '2', 'x', '3.9']);
    });

    test('is an empty list for an empty array', () {
      expect(data.get('empty').items<int>().required, isEmpty);
    });

    test('with a reader, builds items from their own UrdumeValue', () {
      expect(
        data
            .get('cards')
            .items((c) => Card(c.get<String>('title').required))
            .required,
        const [Card('A'), Card('B')],
      );
    });

    test('the reader sees each item path', () {
      final List<String> paths = <String>[];
      data.get('cards').items((c) {
        paths.add(c.path);
        return null;
      });
      expect(paths, ['cards[0]', 'cards[1]', 'cards[2]', 'cards[3]']);
    });

    test('a reader returning null skips the item', () {
      expect(
        data
            .get('ids')
            .items((i) => i.to<double>().truncated.where((n) => n > 1).orNull)
            .required,
        [2, 3],
      );
    });

    test('a reader throwing a TypeError skips the item', () {
      expect(data.get('ids').items<int>((i) => i.raw as int).required, [1]);
      expect(
        data.get('scores').mapOf<String, int>((v) => v.raw as int).required,
        {'ana': 10},
      );
    });

    test('a reader throwing an Error propagates', () {
      expect(
        () => data.get('ids').items<int>((_) => throw StateError('bug')),
        throwsStateError,
      );
    });

    test('is missing when absent and invalid when not a list', () {
      expect(data.get('nope').items<int>().optional, isNull);
      expect(
        () => data.get('nope').items<int>().required,
        throwsA(
          isA<UrdumeException>().having(
            (e) => e.message,
            'message',
            startsWith('is missing, expected List<int> (no key "nope"'),
          ),
        ),
      );
      expect(data.get('str').items<int>().orNull, isNull);
      expect(
        () => data.get('str').items<int>().optional,
        throwsA(
          isA<UrdumeException>()
              .having((e) => e.path, 'path', 'str')
              .having(
                (e) => e.message,
                'message',
                'expected a JSON array, got String `hi`',
              ),
        ),
      );
    });

    test('returns a growable list you own', () {
      final List<int> ids = data.get('ids').items<int>().required..add(4);
      expect(ids.last, 4);
    });
  });

  group('get<List<E>> vs items', () {
    test('get<List<E>> drops the whole list when one item fails', () {
      expect(data.get<List<int>>('ids').orNull, isNull);
      expect(data.get('ids').items<int>().orNull, isNotEmpty);
    });
  });

  group('entries', () {
    test(
      'converts each value and skips failing values and non-String keys',
      () {
        expect(data.get('scores').entries<int>().required, {
          'ana': 10,
          'bia': 20,
        });
      },
    );

    test('keeps the original key order', () {
      expect(data.get('scores').entries<String>().required.keys, [
        'ana',
        'bia',
        'bad',
      ]);
    });

    test('is an empty map for an empty object', () {
      expect(data.get('emptyObj').entries<int>().required, isEmpty);
    });

    test('with a reader, builds values from their own UrdumeValue', () {
      final Map<String, dynamic> users = {
        'u1': {'name': 'Ana'},
        'u2': {'age': 3},
      };
      expect(users.get('missing').entries<String>().orNull, isNull);
      expect(
        UrdumeValue<dynamic>(
          users,
        ).entries((u) => u.get<String>('name').required).required,
        {'u1': 'Ana'},
      );
    });

    test('the reader sees each entry path', () {
      final List<String> paths = <String>[];
      data.get('scores').entries((v) {
        paths.add(v.path);
        return null;
      });
      expect(paths, ['scores.ana', 'scores.bia', 'scores.bad', 'scores.nil']);
      final List<String> rootPaths = <String>[];
      UrdumeValue<dynamic>(<String, dynamic>{'k': 1}).entries((v) {
        rootPaths.add(v.path);
        return null;
      });
      expect(rootPaths, ['k']);
    });

    test('a reader throwing an Error propagates', () {
      expect(
        () => data.get('scores').entries<int>((_) => throw StateError('bug')),
        throwsStateError,
      );
    });

    test('is missing when absent and invalid when not a map', () {
      expect(data.get('nope').entries<int>().optional, isNull);
      expect(
        () => data.get('ids').entries<int>().required,
        throwsA(
          isA<UrdumeException>().having(
            (e) => e.message,
            'message',
            startsWith('expected a JSON object, got'),
          ),
        ),
      );
    });
  });

  group('itemsWhere, entriesWhere and mapOfWhere', () {
    final Map<String, dynamic> orders = {
      'list': [
        {'id': 1, 'status': 'paid'},
        {'id': 2, 'status': 'draft'},
        {'id': 'x', 'status': 'paid'},
      ],
      'byId': {
        '1': {'status': 'paid'},
        '2': {'status': 'draft'},
        'x': {'status': 'paid'},
      },
    };

    bool notDraft(UrdumeValue<dynamic> o) =>
        o.get<String>('status').orNull != 'draft';

    test('skip what the filter rejects without reporting it', () {
      final List<UrdumeFailure> failures = <UrdumeFailure>[];
      Urdume.onFailure = failures.add;
      expect(
        orders
            .get('list')
            .itemsWhere(notDraft, (o) => o.get<int>('id').orNull)
            .required,
        [1],
      );
      expect(failures.map((f) => f.path), ['list[2]']);
      failures.clear();
      expect(
        orders
            .get('byId')
            .entriesWhere(notDraft, (o) => o.get<String>('status').orNull)
            .required,
        {'1': 'paid', 'x': 'paid'},
      );
      expect(
        orders
            .get('byId')
            .mapOfWhere<int, String>(
              notDraft,
              (o) => o.get<String>('status').orNull,
            )
            .required,
        {1: 'paid'},
      );
      expect(failures.map((f) => f.operation), [UrdumeOperation.mapOf]);
      expect(failures.single.path, 'byId.x');
    });

    test('without a reader, items convert like items<E>()', () {
      expect(
        <String, dynamic>{
          'n': [1, '2', 3, 'x'],
        }.get('n').itemsWhere<int>((n) => n.raw != 3).required,
        [1, 2],
      );
    });

    test('without a reader, items that do not convert are skipped', () {
      final Map<String, dynamic> data = {
        'list': [1, 'bad', null, 'x'],
      };
      bool all(UrdumeValue<dynamic> _) => true;
      expect(data.get('list').itemsWhere<int>(all).required, [1]);
      expect(data.get('list').itemsWhere<int?>(all).required, [1, null]);

      final List<UrdumeFailure> failures = <UrdumeFailure>[];
      Urdume.onFailure = failures.add;
      expect(data.get('list').itemsWhere<int>(all).required, [1]);
      expect(failures.map((f) => f.operation), [
        UrdumeOperation.items,
        UrdumeOperation.items,
        UrdumeOperation.items,
      ]);
      expect(failures.map((f) => f.path), ['list[1]', 'list[2]', 'list[3]']);
    });

    test('a filter that throws skips the item and reports it', () {
      final List<UrdumeFailure> failures = <UrdumeFailure>[];
      Urdume.onFailure = failures.add;
      expect(
        orders.get('list').itemsWhere<Object>((o) {
          if (o.get('id').raw == 2) throw const FormatException('nope');
          return true;
        }).required,
        hasLength(2),
      );
      expect(failures.single.path, 'list[1]');
      expect(failures.single.type, bool);
      expect(
        failures.single.error.message,
        'skipped, the filter threw FormatException: nope',
      );
    });
  });
}
