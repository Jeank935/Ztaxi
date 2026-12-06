import 'package:flutter/foundation.dart';

import '../maps/geo_coordinate.dart';
import 'trip.dart';

/// What the passenger sees of a trip, simulated or real.
sealed class TripPhase {
  const TripPhase();
}

final class SearchingDriver extends TripPhase {
  const SearchingDriver();
}

final class DriverApproaching extends TripPhase {
  const DriverApproaching({this.etaSeconds});

  /// Based on the street route; null until it is known.
  final int? etaSeconds;
}

final class DriverArrived extends TripPhase {
  const DriverArrived();
}

final class OnTrip extends TripPhase {
  const OnTrip({this.remainingSeconds, this.hasDestination = true});

  /// Null while unknown.
  final int? remainingSeconds;

  /// False when the passenger tells the driver where to go.
  final bool hasDestination;
}

final class TripFinished extends TripPhase {
  const TripFinished();
}

final class TripCancelled extends TripPhase {
  const TripCancelled({this.byDriver = false});

  final bool byDriver;
}

final class TripFailed extends TripPhase {
  const TripFailed(this.message);
  final String message;
}

/// Drives the trip screen. [DemoTripController] simulates a taxi;
/// [LiveTripController] follows a real one.
abstract class TripController extends ChangeNotifier {
  TripPhase get phase;

  /// The taxi on the map, while it is assigned to this trip.
  GeoCoordinate? get vehicle;

  /// Compass heading of the taxi, in degrees (0 = north).
  double get heading;

  /// The street route still ahead of the taxi.
  List<GeoCoordinate>? get remainingRoute;

  /// Progress (0..1) of the current leg: approach or ride.
  double get progress;

  bool get canCancel;

  /// The passenger can end the ride themselves.
  bool get canFinish;

  /// The assigned driver, once a taxi accepted.
  TripDriver? get driver;

  /// A problem to show next to the trip, such as a cancellation that did not
  /// reach the server. Null when there is none.
  String? get notice;

  void start();
  void cancel();
  void finish();
}
