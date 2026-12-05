/// Estado del registro de un taxista en `users/{uid}.driver_status`.
///
/// La app solo puede escribir [pending]. Un administrador lo cambia a
/// [approved] desde la consola de Firebase, después de confirmar los datos
/// con la cooperativa; `firestore.rules` impide que la app lo haga.
abstract final class DriverStatus {
  static const pending = 'pendiente';
  static const approved = 'aprobado';
}
