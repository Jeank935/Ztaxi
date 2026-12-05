# Mapas de Ztaxi

La aplicación usa Flutter y `maplibre_gl` 0.27.1. En Android e iOS el mapa lo renderiza MapLibre Native; Chrome sirve para comprobar la interfaz con MapLibre GL JS. No se usa una página React ni mapcn dentro de una WebView.

## Probar ahora

Desde la carpeta del proyecto:

```powershell
flutter pub get
flutter run -d chrome
```

La entrada predeterminada es una demo aislada: teléfono `0990000000`, código `123456`. No inicializa Firebase ni crea sesiones o SMS. Flujo de la demo:

1. Elige la recogida y el destino tocando el mapa, usando su centro o con «Usar mi ubicación» (GPS; pide permiso de ubicación solo al tocarlo). Si estás fuera del área de prueba, la app indica a cuántos km de Zamora estás y no cambia el punto.
2. Cada punto muestra su dirección (calle, número y barrio cuando existen) en lugar de coordenadas.
3. Con solo la recogida, «Pedir Ztaxi» pide el taxi; el destino es opcional y se le puede decir al conductor. Si se marca destino, «Ver ruta y pedir» dibuja la ruta por calles con distancia y tiempo. **La app no muestra precio:** en Zamora casi no se usa taxímetro y cada conductor cobra su tarifa fija habitual, acordada con el pasajero.
4. «Solicitar Ztaxi de prueba» simula el viaje: un pulso en la recogida mientras busca, un taxi visto desde arriba que gira con las calles y se acerca por la ruta (que se acorta detrás de él), llegada, viaje y fin. La cámara acompaña al taxi y la animación va más rápido que el tiempo real. No hay conductores reales, no se guarda nada y no se cobra.
5. En el menú del mapa, «Ingresar como taxista» abre el registro de taxista de prueba. Se guarda solo en memoria mientras la app está abierta y nadie lo revisa.

El rectángulo permitido es un área técnica de prueba alrededor de Zamora, no un límite administrativo ni una zona de servicio aprobada. Si no hay ruta por calles, la app lo dice: nunca dibuja una línea recta como si fuera una ruta.

## Rutas y direcciones

Se usan servicios públicos con datos de OpenStreetMap, revisados el 2 de diciembre de 2026, solo para pruebas con pocos usuarios:

| Servicio | Uso | Condiciones que se cumplen en la app |
| --- | --- | --- |
| Servidor de demostración de OSRM (`router.project-osrm.org`) | Ruta en auto entre dos puntos | Máximo 1 solicitud/s, uso razonable y **no comercial**, sin garantías. |
| Nominatim (`nominatim.openstreetmap.org`) | Dirección de un punto (geocodificación inversa) | Máximo 1 solicitud/s, solo consultas que dispara el usuario (sin autocompletar), respuestas en caché, User-Agent propio de la app y atribución visible. |

`lib/maps/osm_client.dart` limita las solicitudes a 1 por segundo, guarda las respuestas en caché e identifica la app con su User-Agent. **Antes de un lanzamiento público o comercial** hay que usar instancias propias (o un proveedor con contrato) y, si es posible, un backend intermedio. Se cambian sin tocar el código:

