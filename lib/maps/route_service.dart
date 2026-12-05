import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'geo_coordinate.dart';
import 'osm_client.dart';

/// Public OSRM demo server: light, non-commercial use, 1 request/second.
/// Replace it with an own instance (`--dart-define=ZTAXI_OSRM_URL=...`)
/// before any public launch.
const osrmBaseUrl = String.fromEnvironment(
  'ZTAXI_OSRM_URL',
  defaultValue: 'https://router.project-osrm.org',
);

/// A driving route along streets.
class TripRoute {
  TripRoute({
    required List<GeoCoordinate> path,
    required this.distanceMeters,
    required this.durationSeconds,
  }) : path = List.unmodifiable(path);

  final List<GeoCoordinate> path;
  final int distanceMeters;
  final int durationSeconds;
}

class RouteUnavailable implements Exception {
  const RouteUnavailable(this.reason);
  final String reason;

  @override
  String toString() => 'RouteUnavailable: $reason';
}

abstract interface class RouteService {
  /// Throws [RouteUnavailable] when no street route can be obtained.
  Future<TripRoute> drivingRoute(GeoCoordinate from, GeoCoordinate to);
}

TripRoute parseOsrmRoute(Map<String, dynamic> json) {
  final routes = json['routes'];
  if (json['code'] != 'Ok' || routes is! List || routes.isEmpty) {
    throw RouteUnavailable('No route: ${json['code']}');
  }
  final route = routes.first;
  if (route is! Map) throw const RouteUnavailable('Malformed route');
  final geometry = route['geometry'];
  final coordinates = geometry is Map ? geometry['coordinates'] : null;
  final distance = route['distance'];
  final duration = route['duration'];
  if (coordinates is! List || distance is! num || duration is! num) {
    throw const RouteUnavailable('Malformed route');
  }
  final path = <GeoCoordinate>[];
  for (final pair in coordinates) {
    if (pair is! List ||
        pair.length < 2 ||
        pair[0] is! num ||
        pair[1] is! num) {
      throw const RouteUnavailable('Malformed coordinate');
    }
    // GeoJSON order is longitude, latitude.
    final point = GeoCoordinate(
      (pair[1] as num).toDouble(),
      (pair[0] as num).toDouble(),
    );
    if (!point.isValid) throw const RouteUnavailable('Invalid coordinate');
    path.add(point);
  }
  if (path.length < 2) throw const RouteUnavailable('Route too short');
  return TripRoute(
    path: path,
    distanceMeters: distance.round(),
    durationSeconds: duration.round(),
  );
}

class OsrmRouteService implements RouteService {
  OsrmRouteService({
    http.Client? client,
    this.baseUrl = osrmBaseUrl,
    RequestThrottle? throttle,
  }) : _client = client ?? http.Client(),
       _throttle = throttle ?? RequestThrottle();

  final String baseUrl;
  final http.Client _client;
  final RequestThrottle _throttle;
  final _cache = LruCache<String, TripRoute>(50);

  @override
  Future<TripRoute> drivingRoute(GeoCoordinate from, GeoCoordinate to) async {
    final key = '${from.label};${to.label}';
    final cached = _cache.get(key);
    if (cached != null) return cached;

    final uri = Uri.parse(
      '$baseUrl/route/v1/driving/'
      '${from.longitude},${from.latitude};${to.longitude},${to.latitude}',
    ).replace(queryParameters: {'overview': 'full', 'geometries': 'geojson'});
    try {
      final response = await _throttle.run(
        () => _client
            .get(uri, headers: {'User-Agent': ztaxiUserAgent})
            .timeout(osmRequestTimeout),
      );
      // OSRM answers "no route" with a 400 and a JSON body.
      if (response.statusCode != 200 && response.statusCode != 400) {
        throw RouteUnavailable('HTTP ${response.statusCode}');
      }
      final body = jsonDecode(utf8.decode(response.bodyBytes));
      if (body is! Map<String, dynamic>) {
        throw const RouteUnavailable('Unexpected body');
      }
      final route = parseOsrmRoute(body);
      _cache.put(key, route);
      return route;
    } on RouteUnavailable {
      rethrow;
    } on TimeoutException {
      throw const RouteUnavailable('Timeout');
    } on http.ClientException catch (error) {
      throw RouteUnavailable('Network: ${error.message}');
    } on FormatException {
      throw const RouteUnavailable('Invalid JSON');
    } on Exception catch (error) {
      // E.g. TLS or socket errors that package:http does not wrap.
      throw RouteUnavailable('Network: $error');
    }
  }
}
