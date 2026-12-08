# Mapas de Ztaxi

La aplicación usa Flutter y `maplibre_gl` 0.27.1. En Android e iOS el mapa lo renderiza MapLibre Native; Chrome sirve para comprobar la interfaz con MapLibre GL JS. No se usa una página React ni mapcn dentro de una WebView.

## Probar ahora

Desde la carpeta del proyecto:

```powershell
flutter pub get
flutter run -d chrome
```

La entrada predeterminada es una demo aislada: teléfono `0990000000`, código `123456`. No inicializa Firebase ni crea sesiones o SMS. Flujo de la demo:

1. Elige la recogida moviendo el mapa bajo el pin fijo del centro («Te recogemos aquí»).
   - También puedes tocar un punto, o usar el botón amarillo de ubicación (GPS; pide permiso solo al tocarlo).
   - Si estás fuera del área de prueba, la app indica a cuántos km de Zamora estás y no cambia el punto.
   - Para el destino, toca «¿A dónde vas?» y mueve el mapa igual.
2. El mapa conserva los puntos marcados. La dirección de cada punto aparece si hay un proveedor configurado; en caso contrario se muestran sus coordenadas.
3. Con solo la recogida, «Pedir Ztaxi» pide el taxi. Con un destino marcado, puedes revisar ambos puntos y pedirlo aunque la ruta por calles esté desactivada. Cuando hay ruta, se muestran la distancia y el tiempo. La app informa de la tarifa fija habitual del conductor.
4. «Pedir Ztaxi» simula la búsqueda, llegada y viaje. Si hay ruta por calles, el taxi la recorre con una animación acelerada. Sin ruta, el taxi aparece en la recogida tras una pausa y puedes terminar el viaje con «Llegué a mi destino». La demo funciona en memoria, sin conductores reales ni cobros.
5. En el menú del mapa, «Ingresar como taxista» abre el registro de taxista de prueba. Se guarda solo en memoria mientras la app está abierta y nadie lo revisa.
6. Al terminar el registro, «Probar la pantalla del taxista» abre la pantalla real del taxista con pedidos simulados: «Conectarme», un pedido cercano a los pocos segundos, «Aceptar», «Llegué», «Empezar viaje» y «Terminar viaje». El taxi de la demo no se mueve.

El rectángulo permitido es un área técnica de prueba alrededor de Zamora, no un límite administrativo ni una zona de servicio aprobada. Si no hay ruta por calles, la app lo dice: nunca dibuja una línea recta como si fuera una ruta.

## Rutas y direcciones

La consulta de rutas y direcciones está desactivada por defecto en la demo y en el modo con servidor. Ambos permiten marcar puntos con GPS, por lo que se exige una URL HTTPS explícita, sin credenciales, consulta, fragmento ni redirecciones. La app bloquea `router.project-osrm.org`, `routing.openstreetmap.de` y `nominatim.openstreetmap.org`.

Antes de activar consultas con datos personales, el equipo debe elegir una instancia propia o un proveedor aprobado y revisar sus condiciones, el tratamiento y retención de coordenadas y las transferencias internacionales. Cada variable se puede configurar de forma independiente con el servidor aprobado. La URL es visible en la aplicación distribuida y debe estar libre de secretos.

```powershell
flutter build apk --release --dart-define=ZTAXI_OSRM_URL=https://rutas.ejemplo --dart-define=ZTAXI_NOMINATIM_URL=https://direcciones.ejemplo
```

Si se habilitan, OSRM recibe las coordenadas de origen y destino y Nominatim recibe las del punto consultado con cuatro decimales. Las respuestas se guardan en memoria y cada cliente limita la frecuencia. MapLibre sigue solicitando teselas y recursos cartográficos para el área visible a OpenFreeMap y Terrain Tiles.

## Probar en Android

Se necesitan Android SDK con API 36, JDK 21 y un dispositivo o emulador. Flutter debe usar JDK 21: el plugin `maplibre_gl` compila con Java 21 y el lint de AGP 9 falla con JDK 17. El proyecto usa AGP 9.3.1, Gradle 9.5.0 y Kotlin 2.4.20 (Flutter 3.50 exige Gradle ≥ 9.3.1). Jetifier está desactivado porque ninguna dependencia usa las antiguas librerías de soporte. El plugin elige el motor OpenGL de MapLibre Native.

Para generar una APK e instalarla a mano en un teléfono:

```powershell
flutter config --jdk-dir="RUTA_A_JDK_21"
flutter build apk --release
```

El archivo queda en `build\app\outputs\flutter-apk\app-release.apk`. Esa APK está firmada con la clave de depuración local: sirve para pruebas, no para publicar.

