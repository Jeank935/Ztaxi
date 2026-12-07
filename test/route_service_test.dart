import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:ztaxi/maps/geo_coordinate.dart';
import 'package:ztaxi/maps/osm_client.dart';
import 'package:ztaxi/maps/route_service.dart';

const _from = GeoCoordinate(-4.0691, -78.9567);
const _to = GeoCoordinate(-4.0720, -78.9510);

Map<String, dynamic> _okBody() => {
  'code': 'Ok',
  'routes': [
    {
      'distance': 1234.6,
      'duration': 301.2,
      'geometry': {
        'type': 'LineString',
        'coordinates': [
          [-78.9567, -4.0691],
          [-78.9540, -4.0700],
          [-78.9510, -4.0720],
        ],
      },
    },
  ],
};

void main() {
  test('parses an OSRM route with lon/lat coordinates', () {
    final route = parseOsrmRoute(_okBody());
    expect(route.distanceMeters, 1235);
    expect(route.durationSeconds, 301);
    expect(route.path, hasLength(3));
    expect(route.path.first, _from);
    expect(route.path.last, _to);
  });

  test('rejects responses without a usable route', () {
    expect(
      () => parseOsrmRoute({'code': 'NoRoute', 'routes': <Object>[]}),
      throwsA(isA<RouteUnavailable>()),
    );
    expect(
      () => parseOsrmRoute({
        'code': 'Ok',
        'routes': [
          {
            'distance': 10,
            'duration': 5,
            'geometry': {
              'coordinates': [
                ['x', 'y'],
              ],
            },
          },
        ],
      }),
      throwsA(isA<RouteUnavailable>()),
    );
  });

  test('requests a driving route with an identifying User-Agent', () async {
    late http.Request sent;
    final service = OsrmRouteService(
      client: MockClient((request) async {
        sent = request;
        return http.Response(jsonEncode(_okBody()), 200);
      }),
      baseUrl: 'https://routing.test',
      throttle: RequestThrottle(interval: Duration.zero),
    );
    final route = await service.drivingRoute(_from, _to);
    expect(route.distanceMeters, 1235);
    expect(sent.url.host, 'routing.test');
    expect(sent.url.path, '/route/v1/driving/-78.9567,-4.0691;-78.951,-4.072');
    expect(sent.url.queryParameters['geometries'], 'geojson');
    expect(sent.headers['User-Agent'], ztaxiUserAgent);
  });

  test('repeated routes are served from the cache', () async {
    var calls = 0;
    final service = OsrmRouteService(
      client: MockClient((_) async {
        calls++;
        return http.Response(jsonEncode(_okBody()), 200);
      }),
      baseUrl: 'https://routing.test',
      throttle: RequestThrottle(interval: Duration.zero),
    );
    await service.drivingRoute(_from, _to);
    await service.drivingRoute(_from, _to);
    expect(calls, 1);
  });

  test('server and network errors become RouteUnavailable', () async {
    final failing = OsrmRouteService(
      client: MockClient((_) async => http.Response('busy', 503)),
      baseUrl: 'https://routing.test',
      throttle: RequestThrottle(interval: Duration.zero),
    );
    await expectLater(
      failing.drivingRoute(_from, _to),
      throwsA(isA<RouteUnavailable>()),
    );
    final offline = OsrmRouteService(
      client: MockClient((_) async => throw http.ClientException('offline')),
      baseUrl: 'https://routing.test',
      throttle: RequestThrottle(interval: Duration.zero),
    );
    await expectLater(
      offline.drivingRoute(_from, _to),
      throwsA(isA<RouteUnavailable>()),
    );
  });

  test('disabled, insecure and public routing make no request', () async {
    var calls = 0;
    final client = MockClient((_) async {
      calls++;
      return http.Response('Unexpected call', 503);
    });
    for (final service in [
      OsrmRouteService(client: client),
      for (final url in [
        '',
        'http://routing.test',
        'https://ROUTER.PROJECT-OSRM.ORG./path',
        'https://routing.openstreetmap.de/routed-car',
      ])
        OsrmRouteService(client: client, baseUrl: url),
    ]) {
      await expectLater(
        service.drivingRoute(_from, _to),
        throwsA(isA<RouteUnavailable>()),
      );
    }
    expect(calls, 0);
  });

  test('a redirect does not send coordinates to another host', () async {
    final sent = <http.Request>[];
    final service = OsrmRouteService(
      baseUrl: 'https://routing.test',
      client: MockClient((request) async {
        sent.add(request);
        return http.Response(
          jsonEncode(_okBody()),
          307,
          headers: {'location': 'https://elsewhere.test${request.url.path}'},
        );
      }),
    );
    await expectLater(
      service.drivingRoute(_from, _to),
      throwsA(isA<RouteUnavailable>()),
    );
    expect(sent.single.followRedirects, isFalse);
    expect(sent.single.url.host, 'routing.test');
  });

  test('OSRM no route responses become RouteUnavailable', () async {
    final service = OsrmRouteService(
      baseUrl: 'https://routing.test',
      client: MockClient((_) async => http.Response('{"code":"NoRoute"}', 400)),
    );
    await expectLater(
      service.drivingRoute(_from, _to),
      throwsA(isA<RouteUnavailable>()),
    );
  });
}
