import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:ztaxi/maps/osm_client.dart';

void main() {
  test('an endpoint cannot store credentials, a query or a fragment', () {
    for (final url in [
      '//example.test',
      'https:///no-host',
      'https://user:password@example.test',
      'https://example.test/?',
      'https://example.test/?secret=bad',
      'https://example.test/#',
    ]) {
      expect(configuredOsmEndpoint(url), isNull, reason: url);
    }
    expect(
      configuredOsmEndpoint('https://example.test:8080/osm/'),
      Uri.parse('https://example.test:8080/osm/'),
    );
  });

  test('request timeout includes reading the response body', () {
    fakeAsync((async) {
      final body = StreamController<List<int>>();
      final client = MockClient.streaming(
        (_, _) async => http.StreamedResponse(body.stream, 200),
      );
      Object? error;
      requestOsm(
        client,
        Uri.https('example.test', '/route'),
      ).then<void>((_) {}, onError: (Object e) => error = e);
      async.elapse(osmRequestTimeout);
      expect(error, isA<TimeoutException>());
      unawaited(body.close());
    });
  });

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