```powershell
flutter doctor
flutter devices
flutter run -d ID_DEL_DISPOSITIVO
```

Reemplaza `ID_DEL_DISPOSITIVO` por el identificador que muestra `flutter devices`. En esta máquina faltaba Android SDK al comenzar la integración; la prueba web no demuestra el rendimiento ni la compatibilidad nativa. Para iOS se requiere macOS/Xcode y la versión mínima del proyecto es iOS 15 por las dependencias existentes de Firebase (MapLibre admite iOS 13).

La compilación de distribución todavía necesita firma propia. La firma de depuración del repositorio original no debe utilizarse para publicar.

## Modo con servidor

`flutter build apk --release --dart-define=ZTAXI_DEMO=false` usa el proyecto de Firebase de pruebas `taxi-zamora-pruebas` (Firestore en `us-east1`). Solo funciona en Android e iOS: en web muestra un aviso de configuración.

- **Pasajeros:** no tienen pantalla de acceso. La app abre una cuenta anónima, pide el nombre y, si el pasajero quiere, un celular de contacto sin verificar. Ambos se guardan en `users/{uid}` (`name`, `contact_phone`) y después se entra al mapa.
- **Taxistas:** entran con «¿Eres taxista? Ingresa aquí» o desde el menú del mapa, con su celular y un código SMS. Toda cuenta con teléfono verificado se trata como taxista. La primera vez llenan el registro en tres pasos: sus datos, su vehículo (marca, modelo, año, placa y color) y su cooperativa con el número de unidad. Después ven «Verificación pendiente» hasta que un administrador los aprueba; entonces la pantalla cambia sola a la del taxista, donde se conectan y reciben pedidos. Todas estas pantallas tienen «Cerrar sesión».
- **Aprobar a un taxista:** en la consola, Firestore → `users` → el documento del taxista, cambiar `driver_status` de `pendiente` a `aprobado` después de confirmar sus datos con la cooperativa. La app no puede hacerlo: las reglas solo le dejan escribir `pendiente`.
- **Probar sin SMS:** en la consola (Authentication → Método de acceso → Teléfono) hay números de prueba: `+593 99 000 0000` y `+593 99 000 0001`, ambos con código `123456`.
- **Requisitos del proyecto:** deben estar activos los proveedores **Anónimo** y **Teléfono**. Las huellas SHA-1/SHA-256 de la clave de depuración están registradas en la app Android de Firebase. La inicialización usa `lib/firebase_options.dart`, sin el plugin de Gradle `google-services`.
- **Reglas:** `firestore.rules`.
  - **Perfiles:**
    - Cada persona solo lee y escribe su propio perfil, con límites de tamaño.
    - Un pasajero solo escribe `name`, `contact_phone` y `active_trip` (su viaje abierto, uno a la vez).
    - Un taxista además escribe los datos del registro, y `driver_status` solo como `pendiente`.
    - Los demás campos (por ejemplo, la suscripción) son de los administradores.
  - **Viajes (`trips`):**
    - El pasajero crea su pedido.
    - Solo los taxistas aprobados ven los pedidos que buscan taxi.
    - El primero que acepta se lo lleva, con una tarjeta que debe coincidir con su registro.
    - Cada cambio de estado lo hace solo quien corresponde.
  - **Taxis disponibles (`available_taxis`):** posición aproximada de los taxistas aprobados conectados.
  - **Despliegue:** se despliegan junto con el índice de `firestore.indexes.json` con `firebase deploy --only firestore`. El índice lo necesita la consulta de pedidos de los taxistas.
- **Pendiente:** Cloud Storage no está activado. En proyectos nuevos, Firebase lo exige en el plan Blaze (pago por uso), así que el registro real todavía no pide fotos; la demo sí las pide. Para activarlas: plan Blaze, reglas de Storage que limiten `drivers/{uid}` a su dueño y `acceptsPhotos` en `true` en `FirestoreDriverRepository`.

## Probar un viaje real

Hacen falta dos teléfonos Android con la APK del modo con servidor (`--dart-define=ZTAXI_DEMO=false`), uno de pasajero y otro de taxista. También hacen falta las reglas y el índice desplegados (`firebase deploy --only firestore`).

1. **Taxista:**
   - Entra con el número de prueba `+593 99 000 0001` (código `123456`) y llena el registro.
   - En la consola, cambia su `driver_status` a `aprobado`. La pantalla cambia sola.
   - Toca «Conectarme» y acepta el permiso de ubicación. Aparece una notificación fija «Ztaxi está usando tu ubicación».
