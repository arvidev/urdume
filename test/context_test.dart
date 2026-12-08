import 'package:test/test.dart';
import 'package:urdume/urdume.dart';

Matcher missing(String path, String reason) => throwsA(
  isA<UrdumeException>()
      .having((e) => e.path, 'path', path)
      .having((e) => e.message, 'message', contains(reason)),
);

void main() {
  setUp(Urdume.reset);
  tearDown(Urdume.reset);

  const String body = '{"id": 7, "currency": "BRL", "items": [{"sku": "a"}]}';

  test('decodeInContext decodes, stores and returns the root', () {
    final UrdumeValue<dynamic> order = body.decodeInContext('order');
    expect(order.path, '');
    expect(order.get<int>('id').required, 7);
    expect(Urdume.readContext('order').get<int>('id').required, 7);
    expect(Urdume.readContext<String>('order.currency').required, 'BRL');
    expect(Urdume.readContext<String>('order.items[0].sku').required, 'a');
    expect(Urdume.readContext<int>('order.id').orNull, 7);
    expect(Urdume.readContext<String>('order.id').orNull, '7');
  });

  test('a value read from the context has a path that starts with its key', () {
    body.decodeInContext('order');
    expect(Urdume.readContext('order').path, 'order');
    expect(Urdume.readContext('order').key, 'order');
    expect(Urdume.readContext('order.items[0].sku').path, 'order.items[0].sku');
    expect(
      () => Urdume.readContext<int>('order.zzz').required,
      missing('order.zzz', '(no key "zzz" in order, which has'),
    );
    expect(
      () => Urdume.readContext<int>('order.currency').required,
      missing('order.currency', 'expected int, got String `BRL`'),
    );
    expect(
      () => Urdume.readContext<int>('order').required,
      missing('order', 'expected int, got Map'),
    );
    expect(
      () => Urdume.readContext<int>('nope.x').required,
      missing('nope.x', '(no context named "nope")'),
    );
  });

  test('a context holding JSON null', () {
    'null'.decodeInContext('n');
    expect(Urdume.readContext('n').isAbsent, isFalse);
    expect(Urdume.readContext('n.x').isAbsent, isTrue);
    expect(
      () => Urdume.readContext<int>('n').required,
      missing('n', 'is null, expected int'),
    );
    expect(
      () => Urdume.readContext<int>('n.x').required,
      missing('n.x', '(n is null)'),
    );
  });

  test('an index right after the key reads from that context', () {
    '[10, 20]'.decodeInContext('list');
    expect(Urdume.readContext<int>('list[1]').required, 20);
    expect(Urdume.readContext('list[1]').path, 'list[1]');
    expect(Urdume.readContext<int>('list[2]').orNull, isNull);
    expect(() => Urdume.readContext('[0]'), throwsArgumentError);
  });

  test('the empty key', () {
    '{"a": 1}'.decodeInContext('');
    expect(Urdume.readContext('').get<int>('a').required, 1);
  });

  test('storeInContext stores a map without copying it', () {
    final Map<String, dynamic> data = {'n': 1};
    final UrdumeValue<dynamic> root = data.storeInContext('data');
    expect(root.raw, same(data));
    expect(Urdume.readContext('data').raw, same(data));
    data['n'] = 2;
    expect(Urdume.readContext<int>('data.n').required, 2);
  });

  test('invalid JSON is stored as a failed root', () {
    '{oops'.decodeInContext('bad');
    expect(Urdume.readContext('bad.id').orNull, isNull);
    expect(
      () => Urdume.readContext('bad.id').required,
      throwsA(
        isA<UrdumeException>()
            .having((e) => e.path, 'path', 'bad')
            .having((e) => e.message, 'message', startsWith('invalid JSON')),
      ),
    );
    expect(
      () => '{oops'.decode.get('id').required,
      throwsA(isA<UrdumeException>().having((e) => e.path, 'path', '')),
    );
  });

  test('an unknown key is absent and never throws until required', () {
    final UrdumeValue<dynamic> none = Urdume.readContext('order');
    expect(none.isAbsent, isTrue);
    expect(none.orNull, isNull);
    expect(none.optional, isNull);
    expect(
      () => none.required,
      missing(
        'order',
        'is missing, expected dynamic (no context named "order")',
      ),
    );
    expect(Urdume.readContext('order.currency').isAbsent, isTrue);
    expect(
      () => Urdume.readContext('order.currency').to<String>().required,
      missing('order.currency', '(no context named "order")'),
    );
  });

  test('a malformed path throws an ArgumentError', () {
    body.decodeInContext('order');
    expect(() => Urdume.readContext('order.'), throwsArgumentError);
    expect(() => Urdume.readContext('order..id'), throwsArgumentError);
    expect(() => Urdume.readContext('order.[0]'), throwsArgumentError);
    expect(() => Urdume.readContext('nope.a[x]'), throwsArgumentError);
  });

  test('a taken key throws, unless forceReplace', () {
    body.decodeInContext('order');
    expect(
      () => '{}'.decodeInContext('order'),
      throwsA(
        isA<StateError>().having(
          (e) => e.message,
          'message',
          'context "order" already exists; pass forceReplace: true',
        ),
      ),
    );
    expect(() => <String, dynamic>{}.storeInContext('order'), throwsStateError);
    expect(Urdume.readContext<int>('order.id').required, 7);
    '{"id": 8}'.decodeInContext('order', forceReplace: true);
    expect(Urdume.readContext<int>('order.id').required, 8);
    <String, dynamic>{'id': 9}.storeInContext('order', forceReplace: true);
    expect(Urdume.readContext<int>('order.id').required, 9);
  });

  test('a key with ".", "[" or "]" throws an ArgumentError', () {
    final Matcher rejected = throwsA(
      isA<ArgumentError>().having(
        (e) => e.message,
        'message',
        'a context key cannot contain ".", "[" or "]"',
      ),
    );
    expect(() => body.decodeInContext('a.b'), rejected);
    expect(() => <String, dynamic>{}.storeInContext('.'), rejected);
    expect(() => body.decodeInContext('a[0]'), rejected);
    expect(() => body.decodeInContext('[0]'), rejected);
    expect(() => body.decodeInContext('a]b'), rejected);
    expect(() => <String, dynamic>{}.storeInContext('['), rejected);
    expect(Urdume.readContext('a').isAbsent, isTrue);
  });

  test('removeContext and clearContext', () {
    body.decodeInContext('a');
    body.decodeInContext('b');
    expect(Urdume.removeContext('a'), isTrue);
    expect(Urdume.removeContext('a'), isFalse);
    expect(Urdume.readContext('a').isAbsent, isTrue);
    Urdume.clearContext();
    expect(Urdume.readContext('b').isAbsent, isTrue);
  });

  group('auto-dispose', () {
    test('is on by default: a value lives until the next await', () async {
      expect(Urdume.autoDisposeContext, isTrue);
      body.decodeInContext('order');
      expect(Urdume.readContext<int>('order.id').required, 7);
      await null;
      expect(Urdume.readContext('order').isAbsent, isTrue);
    });

    test('with the flag off, values stay', () async {
      Urdume.autoDisposeContext = false;
      body.decodeInContext('order');
      await Future<void>.delayed(Duration.zero);
      expect(Urdume.readContext<int>('order.id').required, 7);
    });

    test('a replaced value is not removed by the older one', () async {
      Urdume.autoDisposeContext = true;
      body.decodeInContext('order');
      Urdume.autoDisposeContext = false;
      '{"id": 8}'.decodeInContext('order', forceReplace: true);
      await null;
      expect(Urdume.readContext<int>('order.id').required, 8);
    });

    test('a replacement gets its own removal', () async {
      Urdume.autoDisposeContext = false;
      body.decodeInContext('order');
      Urdume.autoDisposeContext = true;
      '{"id": 8}'.decodeInContext('order', forceReplace: true);
      await null;
      expect(Urdume.readContext('order').isAbsent, isTrue);
    });

    test('the flag counts when the value is stored', () async {
      body.decodeInContext('order');
      Urdume.autoDisposeContext = false;
      await null;
      expect(Urdume.readContext('order').isAbsent, isTrue);
    });
  });

  test('reset clears the context and turns auto-dispose back on', () {
    Urdume.autoDisposeContext = false;
    body.decodeInContext('order');
    Urdume.reset();
    expect(Urdume.autoDisposeContext, isTrue);
    expect(Urdume.readContext('order').isAbsent, isTrue);
  });
}
