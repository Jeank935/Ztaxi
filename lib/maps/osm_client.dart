import 'dart:async';

import 'package:http/http.dart' as http;

/// Identifies the app to the configured service.
const ztaxiUserAgent = 'Ztaxi/1.0 (app de prueba; Zamora, Ecuador)';

/// Upper bound for one request to a map service.
const osmRequestTimeout = Duration(seconds: 12);

const _publicOsmHosts = {
  'nominatim.openstreetmap.org',
  'router.project-osrm.org',
  'routing.openstreetmap.de',
};

/// Coordinates may identify a passenger, including in the demo.
/// Enable lookup only with an explicitly configured HTTPS endpoint.
Uri? configuredOsmEndpoint(String baseUrl) {
  final uri = Uri.tryParse(baseUrl);
  if (uri == null ||
      uri.scheme != 'https' ||
      uri.host.isEmpty ||
      uri.userInfo.isNotEmpty ||
      uri.hasQuery ||
      uri.hasFragment) {
    return null;
  }
  final host = uri.host.toLowerCase().replaceFirst(RegExp(r'\.+$'), '');
  if (host.isEmpty || _publicOsmHosts.contains(host)) return null;
  return uri;
}

/// A redirect could disclose coordinates to another provider.
Future<http.Response> requestOsm(http.Client client, Uri uri) async {
  final request =
      http.Request('GET', uri)
        ..headers['User-Agent'] = ztaxiUserAgent
        ..followRedirects = false;
  return client
      .send(request)
      .then(http.Response.fromStream)
      .timeout(osmRequestTimeout);
}

/// Runs tasks one at a time, starting each at least [interval] after the
/// previous one.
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

/// Small in-memory least-recently-used cache.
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