2. **Pasajero:**
   - Abre la app, escribe su nombre y espera unos segundos.
   - Ve el taxi en el mapa (en un lugar aproximado) y cuánto tarda el más cercano.
   - Marca la recogida, escribe una referencia si quiere y pide.
3. **Taxista:**
   - Si está a menos de 1 km, el pedido le aparece al instante y el teléfono vibra. Si está más lejos, a los 15 o 30 s.
   - Toca «Aceptar». El pasajero ve su nombre, placa y unidad, y el taxi acercándose por la ruta.
4. **Taxista:** «Llegué» → «Empezar viaje» → «Terminar viaje». El pasajero ve cada paso; con el pasajero a bordo, él también puede terminar el viaje con «Llegué a mi destino».

Otros casos para probar:
- Cancelar desde cada lado.
- Pedir sin taxistas conectados: a los 3 minutos la app avisa.
- Cerrar la app a mitad de viaje: al volver sigue en el viaje.
- Desconectar el internet de un teléfono.

**Qué sale del teléfono del taxista:**
- **Mientras espera:** su posición redondeada a unos 110 m, cada 2 minutos o al cambiar de cuadra (como mucho una vez por minuto). Para el pasajero, el taxi se mueve a saltos.
- **Con un viaje asignado**, la primera posición válida se comparte de inmediato, solo con su pasajero. Después de 30 s, se comparte al desplazarse al menos 150 m en línea recta desde el último envío. Con señal GPS válida, se refresca alrededor de los 60 s aunque el taxi esté detenido.
- **Al desconectarse:** su taxi sale del mapa.

En algunos teléfonos (Xiaomi, Samsung) hay que quitar el ahorro de batería para Ztaxi o Android corta la ubicación.

## Arquitectura

- `GeoCoordinate`: latitud/longitud sin dependencias de Google, MapLibre o Firestore.
- `TripSelection`: conserva recogida y destino, rechaza puntos inválidos y evita revisar un viaje con dos puntos iguales.
- `ZamoraMap`: convierte esas coordenadas al SDK de MapLibre y mantiene una instancia del mapa al editar. También dibuja la ruta, el recorrido del conductor de prueba y el taxi simulado.
- `RouteService` / `AddressService` / `LocationService` (`lib/maps/`): interfaces para rutas, direcciones y GPS. Las implementaciones actuales (OSRM, Nominatim, geolocator) se pueden reemplazar sin tocar las pantallas.
- Estilo del mapa: noche detallado para ubicarse solo mirando. Muestra manzanas y edificios con sombra, relieve de los cerros, bosque y áreas verdes, ríos con nombre, colegios, hospitales y canchas coloreados, jerarquía de calles (avenidas en dorado), senderos y escalinatas, nombres de barrios, lugares con un punto de color por tipo y números de casa al acercar.
- `MapIcons` (`lib/maps/map_icons.dart`): taxi y pines dibujados en código a la densidad de pantalla (sin imágenes de terceros).
- `lib/trips/`: viajes.
  - Modelo y estados del viaje (`trip.dart`).
  - Interfaces `PassengerTrips`, `DriverTrips` y `TaxiAvailability` (`trip_repository.dart`), con una versión en Firestore (`firestore_trips.dart`) y otra en memoria (`in_memory_trips.dart`) que sigue las mismas reglas, para la demo y las pruebas.
  - `TripController` (`trip_controller.dart`) es lo que muestra la pantalla del pasajero. Lo implementan el viaje simulado (`demo_trip.dart`) y el real (`live_trip_controller.dart`).
  - Taxis disponibles y redondeo de su posición (`nearby_taxis.dart`).
  - Ruta del tramo actual (`leg_route.dart`), formato de distancia y tiempo (`trip_format.dart`) y paneles del viaje (`trip_panel.dart`).
- `lib/auth/`: acceso de pasajeros y taxistas. `entryRouteFor` decide la primera pantalla según el tipo de cuenta y `driver_status`.
- `lib/driver/`: registro de taxistas. `DriverApplication` valida los datos sin depender de Firebase ni de la interfaz; `DriverRepository` tiene una versión en memoria para la demo y otra en Firestore para el modo con servidor.
- `lib/driver/` también tiene la jornada del taxista:
  - `DriverShift` maneja conectado o no, pedidos cercanos, viaje en curso y cuándo sube su ubicación. `requestsFor` filtra los pedidos por distancia y antigüedad en el propio teléfono.
  - `DriverHomeScreen` y `driver_panels.dart` son la pantalla.
  - `demo_driver.dart` arma los pedidos simulados de la demo.
