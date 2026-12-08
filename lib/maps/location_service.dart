import 'dart:async';

import 'package:geolocator/geolocator.dart';

import 'geo_coordinate.dart';

class LocationUnavailable implements Exception {
  const LocationUnavailable(this.message, {this.canOpenSettings = false})
    : serviceDisabled = false;

  const LocationUnavailable.serviceOff()
    : message = 'Activa la ubicación de tu teléfono.',
      canOpenSettings = false,
      serviceDisabled = true;

  /// Spanish text ready to show to the user.
  final String message;

  /// True when the user must enable the permission in system settings.
  final bool canOpenSettings;

  /// True when the phone's location service is switched off.
  final bool serviceDisabled;
}

/// Checks that location is on and allowed, asking for the permission when
/// needed. Throws [LocationUnavailable] with a user-facing message.
Future<void> ensureLocationPermission() async {
  if (!await Geolocator.isLocationServiceEnabled()) {
    throw const LocationUnavailable.serviceOff();
  }
  var permission = await Geolocator.checkPermission();
  if (permission == LocationPermission.denied) {
    permission = await Geolocator.requestPermission();
  }
  switch (permission) {
    case LocationPermission.denied:
      throw const LocationUnavailable(
        'Ztaxi necesita permiso de ubicación para usar tu posición.',
      );
    case LocationPermission.deniedForever:
      throw const LocationUnavailable(
        'El permiso de ubicación está bloqueado. Actívalo en Ajustes.',
        canOpenSettings: true,
      );
    case LocationPermission.whileInUse ||
        LocationPermission.always ||
        LocationPermission.unableToDetermine:
      break;
  }
}

abstract interface class LocationService {
  /// Throws [LocationUnavailable] with a user-facing message.
  Future<GeoCoordinate> currentPosition();

  Future<void> openSettings();
}

class DeviceLocationService implements LocationService {
  const DeviceLocationService();

  @override
  Future<GeoCoordinate> currentPosition() async {
    await ensureLocationPermission();
    try {
      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 15),
        ),
      );
      return GeoCoordinate(position.latitude, position.longitude);
    } on TimeoutException {
      throw const LocationUnavailable(
        'No se pudo obtener tu ubicación a tiempo. Inténtalo otra vez.',
      );
    } on LocationServiceDisabledException {
      throw const LocationUnavailable.serviceOff();
    } on PermissionDeniedException {
      throw const LocationUnavailable(
        'Ztaxi necesita permiso de ubicación para usar tu posición.',
      );
    } on Exception {
      throw const LocationUnavailable(
        'No se pudo obtener tu ubicación. Inténtalo otra vez.',
      );
    }
  }

  @override
  Future<void> openSettings() async {
    await Geolocator.openAppSettings();
  }
}
