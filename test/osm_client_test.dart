import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ztaxi/maps/osm_client.dart';

void main() {
  test('throttle spaces requests at least one interval apart', () {
    fakeAsync((async) {
      final throttle = RequestThrottle(
        interval: const Duration(seconds: 1),
        now: () => async.getClock(DateTime(2026)).now(),
      );
      final started = <Duration>[];
      for (var i = 0; i < 3; i++) {
        throttle.run(() async => started.add(async.elapsed));
      }
      async.elapse(const Duration(seconds: 5));
      expect(started, [
        Duration.zero,
        const Duration(seconds: 1),
        const Duration(seconds: 2),
      ]);
    });
  });

  test('a failed request does not block the next one', () {
    fakeAsync((async) {
      final throttle = RequestThrottle(
        interval: const Duration(seconds: 1),
        now: () => async.getClock(DateTime(2026)).now(),
      );
      Object? error;
      throttle
          .run<void>(() async => throw StateError('offline'))
          .catchError((Object e) => error = e);
      var secondRan = false;
      throttle.run(() async => secondRan = true);
      async.elapse(const Duration(seconds: 2));
      expect(error, isA<StateError>());
      expect(secondRan, isTrue);
    });
  });

  test('LRU cache evicts the least recently used entry', () {
    final cache = LruCache<String, int>(2);
    cache.put('a', 1);
    cache.put('b', 2);
    expect(cache.get('a'), 1); // "a" is now the most recent.
    cache.put('c', 3);
    expect(cache.get('b'), isNull);
    expect(cache.get('a'), 1);
    expect(cache.get('c'), 3);
  });
}
