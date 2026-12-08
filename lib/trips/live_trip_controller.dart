import 'dart:async';
import 'dart:developer';

import '../maps/geo_coordinate.dart';
import '../maps/route_service.dart';
import 'leg_route.dart';
import 'trip.dart';
import 'trip_controller.dart';
import 'trip_repository.dart';

const _noTaxiMessage =
    'Ningún taxi aceptó a tiempo. Inténtalo de nuevo en unos minutos.';
const _lostMessage =
    'Se perdió la conexión con tu viaje. Revisa tu internet; seguimos '
    'intentando.';
// The cause can be either phone's connection, so it blames neither.
const _noSignalMessage =
    'No recibimos la ubicación del taxi desde hace más de 90 segundos. Puede '
    'que no esté donde lo ves en el mapa.';

/// A failed listener is opened again after this long.
const _retryDelay = Duration(seconds: 5);

/// Without a new position for this long, the passenger is told the taxi
/// lost signal. A taxi with a valid GPS fix refreshes it at least every 60 s.
const driverSignalTimeout = Duration(seconds: 90);
const _signalCheck = Duration(seconds: 15);

/// Follows a real trip for the passenger: sends the request, waits for a
/// taxi and shows it coming. Stops waiting after [tripSearchTimeout].
class LiveTripController extends TripController {
  /// Sends [request] when started.
  LiveTripController.request({
    required PassengerTrips trips,
    required RouteService routes,
    required TripRequest request,
    DateTime Function()? now,
    Duration routeRefresh = const Duration(seconds: 20),
  }) : this._(trips, routes, request, null, now, routeRefresh);

  /// Follows a trip that is already open, e.g. after the app restarted.
  LiveTripController.resume({
    required PassengerTrips trips,
    required RouteService routes,
    required Trip trip,
    DateTime Function()? now,
    Duration routeRefresh = const Duration(seconds: 20),
  }) : this._(trips, routes, null, trip, now, routeRefresh);

  LiveTripController._(
    this._trips,
    RouteService routes,
    this._request,
    Trip? resumed,
    DateTime Function()? now,
    Duration routeRefresh,
  ) : _now = now ?? DateTime.now,
      _resumed = resumed {
    _leg = LegRoute(
      routes: routes,
      onChanged: _refresh,
      now: _now,
      refresh: routeRefresh,
    );
  }

  final PassengerTrips _trips;
  final TripRequest? _request;
  final Trip? _resumed;
  final DateTime Function() _now;
  late final LegRoute _leg;

  TripPhase _phase = const SearchingDriver();
  Trip? _trip;
  String? _tripId;
  String? _notice;
  StreamSubscription<Trip?>? _subscription;
  Timer? _searchTimer;
  Timer? _signalTimer;
  Timer? _retryTimer;

  // Measured with this phone's clock, so a wrong clock cannot fake it.
  DateTime? _positionSeenAt;
  DateTime? _positionStamp;
  bool _started = false;
  bool _busy = false;
  bool _disposed = false;

  /// The trip as last received, with its pickup and destination.
  Trip? get trip => _trip;

  @override
  TripPhase get phase => _phase;

  @override
  GeoCoordinate? get vehicle {
    final trip = _trip;
    return trip != null && trip.status.hasDriver ? trip.driverPosition : null;
  }

  @override
  double get heading => _trip?.driverHeading ?? 0;

  @override
  List<GeoCoordinate>? get remainingRoute => _leg.path;

  @override
  double get progress => _leg.progress;

  @override
  TripDriver? get driver => _trip?.driver;

  @override
  String? get notice => _notice ?? (signalLost ? _noSignalMessage : null);

  /// The assigned taxi stopped sending its position.
  bool get signalLost {
    final seen = _positionSeenAt;
    final trip = _trip;
    return seen != null &&
        trip != null &&
        trip.status.hasDriver &&
        _now().difference(seen) > driverSignalTimeout;
  }

  @override
  bool get canCancel =>
      !_busy &&
      _tripId != null &&
      switch (_trip?.status) {
        TripStatus.searching ||
        TripStatus.accepted ||
        TripStatus.arrived => true,
        _ => false,
      };

  @override
  bool get canFinish => !_busy && _trip?.status == TripStatus.onBoard;

  @override
  void start() {
    if (_started) return;
    _started = true;
    final resumed = _resumed;
    if (resumed != null) {
      _follow(resumed.id);
      _onTrip(resumed);
    } else {
      unawaited(_send());
    }
  }

  Future<void> _send() async {
    final request = _request;
    if (request == null) return;
    try {
      final id = await _trips.request(request);
      if (_disposed) return;
      _follow(id);
    } on TripAlreadyOpen catch (error) {
      // A trip this screen lost track of, e.g. one accepted while the
      // phone was offline: show it instead of a dead end.
      await _attachToOpenTrip(error);
    } on TripException catch (error) {
      _fail(error.message);
    }
  }

