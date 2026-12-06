import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../maps/geo_coordinate.dart';
import '../maps/route_service.dart';

/// The street route of the current leg (taxi → pickup, or taxi →
/// destination) and its time left. Recomputed at most every [refresh] so a
/// moving taxi does not flood the route server.
class LegRoute {
  LegRoute({
    required RouteService routes,
    required this.onChanged,
    DateTime Function()? now,
    this.refresh = const Duration(seconds: 20),
  }) : _routes = routes,
       _now = now ?? DateTime.now;

  final RouteService _routes;
  final DateTime Function() _now;
  final Duration refresh;

  /// Called when a new route arrives.
  final VoidCallback onChanged;

  Object? _leg;
  TripRoute? _route;
  DateTime? _routeAt;
  DateTime? _lastAttempt;
  int? _firstEta;
  int _request = 0;
  bool _loading = false;
  bool _disposed = false;

  List<GeoCoordinate>? get path => _route?.path;

  /// Seconds left, counting down from when the route was computed.
  int? get etaSeconds {
    final route = _route;
    final at = _routeAt;
    if (route == null || at == null) return null;
    final elapsed = _now().difference(at).inSeconds;
    return math.max(0, route.durationSeconds - elapsed);
  }

  /// Share (0..1) of the leg already driven.
  double get progress {
    final eta = etaSeconds;
    final first = _firstEta;
    if (eta == null || first == null || first <= 0) return 0;
    return (1 - eta / first).clamp(0.0, 1.0);
  }

  /// Follows the leg identified by [leg] from [from] to [to]. A different
  /// [leg] starts over; a null [to] clears the route.
  void follow(Object? leg, GeoCoordinate? from, GeoCoordinate? to) {
    if (leg != _leg) {
      _leg = leg;
      _route = null;
      _routeAt = null;
      _lastAttempt = null;
      _firstEta = null;
      _loading = false;
      _request++;
    }
    if (from == null || to == null || _loading) return;
    final now = _now();
    final last = _lastAttempt;
    if (last != null && now.difference(last) < refresh) return;
    _lastAttempt = now;
    _loading = true;
    unawaited(_load(from, to, ++_request));
  }

  Future<void> _load(GeoCoordinate from, GeoCoordinate to, int request) async {
    try {
      final route = await _routes.drivingRoute(from, to);
      if (_disposed || request != _request) return;
      _route = route;
      _routeAt = _now();
      _firstEta ??= route.durationSeconds;
      onChanged();
    } on RouteUnavailable {
      // Keep the previous route; the next position tries again.
    } finally {
      if (request == _request) _loading = false;
    }
  }

  void dispose() {
    _disposed = true;
    _request++;
  }
}