- `PositionTracker` (`lib/maps/position_tracker.dart`) sigue el GPS del taxista. En Android usa un servicio en primer plano con notificación.
- Los perfiles conservan sus campos Firestore y el formato `GeoPoint`; las ubicaciones se eligen con el mismo selector de mapa. No requiere migrar la base de datos existente.
- Si se configura OSRM, la ruta por calles viene de esa instancia.

## Licencias y proveedores

| Componente | Condiciones y función |
| --- | --- |
| Elite Taxi | MIT. Se conserva `LICENSE`; también aparece en la pantalla de licencias. |
| maplibre_gl 0.27.1 | BSD de sus componentes, con avisos incluidos en el paquete y en el registro de licencias de Flutter. Permite distribución comercial conservando los avisos; no concede derechos sobre marcas. |
| Estilo Ztaxi | `assets/zamora-night.json`, propio de este proyecto y generado con `node tool/build_map_style.js assets/zamora-night.json` (los colores y capas se editan en el generador, no en el JSON). No copia los estilos CARTO de mapcn ni los estilos de OpenFreeMap. |
| Terrain Tiles (Mapzen, AWS Open Data) | Relieve sombreado de los cerros. Datos abiertos de elevación con atribución a sus fuentes (https://github.com/tilezen/joerd/blob/master/docs/attribution.md). Aparece en «Mapas y licencias». |
| OpenFreeMap | Instancia pública gratuita y con uso comercial permitido según su sitio; fuente vectorial, glifos y atribuciones. No ofrece garantía SLA. El alojamiento puede cambiarse sin cambiar el modelo de viajes. |
| OpenStreetMap | Los datos están bajo ODbL, no MIT. Debe mantenerse la atribución y revisarse ODbL si se redistribuye o modifica una base de datos. |
| OpenMapTiles | Esquema y créditos correspondientes al proveedor. Se conserva su atribución. |
| OSRM | Motor de rutas por calles para una instancia aprobada. Aparece en «Mapas y licencias». |
| Nominatim | Motor de geocodificación para una instancia aprobada. Usa datos ODbL con atribución a OpenStreetMap. El [servicio público de la OSMF](https://operations.osmfoundation.org/policies/nominatim/) queda deshabilitado. |
| geolocator | Acceso al GPS del teléfono (licencia MIT). La ubicación del pasajero solo se usa en el momento para marcar la recogida. La del taxista se comparte solo mientras está conectado: aproximada para el mapa y exacta solo con el pasajero de su viaje. No se guarda el recorrido. |

El mapa necesita conexión. La atribución permanece visible y abre los enlaces y las licencias. El uso de licencias permisivas no elimina los requisitos de privacidad, transporte o publicación de la aplicación.

Fuentes comprobadas el 9 de noviembre de 2026:

- https://pub.dev/packages/maplibre_gl/versions/0.27.1
- https://pub.dev/packages/maplibre_gl/versions/0.27.1/license
- https://openfreemap.org/
- https://openfreemap.org/tos/
- https://www.openstreetmap.org/copyright

## Verificación

```powershell
flutter test
flutter analyze lib test
flutter build web --release
```

Para medir peso, memoria, batería y fluidez se necesita una compilación de perfil/distribución en un teléfono real. Una captura en Chrome no permite prometer mejoras de tamaño o rendimiento frente a Google Maps.

Resultados de esta integración (2 de diciembre de 2026): 38 pruebas aprobadas (geometría y rumbo, íconos del mapa, formato, límite y caché de solicitudes, lectura de OSRM y Nominatim, viaje simulado y paneles). Análisis sin errores en el código nuevo; el análisis global conserva avisos de módulos heredados. APK de distribución generada con JDK 21; la prueba en teléfono la hace el equipo instalando esa APK. Para iOS sigue haciendo falta macOS/Xcode.

Acceso real y registro de taxistas (5 de diciembre de 2026): 97 pruebas aprobadas. Las reglas de Firestore se comprueban aparte contra el emulador (`tool/rules_test`, 16 casos: qué puede escribir un pasajero, que un taxista no se apruebe solo, límites de tamaño y campos de administración). Hay que correrlas antes de cada `firebase deploy --only firestore:rules`.

Viajes reales (5 de diciembre de 2026): 138 pruebas aprobadas.
- Viaje del pasajero de punta a punta, tiempo de espera, cancelaciones de ambos lados y viaje retomado.
- Jornada del taxista: posición aproximada, radio que crece, aceptar, pedido tomado por otro taxi y viaje retomado.
- Paneles del taxista en pantalla chica.
- Lectura de documentos de Firestore.

Las reglas tienen 61 casos en el emulador.