  Future<void> _attachToOpenTrip(TripException reason) async {
    final Trip? open;
    try {
      open = await _trips.activeTrip();
    } on TripException catch (error) {
      _fail(error.message);
      return;
    }
    if (_disposed) return;
    if (open == null) {
      _fail(reason.message);
      return;
    }
    _follow(open.id);
    _onTrip(open);
  }

  void _fail(String message) {
    if (_disposed) return;
    _phase = TripFailed(message);
    notifyListeners();
  }

  void _follow(String id) {
    _tripId = id;
    _retryTimer?.cancel();
    _retryTimer = null;
    unawaited(_subscription?.cancel());
    _subscription = _trips
        .watch(id)
        .listen(_onTrip, onError: _onWatchError, cancelOnError: true);
  }

  /// Cancel the failed subscription even if its source can emit again.
  void _onWatchError(Object error) {
    log('Trip updates failed: $error', name: 'ztaxi.trips');
    if (_disposed) return;
    _subscription = null;
    _notice = _lostMessage;
    _retryTimer?.cancel();
    _retryTimer = Timer(_retryDelay, () {
      final id = _tripId;
      if (!_disposed && id != null) _follow(id);
    });
    notifyListeners();
  }

  void _onTrip(Trip? trip) {
    if (_disposed) return;
    if (trip == null) {
      _stopFollowing();
      _phase = const TripFailed('Este viaje ya no existe.');
      notifyListeners();
      return;
    }
    _trip = trip;
    if (_notice == _lostMessage) _notice = null;
    _watchSearchTimeout(trip);
    _watchSignal(trip);
    _leg.follow(trip.status, trip.driverPosition, switch (trip.status) {
      TripStatus.accepted => trip.pickup,
      TripStatus.onBoard => trip.destination,
      _ => null,
    });
    // A closed trip keeps being followed: if the server refuses a change
    // sent offline, the document goes back and the screen with it.
    _refresh();
  }

  void _refresh() {
    final trip = _trip;
    if (_disposed || trip == null) return;
    _phase = switch (trip.status) {
      TripStatus.searching => const SearchingDriver(),
      TripStatus.accepted => DriverApproaching(etaSeconds: _leg.etaSeconds),
      TripStatus.arrived => const DriverArrived(),
      TripStatus.onBoard => OnTrip(
        remainingSeconds: trip.destination == null ? null : _leg.etaSeconds,
        hasDestination: trip.destination != null,
      ),
      TripStatus.finished => const TripFinished(),
      TripStatus.cancelled => const TripCancelled(),
      TripStatus.cancelledByDriver => const TripCancelled(byDriver: true),
      TripStatus.noTaxi => const TripFailed(_noTaxiMessage),
    };
    notifyListeners();
  }

  /// Gives up when no taxi accepted within [tripSearchTimeout] of the
  /// request, counted from the server time when it is known.
  void _watchSearchTimeout(Trip trip) {
    if (trip.status != TripStatus.searching) {
      _searchTimer?.cancel();
      _searchTimer = null;
      return;
    }
    if (_searchTimer != null) return;
    final created = trip.createdAt ?? _now();
    var wait = created.add(tripSearchTimeout).difference(_now());
    if (wait.isNegative) wait = Duration.zero;
    _searchTimer = Timer(wait, () => unawaited(_giveUp()));
  }

  void _watchSignal(Trip trip) {
    if (!trip.status.hasDriver) {
      _signalTimer?.cancel();
      _signalTimer = null;
      _positionSeenAt = null;
      return;
    }
    if (_positionSeenAt == null || trip.driverPositionAt != _positionStamp) {
      _positionSeenAt = _now();
      _positionStamp = trip.driverPositionAt;
    }
    _signalTimer ??= Timer.periodic(_signalCheck, (_) => _refresh());
  }

  Future<void> _giveUp() async {
    final id = _tripId;
    if (id == null || _trip?.status != TripStatus.searching) return;
    try {
      await _trips.giveUp(id);
    } on TripException catch (error) {
      // A taxi may have accepted at the last second; the update shows it.
      log('Could not give up: ${error.message}', name: 'ztaxi.trips');
    }
  }

  @override
  void cancel() {
    final id = _tripId;
    if (id == null || !canCancel) return;
    unawaited(_run(() => _trips.cancel(id)));
  }

  @override
  void finish() {
    final id = _tripId;
    if (id == null || !canFinish) return;
    unawaited(_run(() => _trips.finish(id)));
  }

  Future<void> _run(Future<void> Function() action) async {
    _busy = true;
    _notice = null;
    notifyListeners();
    try {
      await action();
    } on TripException catch (error) {
      if (!_disposed) _notice = error.message;
    } finally {
      _busy = false;
      if (!_disposed) notifyListeners();
    }
  }

  void _stopFollowing() {
    _searchTimer?.cancel();
    _searchTimer = null;
    _signalTimer?.cancel();
    _signalTimer = null;
    _retryTimer?.cancel();
    _retryTimer = null;
    unawaited(_subscription?.cancel());
    _subscription = null;
  }

  @override
  void dispose() {
    _disposed = true;
    _stopFollowing();
    _leg.dispose();
    super.dispose();
  }
}
