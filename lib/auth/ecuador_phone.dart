/// Celulares de Ecuador: +593 seguido de 9 dígitos que empiezan con 9.
const ecuadorCountryCode = '+593';

/// Mensaje para un número que no es un celular de Ecuador.
const invalidEcuadorMobileMessage =
    'Escribe un celular de Ecuador, por ejemplo 0991234567.';

const _bareCountryCode = '593';
const _nationalLength = 9;
final _separators = RegExp(r'[\s\-().]');
final _nationalMobile = RegExp(r'^9\d{8}$');

/// Convierte un celular ecuatoriano al formato internacional E.164
/// (`+593991234567`), que es el que pide Firebase.
///
/// Acepta cómo lo escribe la gente: `0991234567`, `991234567`,
/// `+593 99 123 4567` o `593-99-123-4567`. Devuelve `null` si no es un
/// celular de Ecuador (fijos, números incompletos u otros países).
String? toEcuadorMobileE164(String input) {
  final national = _nationalPart(input.replaceAll(_separators, ''));
  if (national == null) return null;
  final digits = national.startsWith('0') ? national.substring(1) : national;
  return _nationalMobile.hasMatch(digits) ? '$ecuadorCountryCode$digits' : null;
}

String? _nationalPart(String compact) {
  if (compact.startsWith(ecuadorCountryCode)) {
    return compact.substring(ecuadorCountryCode.length);
  }
  if (compact.startsWith('+')) return null;
  final hasBareCode =
      compact.startsWith(_bareCountryCode) &&
      compact.length >= _bareCountryCode.length + _nationalLength;
  return hasBareCode ? compact.substring(_bareCountryCode.length) : compact;
}

/// Muestra un número E.164 de Ecuador como se escribe en el país:
/// `+593991234567` → `099 123 4567`. Cualquier otro valor se devuelve igual.
String formatEcuadorMobile(String e164) {
  if (!e164.startsWith(ecuadorCountryCode)) return e164;
  final digits = e164.substring(ecuadorCountryCode.length);
  if (!_nationalMobile.hasMatch(digits)) return e164;
  final national = '0$digits';
  return '${national.substring(0, 3)} '
      '${national.substring(3, 6)} '
      '${national.substring(6)}';
}