```powershell
flutter build apk --release --dart-define=ZTAXI_OSRM_URL=https://rutas.ejemplo --dart-define=ZTAXI_NOMINATIM_URL=https://direcciones.ejemplo
```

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
- **Taxistas:** entran con «¿Eres taxista? Ingresa aquí» o desde el menú del mapa, con su celular y un código SMS. Toda cuenta con teléfono verificado se trata como taxista. La primera vez llenan el registro en tres pasos: sus datos, su vehículo (marca, modelo, año, placa y color) y su cooperativa con el número de unidad. Después ven «Verificación pendiente» hasta que un administrador los aprueba; entonces la pantalla cambia sola a la del taxista aprobado (provisional hasta la etapa 2). Todas estas pantallas tienen «Cerrar sesión».
- **Aprobar a un taxista:** en la consola, Firestore → `users` → el documento del taxista, cambiar `driver_status` de `pendiente` a `aprobado` después de confirmar sus datos con la cooperativa. La app no puede hacerlo: las reglas solo le dejan escribir `pendiente`.
- **Probar sin SMS:** en la consola (Authentication → Método de acceso → Teléfono) hay números de prueba: `+593 99 000 0000` y `+593 99 000 0001`, ambos con código `123456`.
- **Requisitos del proyecto:** deben estar activos los proveedores **Anónimo** y **Teléfono**. Las huellas SHA-1/SHA-256 de la clave de depuración están registradas en la app Android de Firebase. La inicialización usa `lib/firebase_options.dart`, sin el plugin de Gradle `google-services`.
- **Reglas:** `firestore.rules`. Cada persona solo lee y escribe su propio perfil, con límites de tamaño. Un pasajero solo escribe `name` y `contact_phone`; un taxista además los datos del registro, y `driver_status` solo como `pendiente`. Los demás campos (por ejemplo, la suscripción) son de los administradores. Se despliegan con `firebase deploy --only firestore:rules`.
- **Pendiente:** Cloud Storage no está activado. En proyectos nuevos, Firebase lo exige en el plan Blaze (pago por uso), así que el registro real todavía no pide fotos; la demo sí las pide. Para activarlas: plan Blaze, reglas de Storage que limiten `drivers/{uid}` a su dueño y `acceptsPhotos` en `true` en `FirestoreDriverRepository`. Los viajes siguen simulados hasta la etapa 2.

## Arquitectura

- `GeoCoordinate`: latitud/longitud sin dependencias de Google, MapLibre o Firestore.
- `TripSelection`: conserva recogida y destino, rechaza puntos inválidos y evita revisar un viaje con dos puntos iguales.
- `ZamoraMap`: convierte esas coordenadas al SDK de MapLibre y mantiene una instancia del mapa al editar. También dibuja la ruta, el recorrido del conductor de prueba y el taxi simulado.
- `RouteService` / `AddressService` / `LocationService` (`lib/maps/`): interfaces para rutas, direcciones y GPS. Las implementaciones actuales (OSRM, Nominatim, geolocator) se pueden reemplazar sin tocar las pantallas.
- Estilo del mapa: noche detallado para ubicarse solo mirando. Muestra manzanas y edificios con sombra, relieve de los cerros, bosque y áreas verdes, ríos con nombre, colegios, hospitales y canchas coloreados, jerarquía de calles (avenidas en dorado), senderos y escalinatas, nombres de barrios, lugares con un punto de color por tipo y números de casa al acercar.
- `MapIcons` (`lib/maps/map_icons.dart`): taxi y pines dibujados en código a la densidad de pantalla (sin imágenes de terceros).
- `lib/trips/`: formato de distancia y tiempo (`trip_format.dart`), viaje simulado como máquina de estados con rumbo y ruta restante (`demo_trip.dart`) y paneles del viaje (`trip_panel.dart`).
- `lib/auth/`: acceso de pasajeros y taxistas. `entryRouteFor` decide la primera pantalla según el tipo de cuenta y `driver_status`.
- `lib/driver/`: registro de taxistas. `DriverApplication` valida los datos sin depender de Firebase ni de la interfaz; `DriverRepository` tiene una versión en memoria para la demo y otra en Firestore para el modo con servidor.
- Los perfiles conservan sus campos Firestore y el formato `GeoPoint`; las ubicaciones se eligen con el mismo selector de mapa. No requiere migrar la base de datos existente.
- El antiguo cliente de Google Directions se retiró. Las rutas vienen de OSRM y nunca se sustituyen por una línea recta presentada como ruta.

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
| OSRM (servidor de demostración) | Rutas por calles. Uso razonable y no comercial, máximo 1 solicitud/s, sin garantías de disponibilidad. Aparece en «Mapas y licencias». |
| Nominatim (OSMF) | Direcciones. Política de uso de la OSMF: 1 solicitud/s, caché, User-Agent propio, sin autocompletar ni consultas masivas. Datos ODbL con atribución a OpenStreetMap. |
| geolocator | Acceso al GPS del teléfono (licencia MIT). La ubicación solo se usa en el momento y no se guarda ni se envía a ningún servidor. |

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
