import '../maps/geo_coordinate.dart';
import 'trip.dart';

/// A trip operation failed. [message] is Spanish and ready to show.
class TripException implements Exception {
  const TripException(this.message);

  final String message;

  @override
  String toString() => 'TripException: $message';
}

/// Another taxi accepted the request first.
class TripTaken extends TripException {
  const TripTaken()
    : super('Otro taxi tomó este pedido o el pasajero lo canceló.');
}

/// The passenger already has an open trip; [PassengerTrips.activeTrip]
/// returns it.
class TripAlreadyOpen extends TripException {
  const TripAlreadyOpen() : super('Ya tienes un viaje en curso.');
}

/// Trips as the passenger uses them.
abstract interface class PassengerTrips {
  /// Sends the request and returns the trip id. Throws [TripException].
  Future<String> request(TripRequest request);

  /// The trip, or null if it no longer exists.
  Stream<Trip?> watch(String tripId);

  /// The passenger's open trip, to resume it after the app restarts.
  Future<Trip?> activeTrip();

  /// Cancels before boarding. Throws [TripException].
  Future<void> cancel(String tripId);

  /// No taxi accepted in time. Throws [TripException].
  Future<void> giveUp(String tripId);

  /// Ends a ride the driver did not close. Throws [TripException].
  Future<void> finish(String tripId);
}

/// Trips as the driver uses them.
abstract interface class DriverTrips {
  /// Requests still looking for a taxi, from every passenger.
  Stream<List<Trip>> watchOpenRequests();

  Stream<Trip?> watch(String tripId);

  /// The driver's open trip, to resume it after the app restarts.
  Future<Trip?> activeTrip();

  /// Takes the request. Throws [TripTaken] if another taxi got it first,
  /// or [TripException].
  Future<void> accept(String tripId, TripDriver card);

  /// Moves the trip to [status]: arrived, on board, finished or cancelled
  /// by the driver. Throws [TripException].
  Future<void> advance(String tripId, TripStatus status);

  /// Shares the exact position with the passenger. Failures are logged and
  /// the next position is sent anyway.
  Future<void> sharePosition(
    String tripId,
    GeoCoordinate position,
    double heading,
  );
}

/// Where a waiting driver appears on passengers' maps.
abstract interface class TaxiAvailability {
  /// [position] must already be approximate.
  Future<void> publish(GeoCoordinate position, int heading);

  /// Removes the taxi from passengers' maps.
  Future<void> withdraw();
}
