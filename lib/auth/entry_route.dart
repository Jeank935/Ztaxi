/// Primera pantalla que ve alguien con la sesión ya abierta.
enum EntryRoute { passengerOnboarding, passengerHome, driverHome }

/// Los pasajeros usan una cuenta anónima, sin pantallas de acceso. Los
/// conductores entran con su teléfono verificado, así que una cuenta que no
/// es anónima siempre es de conductor. Un pasajero sin nombre guardado
/// todavía tiene que decir cómo se llama.
EntryRoute entryRouteFor({
  required bool isAnonymous,
  required Map<String, dynamic>? profile,
}) {
  if (!isAnonymous) return EntryRoute.driverHome;
  final name = profile?['name'];
  final hasName = name is String && name.trim().isNotEmpty;
  return hasName ? EntryRoute.passengerHome : EntryRoute.passengerOnboarding;
}
