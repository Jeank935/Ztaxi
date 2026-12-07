import 'dart:async';
import 'dart:developer';

import 'package:flutter/foundation.dart';

import '../maps/geo_coordinate.dart';
import '../maps/geo_math.dart';
import '../maps/location_service.dart';
import '../maps/position_tracker.dart';
import '../maps/route_service.dart';
import '../trips/leg_route.dart';
import '../trips/nearby_taxis.dart';
import '../trips/trip.dart';
import '../trips/trip_repository.dart';
import 'nearby_requests.dart';

/// Below this movement the heading is not recomputed (GPS noise).
const _headingMinMeters = 8.0;

const _requestsFailed = 'No se pudieron recibir pedidos. Revisa tu internet.';

/// A failed listener is opened again after this long.
const _retryDelay = Duration(seconds: 10);

const _tripLost =
    'Se perdió la conexión con el viaje. Revisa tu internet; seguimos '
    'intentando.';

/// A driver's working session: available or not, the requests nearby and
/// the trip under way.
///
/// While waiting, the phone uploads only an approximate position (about
/// 110 m) for passengers' maps; the exact one is shared only with the
/// passenger of an accepted trip.
class DriverShift extends ChangeNotifier {
  DriverShift({
    required DriverTrips trips,
    required TaxiAvailability availability,
    required PositionTracker tracker,
    required RouteService routes,
    required TripDriver card,
    DateTime Function()? now,
    this.publishInterval = const Duration(minutes: 2),
    this.minPublishGap = const Duration(minutes: 1),
    this.approachShareInterval = const Duration(seconds: 5),
    this.rideShareInterval = const Duration(seconds: 30),
    this.tick = const Duration(seconds: 5),
    Duration routeRefresh = const Duration(seconds: 20),
  }) : _trips = trips,
       _availability = availability,
       _tracker = tracker,
       _card = card,
       _now = now ?? DateTime.now {
    _leg = LegRoute(
      routes: routes,
      onChanged: _changed,
      now: _now,
      refresh: routeRefresh,
    );
  }

  final DriverTrips _trips;
  final TaxiAvailability _availability;
  final PositionTracker _tracker;
  final TripDriver _card;
  final DateTime Function() _now;
  late final LegRoute _leg;

  /// A waiting taxi refreshes its place on passengers' maps this often,
  /// even when it does not move, so it does not disappear. Must stay well
  /// under [availableTaxiMaxAge].
  final Duration publishInterval;

  /// Shortest gap between two map updates when the taxi moves. Every update
  /// is a Firestore write and a read for each passenger watching the map.
  final Duration minPublishGap;

  /// How often the passenger sees the taxi coming.
  final Duration approachShareInterval;
  final Duration rideShareInterval;

  /// How often the request radius grows and the position is refreshed.
  final Duration tick;

  bool _online = false;
  bool _starting = false;
  bool _busy = false;
  bool _disposed = false;
  GeoCoordinate? _position;
  double _heading = 0;
  List<Trip> _open = const [];
  List<NearbyRequest> _requests = const [];
  final _dismissed = <String>{};
  Trip? _trip;
  bool _waitingForTripDetails = false;
  String? _notice;
  bool _canOpenSettings = false;
  StreamSubscription<GeoCoordinate>? _positionSubscription;
  StreamSubscription<List<Trip>>? _requestsSubscription;
  StreamSubscription<Trip?>? _tripSubscription;
  Future<bool>? _tracking;
  Timer? _ticker;
  Timer? _requestsRetry;
  Timer? _tripRetry;
  DateTime? _lastPublished;
  GeoCoordinate? _publishedPosition;
  DateTime? _lastShared;

  /// Receiving requests and shown on passengers' maps.
  bool get online => _online;

  /// Checking the location before going online.
  bool get starting => _starting;

  /// An action is waiting for the server.
  bool get busy => _busy;

  /// The phone's exact position, which stays on the phone while waiting.
  GeoCoordinate? get position => _position;
  double get heading => _heading;

  /// Requests near the driver, closest first.
  List<NearbyRequest> get requests => _requests;

  /// The accepted trip, while it is open.
  Trip? get trip => _trip;

  /// Street route to the pickup or to the destination.
  List<GeoCoordinate>? get route => _leg.path;
  int? get etaSeconds => _leg.etaSeconds;

  /// Something the driver should know, such as a cancelled trip.
  String? get notice => _notice;

  /// The location permission is blocked and only the phone's settings can
  /// allow it again.
  bool get canOpenSettings => _canOpenSettings;

  void clearNotice() {
    if (_notice == null) return;
    _notice = null;
    _changed();
  }

  void _changed() {
    if (!_disposed) notifyListeners();
  }

