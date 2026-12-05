# Base de Ztaxi

Código importado de [Elite Taxi](https://github.com/yazan-alsamman/Taxi-app-Elite-), revisión `b06de5165b9cf66f88c7d0e1dde0917c7c8ceb1d`. Se conserva su licencia MIT en `LICENSE`, incluidos sus avisos de copyright.

Este repositorio contiene la base Flutter original, pendiente de adaptar y validar para Ztaxi. La importación no equivale a una aplicación lista para producción.

## Configuración pendiente

- Firebase: hay un proyecto propio de pruebas, `taxi-zamora-pruebas`, configurado con FlutterFire y con reglas en `firestore.rules` (consulta «Modo con servidor» en `MAPAS.md`). Para publicar se creará un proyecto de producción cuando la app tenga nombre definitivo.
- La nueva pantalla usa MapLibre/OpenFreeMap y ya no requiere claves de Google Maps.
- Revisar restricciones, permisos y facturación de los servicios elegidos antes de usarlos.
- Los resultados de compilación, configuraciones locales y archivos de firma no se versionan.

## Trabajo pendiente antes de un piloto

El código de origen tiene funciones incompletas y problemas conocidos: la solicitud de viajes y el acceso real necesitan trabajo. Se retiraron las pantallas heredadas de tarjetas y el código que guardaba número y CVV en Firestore (colección `users/{uid}/cards`), junto con la dependencia `flutter_credit_card`. Si un proyecto de Firebase llegó a usar esa colección, sus datos deben borrarse. Los pagos con tarjeta, cuando se implementen, deben pasar por una pasarela con tokenización; la app nunca debe guardar número ni CVV.

El paquete Dart se llama `ztaxi`. El `applicationId` de Android (`com.example.elite_taxi_app`) y el bundle de iOS (`com.example.eliteTaxiApp`) son provisionales y así están registrados en el proyecto de pruebas de Firebase. Se cambian cuando la app tenga nombre definitivo y antes de publicar, porque después ya no se pueden modificar en las tiendas. Al cambiarlos hay que registrar la app nueva en Firebase y volver a correr `flutterfire configure`.

El acceso heredado (pantalla de teléfono con país Siria y verificación con PIN) se reemplazó por el acceso descrito en `PRODUCT.md`. Consulta `SETUP.md` para la guía original. Los viajes y los pagos con servicios reales siguen sin validarse.
