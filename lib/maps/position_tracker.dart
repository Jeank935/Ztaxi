import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

import 'geo_coordinate.dart';
import 'location_service.dart';

/// Follows the phone's position while a driver works.
abstract interface class PositionTracker {
  /// Throws [LocationUnavailable] when location is off or not allowed.
  Future<void> prepare();

  /// Positions while listened to. Errors are [LocationUnavailable].
  Stream<GeoCoordinate> watch();
}

/// Below this movement the phone sends no new position.
const _distanceFilterMeters = 10;

class DevicePositionTracker implements PositionTracker {
  const DevicePositionTracker();

  @override
  Future<void> prepare() => ensureLocationPermission();

  @override
  Stream<GeoCoordinate> watch() => Geolocator.getPositionStream(
    locationSettings: _settings(),
  ).transform(
    StreamTransformer.fromHandlers(
      handleData:
          (position, sink) =>
              sink.add(GeoCoordinate(position.latitude, position.longitude)),
      handleError: (error, stackTrace, sink) {
        sink.addError(
          error is LocationServiceDisabledException
              ? const LocationUnavailable('Activa la ubicación de tu teléfono.')
              : const LocationUnavailable(
                'Se perdió tu ubicación. Revisa que el GPS esté activo.',
              ),
          stackTrace,
        );
      },
    ),
  );

  /// On Android a foreground service keeps the position coming while the
  /// driver uses other apps; Android requires its visible notification.
  static LocationSettings _settings() {
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      return AndroidSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: _distanceFilterMeters,
        intervalDuration: const Duration(seconds: 5),
        foregroundNotificationConfig: const ForegroundNotificationConfig(
          notificationTitle: 'Ztaxi está usando tu ubicación',
          notificationText:
              'Mientras estés disponible o en un viaje. Desconéctate para '
              'dejar de compartirla.',
          notificationChannelName: 'Ubicación del taxista',
          enableWakeLock: true,
          setOngoing: true,
        ),
      );
    }
    return const LocationSettings(
      accuracy: LocationAccuracy.high,
      distanceFilter: _distanceFilterMeters,
    );
  }
}