  /// Picks up a trip that was open when the app closed.
  Future<void> resume() async {
    try {
      final trip = await _trips.activeTrip();
      if (_disposed || trip == null || _trip != null) return;
      await _track();
      if (_disposed || _trip != null) return;
      _followTrip(trip.id);
      _onTrip(trip);
    } on TripException catch (error) {
      log('Could not resume a trip: ${error.message}', name: 'ztaxi.driver');
    }
  }

  Future<void> goOnline() async {
    if (_online || _starting) return;
    _starting = true;
    _notice = null;
    _canOpenSettings = false;
    _changed();
    final tracking = await _track();
    _starting = false;
    if (_disposed) return;
    if (tracking) {
      _online = true;
      _lastPublished = null;
      if (_trip == null) _listenToRequests();
      _publishIfDue();
    }
    _changed();
  }

  Future<void> goOffline() async {
    // While an accept is pending the trip may already be ours.
    if (!_online || _trip != null || _busy) return;
    _online = false;
    _stopRequests();
    _stopTracking();
    _lastPublished = null;
    _publishedPosition = null;
    _changed();
    await _availability.withdraw();
  }

  /// Starts following the GPS. False, with a notice, when location is off
  /// or not allowed. Calls made while it starts share the same answer.
  Future<bool> _track() {
    if (_positionSubscription != null) return Future.value(true);
    return _tracking ??= _startTracking().whenComplete(() => _tracking = null);
  }

  Future<bool> _startTracking() async {
    try {
      await _tracker.prepare();
    } on LocationUnavailable catch (error) {
      _notice = error.message;
      _canOpenSettings = error.canOpenSettings;
      return false;
    }
    if (_disposed) return false;
    _positionSubscription = _tracker.watch().listen(
      _onPosition,
      onError: (Object error) {
        _notice =
            error is LocationUnavailable
                ? error.message
                : 'Se perdió tu ubicación. Revisa que el GPS esté activo.';
        _changed();
      },
    );
    _ticker ??= Timer.periodic(tick, (_) => _onTick());
    return true;
  }

  void _stopTracking() {
    unawaited(_positionSubscription?.cancel());
    _positionSubscription = null;
    _ticker?.cancel();
    _ticker = null;
  }

  void _onPosition(GeoCoordinate fix) {
    if (_disposed) return;
    final previous = _position;
    if (previous != null &&
        distanceMeters(previous, fix) >= _headingMinMeters) {
      _heading = bearingDegrees(previous, fix);
    }
    _position = fix;
    _shareIfDue();
    _publishIfDue();
    _refreshRequests();
    _followLeg();
    _changed();
  }

  void _onTick() {
    _shareIfDue();
    _publishIfDue();
    _refreshRequests();
    _changed();
  }

  /// Keeps the taxi on passengers' maps with an approximate position.
  void _publishIfDue() {
    final position = _position;
    if (!_online || _trip != null || position == null) return;
    final now = _now();
    final approximate = approximatePosition(position);
    final last = _lastPublished;
    final due =
        last == null ||
        now.difference(last) >= publishInterval ||
        (approximate != _publishedPosition &&
            now.difference(last) >= minPublishGap);
    if (!due) return;
    _lastPublished = now;
    _publishedPosition = approximate;
    unawaited(_availability.publish(approximate, approximateHeading(_heading)));
  }

  /// Shares the exact position with the passenger of the accepted trip.
  void _shareIfDue({bool force = false}) {
    final trip = _trip;
    final position = _position;
    if (trip == null || position == null || !trip.status.hasDriver) return;
    final interval =
        trip.status == TripStatus.onBoard
            ? rideShareInterval
            : approachShareInterval;
    final now = _now();
    final last = _lastShared;
    if (!force && last != null && now.difference(last) < interval) return;
    _lastShared = now;
    unawaited(_trips.sharePosition(trip.id, position, _heading));
  }

  void _listenToRequests() {
    _requestsSubscription ??= _trips.watchOpenRequests().listen(
      (open) {
        _open = open;
        if (_notice == _requestsFailed) _notice = null;
        _refreshRequests();
        _changed();
      },
      onError: (Object error) {
        // A failed listener stops for good: open it again after a moment.
        log('Requests failed: $error', name: 'ztaxi.driver');
        _requestsSubscription = null;
        _notice = _requestsFailed;
        _changed();
        _requestsRetry?.cancel();
        _requestsRetry = Timer(_retryDelay, () {
          if (!_disposed && _online && _trip == null) _listenToRequests();
        });
      },
    );
  }

  void _stopRequests() {
    _requestsRetry?.cancel();
    _requestsRetry = null;
    unawaited(_requestsSubscription?.cancel());
    _requestsSubscription = null;
    _open = const [];
    _requests = const [];
  }

  void _refreshRequests() {
    final position = _position;
    if (!_online || _trip != null || position == null) {
      _requests = const [];
      return;
    }
    _requests = requestsFor(
      driver: position,
      open: _open,
      now: _now(),
      dismissed: _dismissed,
    );
  }

