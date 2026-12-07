# Ztaxi

Aplicación móvil de pasajeros y conductores para Zamora, Ecuador. Se mantiene Flutter como plataforma, con Android como primera prueba y compatibilidad iOS por validar.

Estado (5 de diciembre de 2026): la demo tiene mapa, selección de puntos, un viaje simulado y la pantalla del taxista con pedidos simulados, con acceso simulado antes del mapa por decisión del usuario. Para consultar rutas y direcciones se debe [configurar un proveedor HTTPS aprobado](MAPAS.md). El modo con servidor tiene acceso real (pasajeros anónimos, taxistas por SMS), el registro de taxistas con aprobación de un administrador y **viajes reales**: el pasajero pide, los taxistas conectados cerca reciben el pedido, el primero que acepta se lo lleva y el pasajero lo ve llegar. Falta probarlo con taxistas en la calle, pulir detalles y decidir lo pendiente de `PLAN-PASO-2.md` (por ejemplo, cómo se cobra la suscripción y qué pasa si un taxista no paga).

Preferencias confirmadas: interfaz sencilla en español, mapa oscuro gris azulado, pocas etiquetas y puntos de referencia útiles; selección de ubicaciones en el mapa, licencias que permitan uso comercial conservando los avisos.

Precio (decisión del 2 de diciembre de 2026): la app **no estima ni muestra precios**. En Zamora casi no se usa taxímetro; cada conductor cobra su tarifa fija habitual, acordada con el pasajero. La app solo muestra distancia y tiempo, y recuerda que el pago se hace al conductor.

Destino (decisión del 2 de diciembre de 2026): **opcional**. La función principal es pedir el taxi con solo marcar la recogida; el destino se le puede decir al conductor. Si el pasajero lo marca, la app muestra la ruta.

Acceso (decisión del 5 de diciembre de 2026): **el pasajero no inicia sesión**. La app le abre una cuenta anónima de Firebase sin pantallas ni SMS, y solo pide su nombre y, si quiere, un celular de contacto sin verificar. Así las reglas pueden limitar cada pedido a su dueño sin poner fricción. Si aparecen pedidos falsos, la cuenta anónima puede pasar a exigir verificación por SMS sin perder sus datos. Los **taxistas sí inician sesión** con su celular verificado por SMS, porque verán ubicaciones de pasajeros; su aprobación la harán los administradores. Escala prevista del piloto: unos 91 taxistas. El límite del plan gratuito está en las escrituras de ubicación, no en la autenticación, así que la frecuencia con que se envía la ubicación se diseña en la etapa 2.

Nombre e identificador (5 de diciembre de 2026): la app todavía no tiene nombre definitivo; «Ztaxi» es provisional. El identificador de Android/iOS se cambia cuando haya nombre y antes de publicar.

Aspecto del seguimiento: se busca un acabado premium (taxi visto desde arriba que gira con la ruta, movimiento fluido, ruta que se acorta detrás del taxi, cámara que lo acompaña), no figuras básicas.

La autorización vigente es integrar MapLibre nativo, sin reescribir la aplicación a React ni convertir mapcn en una WebView. Los cambios locales preexistentes en el lockfile y registradores de plugins se guardaron en `../migration-backups/ztaxi-before-maplibre.patch` antes de resolver las nuevas dependencias.

## Modelo de negocio (decisión del 5 de diciembre de 2026)

- **Quién paga:** cada taxista, con una **suscripción mensual de unos $10**. Los taxistas vienen de **varias cooperativas** de Zamora, así que no se negocia con una sola cooperativa: se cobra a cada taxista.
- **El pasajero no paga nada.** Sin pasajeros no hay nada que venderle al taxista.
- **Sin comisión por viaje:** el pago es en efectivo y la app no conoce el precio, así que no hay forma de calcular ni retener una comisión.
- **Ingreso de referencia:** con los ~91 taxistas del piloto, $10 × 91 = unos $910 al mes si todos pagan.
- **Costos fijos de referencia:** Play Store $25 una sola vez; App Store $99 al año solo si se publica en iOS; Firebase empieza en el plan gratis, pero las fotos de los taxistas y los SMS a números reales necesitan el plan Blaze (gratis dentro de su cuota, pide tarjeta); el servidor propio de rutas puede ir en la máquina gratis de Google Cloud. El subtotal de las partidas estimadas es de $0–3 al mes. Falta calcular el servicio de direcciones. Consulta el desglose en `PLAN-PASO-2.md`.
- **En la app:** el registro de taxista pide **cooperativa y número de unidad**, y un administrador lo aprueba después de confirmarlo con la cooperativa. Al principio la suscripción se cobra **fuera de la app** (transferencia o efectivo), sin pasarela de pagos ni sus comisiones; el administrador anotará hasta cuándo está pagada en un campo que la app no puede escribir. Que un taxista sin suscripción vigente no reciba pedidos llega con los viajes reales.
- **Legal:** la app solo conecta con taxis de cooperativas con permiso de operación, como hace Ktaxi en Loja. Falta confirmar con el municipio de Zamora si hay alguna ordenanza sobre plataformas.
- **Por definir:** si hay un piloto gratis al comienzo y cuánto dura, cómo se cobra (transferencia, efectivo o depósito), qué pasa si un taxista no paga y desde cuándo se cobra.
