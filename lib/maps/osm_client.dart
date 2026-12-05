import 'dart:async';

/// Public OpenStreetMap services ask apps to identify themselves; the stock
/// User-Agent of an HTTP library is refused by their usage policies.
const ztaxiUserAgent = 'Ztaxi/1.0 (app de prueba; Zamora, Ecuador)';

/// Upper bound for one request to a public map service.
const osmRequestTimeout = Duration(seconds: 12);

/// Runs tasks one at a time, starting each at least [interval] after the
/// previous one. Nominatim and the OSRM demo server allow 1 request/second.
class RequestThrottle {
  RequestThrottle({
    this.interval = const Duration(seconds: 1),
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  final Duration interval;
  final DateTime Function() _now;
  Future<void> _queue = Future.value();
  DateTime? _lastStart;

  Future<T> run<T>(Future<T> Function() task) {
    final result = _queue.then((_) async {
      final last = _lastStart;
      if (last != null) {
        final wait = interval - _now().difference(last);
        if (wait > Duration.zero) await Future<void>.delayed(wait);
      }
      _lastStart = _now();
      return task();
    });
    // A failed task must not block the ones queued after it.
    _queue = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  }
}

/// Small least-recently-used cache; the usage policies require caching.
class LruCache<K, V> {
  LruCache(this.capacity) : assert(capacity > 0);

  final int capacity;
  final _entries = <K, V>{};

  V? get(K key) {
    final value = _entries.remove(key);
    if (value != null) _entries[key] = value;
    return value;
  }

  void put(K key, V value) {
    _entries.remove(key);
    _entries[key] = value;
    if (_entries.length > capacity) _entries.remove(_entries.keys.first);
  }
}
