import '../driver/driver_status.dart';

/// Primera pantalla que ve alguien con la sesión ya abierta.
enum EntryRoute {
  passengerOnboarding,
  passengerHome,
  driverRegistration,
  driverPending,
  driverHome,
}

/// Los pasajeros usan una cuenta anónima, sin pantallas de acceso. Los
/// conductores entran con su teléfono verificado, así que una cuenta que no
/// es anónima siempre es de conductor: se registra, espera la aprobación de
/// un administrador y después entra a su pantalla. Un pasajero sin nombre
/// guardado todavía tiene que decir cómo se llama.
EntryRoute entryRouteFor({
  required bool isAnonymous,
  required Map<String, dynamic>? profile,
}) {
  if (!isAnonymous) {
    return switch (profile?['driver_status']) {
      DriverStatus.approved => EntryRoute.driverHome,
      DriverStatus.pending => EntryRoute.driverPending,
      _ => EntryRoute.driverRegistration,
    };
  }
  final name = profile?['name'];
  final hasName = name is String && name.trim().isNotEmpty;
  return hasName ? EntryRoute.passengerHome : EntryRoute.passengerOnboarding;
}