  /// Hides a request from this driver.
  void dismiss(String tripId) {
    _dismissed.add(tripId);
    _refreshRequests();
    _changed();
  }

  Future<void> accept(String tripId) async {
    if (_busy || _trip != null || !_online) return;
    final request = _requests.where((r) => r.trip.id == tripId).firstOrNull;
    _busy = true;
    _notice = null;
    _changed();
    try {
      await _trips.accept(tripId, _card);
      if (_disposed) return;
      _stopRequests();
      _lastPublished = null;
      _publishedPosition = null;
      unawaited(_availability.withdraw());
      if (_positionSubscription == null) unawaited(_track());
      // Show the trip at once; the server's copy replaces it.
      _waitingForTripDetails = true;
      if (request != null) {
        _trip = request.trip.copyWith(status: TripStatus.accepted);
        _shareIfDue(force: true);
      }
      _followTrip(tripId);
    } on TripException catch (error) {
      _notice = error.message;
      _dismissed.add(tripId);
      _refreshRequests();
    } finally {
      _busy = false;
      _changed();
    }
  }

  void _followTrip(String tripId) {
    _tripRetry?.cancel();
    _tripRetry = null;
    unawaited(_tripSubscription?.cancel());
    _tripSubscription = _trips
        .watch(tripId)
        .listen(
          _onTrip,
          onError: (Object error) {
            if (_disposed) return;
            log('Trip updates failed: $error', name: 'ztaxi.driver');
            _tripSubscription = null;
            _notice = _tripLost;
            _tripRetry?.cancel();
            _tripRetry = Timer(_retryDelay, () {
              if (!_disposed) _followTrip(tripId);
            });
            _changed();
          },
          cancelOnError: true,
        );
  }

  void _onTrip(Trip? trip) {
    if (_disposed) return;
    // The copy cached by the requests list can arrive after the accept; a
    // driver's trip never goes back to searching.
    if (trip?.status == TripStatus.searching) return;
    if (trip == null || !trip.status.isOpen) {
      _closeTrip(trip?.status);
      return;
    }
    final previous = _trip;
    _trip = trip;
    _waitingForTripDetails = false;
    if (_notice == _tripLost) _notice = null;
    if (previous?.status != trip.status) _shareIfDue(force: true);
    _followLeg();
    _changed();
  }

  void _followLeg() {
    // The offer may only include an approximate pickup.
    if (_waitingForTripDetails) return;
    final trip = _trip;
    _leg.follow(trip?.status, _position, switch (trip?.status) {
      TripStatus.accepted => trip?.pickup,
      TripStatus.onBoard => trip?.destination,
      _ => null,
    });
  }

  void _closeTrip(TripStatus? status) {
    _notice = switch (status) {
      TripStatus.finished => 'Viaje terminado. Cobra tu tarifa en efectivo.',
      TripStatus.cancelled => 'El pasajero canceló el viaje.',
      TripStatus.cancelledByDriver => 'Cancelaste el viaje.',
      _ => 'El viaje se cerró.',
    };
    _tripRetry?.cancel();
    _tripRetry = null;
    unawaited(_tripSubscription?.cancel());
    _tripSubscription = null;
    _trip = null;
    _waitingForTripDetails = false;
    _lastShared = null;
    _followLeg();
    if (_online) {
      _listenToRequests();
      _publishIfDue();
    } else {
      _stopTracking();
    }
    _changed();
  }

  /// The driver is at the pickup.
  Future<void> arrived() => _advance(TripStatus.accepted, TripStatus.arrived);

  /// The passenger got in.
  Future<void> startRide() => _advance(TripStatus.arrived, TripStatus.onBoard);

  Future<void> finishRide() =>
      _advance(TripStatus.onBoard, TripStatus.finished);

  /// Cancels before the passenger gets in.
  Future<void> cancelTrip() async {
    switch (_trip?.status) {
      case final status?
          when status == TripStatus.accepted || status == TripStatus.arrived:
        await _advance(status, TripStatus.cancelledByDriver);
      default:
        return;
    }
  }

  Future<void> _advance(TripStatus from, TripStatus to) async {
    final trip = _trip;
    if (trip == null || trip.status != from || _busy) return;
    _busy = true;
    _notice = null;
    _changed();
    try {
      await _trips.advance(trip.id, to);
    } on TripException catch (error) {
      _notice = error.message;
    } finally {
      _busy = false;
      _changed();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    final wasOnline = _online;
    _online = false;
    _stopTracking();
    _stopRequests();
    _tripRetry?.cancel();
    unawaited(_tripSubscription?.cancel());
    _leg.dispose();
    if (wasOnline) unawaited(_availability.withdraw());
    super.dispose();
  }
}
