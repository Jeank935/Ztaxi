# Prueba local de un viaje con dos Android

La prueba abre las pantallas del modo con servidor usando Firebase Auth y Firestore en el equipo. Usa datos ficticios, conserva los emuladores en la misma sesión y deja desactivadas las consultas de rutas y direcciones. El mapa sigue descargando teselas y otros recursos cartográficos para el área visible.

## Preparación

Usa Flutter, Firebase CLI, Java 21 o posterior y dos AVD. Para compilar, comprueba en `flutter doctor -v` que Flutter usa Java 21 o posterior. Ejecuta desde la raíz del repositorio:

```powershell
firebase emulators:start --config firebase.local.json --project demo-ztaxi --only 'auth,firestore'
```

Deja esa terminal abierta. En otra, compila una vez. Ajusta la ruta de `adb` si instalaste Android SDK en otra carpeta. Usa los dos identificadores que muestre `adb devices`.

```powershell
flutter pub get --enforce-lockfile
flutter build apk --debug --target lib/main_local_android.dart --no-pub
$adb = Join-Path $env:LOCALAPPDATA 'Android/Sdk/platform-tools/adb.exe'
& $adb devices
$taxista = 'emulator-5554'
$pasajero = 'emulator-5556'
$apk = 'build/app/outputs/flutter-apk/app-debug.apk'
& $adb -s $taxista install -r $apk
& $adb -s $pasajero install -r $apk
& $adb -s $taxista emu geo fix -78.95700 -4.06840
& $adb -s $pasajero emu geo fix -78.95670 -4.06910
```

La entrada solo funciona en debug para Android y se conecta a los puertos locales 9099 y 8085 a través de `10.0.2.2`. Los emuladores de Firebase escuchan únicamente en la interfaz de loopback. Usa AVD reservados para pruebas. La APK conserva el identificador de la compilación normal y `install -r` la reemplaza en esos AVD, conservando sus datos de aplicación.

## Viaje entre pasajero y taxista

1. En la app del taxista, toca la opción de acceso para taxistas y escribe `0990000001`. Pide el código. Introduce el que devuelve `./tool/local_android_driver.ps1 -Accion Codigo`. El código cambia al solicitarlo y lo genera el emulador sin enviar SMS.
2. Completa y envía el registro con datos ficticios, por ejemplo, **Taxista de prueba**, **Chevrolet**, **Aveo**, **2018**, **ZTX-001**, **Amarillo**, **Cooperativa de prueba**, unidad **00**. Comprueba que la app muestra el estado pendiente. Ejecuta `./tool/local_android_driver.ps1 -Accion Aprobar`. Cuando cambie la pantalla, toca «Conectarme» y permite la ubicación precisa.
3. En la app del pasajero, crea un perfil con el nombre **Pasajera de prueba**. Usa el botón de ubicación para marcar la recogida y elige un destino diferente. Después de revisar los puntos, pide el taxi aunque no haya una ruta por calles.
4. En el Android del taxista, acepta el pedido. Comprueba que aparece la recogida exacta y que en el Android del pasajero se muestran la placa y la unidad. Completa «Llegué», «Empezar viaje» y «Terminar viaje». En el Android del pasajero, comprueba que los estados cambian y finalmente aparece la opción «Listo».

## Reconexión y reapertura

Repite la prueba con un viaje abierto. Desconecta el Wi-Fi y los datos móviles de uno de los AVD desde el panel de Android. Comprueba qué estado aparece, anota el resultado y vuelve a activar la conexión. Para cerrar y reabrir el proceso del pasajero, puedes ejecutar:

```powershell
$app = 'com.example.elite_taxi_app'
& $adb -s $pasajero shell am force-stop $app
& $adb -s $pasajero shell am start -n "$app/.MainActivity"
```

Con la conexión restablecida, comprueba que la app reanuda el mismo viaje y que recibe las transiciones siguientes. Repite con el taxista. Mantén abierta la sesión de Firebase durante ambas operaciones.

Esta prueba usa `firestore.rules` y la configuración de `firestore.indexes.json`. El emulador no exige índices compuestos, por lo que su disponibilidad requiere una comprobación separada. [Diferencias de Firestore Emulator](https://firebase.google.com/docs/emulator-suite/connect_firestore#how_the_cloud_firestore_emulator_differs_from_production).

Si el Android virtual del taxista muestra «Activa la ubicación de tu teléfono» después de conceder el permiso, revisa el estado del proveedor de ubicación del AVD. En la prueba API 37 fue necesario activar la precisión de ubicación de Google en el AVD del taxista y desconectar y volver a conectar el turno. Esta opción pertenece a Android y tiene su propio tratamiento de datos. Usa solo coordenadas ficticias y restablece la configuración del AVD al terminar.

## Resultado del 7 de diciembre de 2026

Se ejecutó la APK de depuración en dos AVD Android API 37 con el mismo entorno `demo-ztaxi`. Se usaron nombres, teléfonos, referencias, placa y puntos ficticios. El código de acceso y la aprobación del taxista se procesaron en emuladores locales.

| Comprobación | Resultado observado |
| --- | --- |
| Oferta de viaje | El taxista vio una zona de recogida aproximada y la etiqueta «Pasajero». La oferta no contenía nombre, referencia ni destino. La base local separó el documento de oferta del privado. |
| Viaje asignado | Tras aceptar, el taxista recibió la referencia y el destino del viaje. El pasajero vio la placa y unidad del taxista. Una cuenta anónima ajena recibió HTTP 403 al consultar el documento privado. |
| Corte de señal | Se apagaron Wi-Fi y datos del AVD pasajero. Apareció el aviso de ubicación desactualizada. Con la red de nuevo disponible, el aviso desapareció y se mantuvo el viaje. |
| Reapertura | Se cerró a la fuerza y relanzó cada app con red disponible. Ambos procesos recuperaron el mismo viaje aceptado. El pasajero siguió recibiendo los cambios de estado tras reabrir. |
| Fin del viaje | El taxista marcó llegada, inicio y finalización. El pasajero recibió las transiciones correspondientes y volvió al mapa pulsando «Listo». |

También pasaron 154 pruebas de Flutter y 74 casos de reglas en el emulador Firestore. Las reglas rechazaron la lectura privada por el taxista una vez terminado el viaje.

Queda pendiente la reapertura iniciada sin conexión, la validación en teléfonos físicos y la consulta del índice compuesto en Firestore de pruebas en la nube. La caché de Firestore del modo de prueba no conserva datos de viajes en disco para recuperarlos tras un cierre sin conexión.
