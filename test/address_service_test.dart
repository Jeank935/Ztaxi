import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:ztaxi/maps/address_service.dart';
import 'package:ztaxi/maps/geo_coordinate.dart';
import 'package:ztaxi/maps/osm_client.dart';

void main() {
  test('uses street, number and neighbourhood when available', () {
    expect(
      parseNominatimAddress({
        'name': '',
        'display_name': 'ignored',
        'address': {
          'road': 'Avenida del Ejército',
          'house_number': '12',
          'neighbourhood': 'Barrio Central',
          'city': 'Zamora',
        },
      }),
      'Avenida del Ejército 12, Barrio Central',
    );
  });

  test('falls back to the place name and then to display_name', () {
    expect(
      parseNominatimAddress({
        'name': 'Parque Central',
        'address': {'suburb': 'Zamora'},
      }),
      'Parque Central, Zamora',
    );
    expect(
      parseNominatimAddress({
        'display_name':
            'Calle Diego de Vaca, Zamora, Zamora Chinchipe, Ecuador',
        'address': <String, Object>{},
      }),
      'Calle Diego de Vaca, Zamora',
    );
  });

  test('returns null for errors or empty answers', () {
    expect(parseNominatimAddress({'error': 'Unable to geocode'}), isNull);
    expect(parseNominatimAddress(<String, Object>{}), isNull);
  });

  test('asks Nominatim in Spanish with an identifying User-Agent', () async {
    late http.Request sent;
    final service = NominatimAddressService(
      client: MockClient((request) async {
        sent = request;
        return http.Response(
          jsonEncode({
            'address': {'road': 'Calle Sevilla de Oro'},
          }),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }),
      baseUrl: 'https://geocoder.test',
      throttle: RequestThrottle(interval: Duration.zero),
    );
    final address = await service.addressFor(zamoraCenter);
    expect(address, 'Calle Sevilla de Oro');
    expect(sent.url.path, '/reverse');
    expect(sent.url.queryParameters['format'], 'jsonv2');
    expect(sent.url.queryParameters['accept-language'], 'es');
    expect(sent.headers['User-Agent'], ztaxiUserAgent);
  });

  test(
    'nearby points share a cached answer and failures return null',
    () async {
      var calls = 0;
      final service = NominatimAddressService(
        client: MockClient((_) async {
          calls++;
          return http.Response(
            jsonEncode({
              'address': {'road': 'Calle A'},
            }),
            200,
          );
        }),
        baseUrl: 'https://geocoder.test',
        throttle: RequestThrottle(interval: Duration.zero),
      );
      await service.addressFor(const GeoCoordinate(-4.06910, -78.95670));
      await service.addressFor(const GeoCoordinate(-4.06912, -78.95668));
      expect(calls, 1);

      final offline = NominatimAddressService(
        client: MockClient((_) async => throw http.ClientException('offline')),
        baseUrl: 'https://geocoder.test',
        throttle: RequestThrottle(interval: Duration.zero),
      );
      expect(await offline.addressFor(zamoraCenter), isNull);
    },
  );

  test('concurrent lookups of the same spot share one request', () async {
    var calls = 0;
    final service = NominatimAddressService(
      client: MockClient((_) async {
        calls++;
        return http.Response(
          jsonEncode({
            'address': {'road': 'Calle B'},
          }),
          200,
        );
      }),
      baseUrl: 'https://geocoder.test',
      throttle: RequestThrottle(interval: Duration.zero),
    );
    final results = await Future.wait([
      service.addressFor(zamoraCenter),
      service.addressFor(zamoraCenter),
    ]);
    expect(results, ['Calle B', 'Calle B']);
    expect(calls, 1);
  });

  test('disabled, insecure and public lookups make no request', () async {
    var calls = 0;
    final client = MockClient((_) async {
      calls++;
      return http.Response('Unexpected call', 503);
    });
    for (final service in [
      NominatimAddressService(client: client),
      for (final url in [
        '',
        'http://geocoder.test',
        'https://NOMINATIM.OPENSTREETMAP.ORG./path',
      ])
        NominatimAddressService(client: client, baseUrl: url),
    ]) {
      expect(await service.addressFor(zamoraCenter), isNull);
    }
    expect(calls, 0);
  });

  test('a redirect does not send coordinates to another host', () async {
    final sent = <http.Request>[];
    final service = NominatimAddressService(
      baseUrl: 'https://geocoder.test',
      client: MockClient((request) async {
        sent.add(request);
        return http.Response(
          '{"address":{"road":"Calle A"}}',
          302,
          headers: {'location': 'http://elsewhere.test?${request.url.query}'},
        );
      }),
    );
    expect(await service.addressFor(zamoraCenter), isNull);
    expect(sent.single.followRedirects, isFalse);
    expect(sent.single.url.host, 'geocoder.test');
  });
}
