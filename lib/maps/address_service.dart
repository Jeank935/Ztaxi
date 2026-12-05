import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'geo_coordinate.dart';
import 'osm_client.dart';

/// Public Nominatim: only lookups triggered by the user, 1 request/second,
/// cached answers. Replace it (`--dart-define=ZTAXI_NOMINATIM_URL=...`)
/// before any public launch.
const nominatimBaseUrl = String.fromEnvironment(
  'ZTAXI_NOMINATIM_URL',
  defaultValue: 'https://nominatim.openstreetmap.org',
);

abstract interface class AddressService {
  /// A short readable address, or null when none is available.
  Future<String?> addressFor(GeoCoordinate point);
}

String? _text(Object? value) {
  if (value is! String) return null;
  final trimmed = value.trim();
  return trimmed.isEmpty ? null : trimmed;
}

String? parseNominatimAddress(Map<String, dynamic> json) {
  if (json['error'] != null) return null;
  final address = json['address'];
  String? field(String key) => address is Map ? _text(address[key]) : null;

  final road =
      field('road') ?? field('pedestrian') ?? field('footway') ?? field('path');
  final number = field('house_number');
  final street =
      road == null ? null : (number == null ? road : '$road $number');
  final primary = street ?? _text(json['name']);
  final area =
      field('neighbourhood') ??
      field('quarter') ??
      field('suburb') ??
      field('city_district');

  if (primary == null) {
    final display = _text(json['display_name']);
    if (display == null) return null;
    return display.split(',').map((part) => part.trim()).take(2).join(', ');
  }
  return area == null || area == primary ? primary : '$primary, $area';
}

class NominatimAddressService implements AddressService {
  NominatimAddressService({
    http.Client? client,
    this.baseUrl = nominatimBaseUrl,
    RequestThrottle? throttle,
  }) : _client = client ?? http.Client(),
       _throttle = throttle ?? RequestThrottle();

  final String baseUrl;
  final http.Client _client;
  final RequestThrottle _throttle;
  final _cache = LruCache<String, String>(100);
  final _inflight = <String, Future<String?>>{};

  @override
  Future<String?> addressFor(GeoCoordinate point) async {
    // About 11 m: taps on the same corner share one lookup.
    final lat = point.latitude.toStringAsFixed(4);
    final lon = point.longitude.toStringAsFixed(4);
    final key = '$lat,$lon';
    final cached = _cache.get(key);
    if (cached != null) return cached;
    // Taps on the same spot while a lookup is pending share that lookup.
    final pending = _inflight[key];
    if (pending != null) return pending;
    final lookup = _fetch(key, lat, lon);
    _inflight[key] = lookup;
    try {
      return await lookup;
    } finally {
      _inflight.remove(key);
    }
  }

  Future<String?> _fetch(String key, String lat, String lon) async {
    final uri = Uri.parse('$baseUrl/reverse').replace(
      queryParameters: {
        'format': 'jsonv2',
        'lat': lat,
        'lon': lon,
        'zoom': '18',
        'addressdetails': '1',
        'accept-language': 'es',
      },
    );
    try {
      final response = await _throttle.run(
        () => _client
            .get(uri, headers: {'User-Agent': ztaxiUserAgent})
            .timeout(osmRequestTimeout),
      );
      if (response.statusCode != 200) return null;
      final body = jsonDecode(utf8.decode(response.bodyBytes));
      if (body is! Map<String, dynamic>) return null;
      final address = parseNominatimAddress(body);
      if (address != null) _cache.put(key, address);
      return address;
    } on TimeoutException {
      return null;
    } on http.ClientException {
      return null;
    } on FormatException {
      return null;
    } on Exception {
      // E.g. TLS or socket errors that package:http does not wrap.
      return null;
    }
  }
}
