# Ztaxi

Aplicación móvil de pasajeros y conductores para Zamora, Ecuador. Se mantiene Flutter como plataforma, con Android como primera prueba y compatibilidad iOS por validar.

El trabajo actual integra mapas y selección de puntos. Se conserva acceso simulado antes del mapa por decisión del usuario. El servidor, SMS, despacho, conductores y monetización se implementarán por etapas; no son prestaciones operativas de esta demo.

Preferencias confirmadas: interfaz sencilla en español, mapa oscuro gris azulado, pocas etiquetas y puntos de referencia útiles; selección de ubicaciones en el mapa, licencias que permitan uso comercial conservando los avisos.

Precio (decisión del 2 de diciembre de 2026): la app **no estima ni muestra precios**. En Zamora casi no se usa taxímetro; cada conductor cobra su tarifa fija habitual, acordada con el pasajero. La app solo muestra distancia y tiempo, y recuerda que el pago se hace al conductor.

Destino (decisión del 2 de diciembre de 2026): **opcional**. La función principal es pedir el taxi con solo marcar la recogida; el destino se le puede decir al conductor. Si el pasajero lo marca, la app muestra la ruta.

Acceso (decisión del 5 de diciembre de 2026): **el pasajero no inicia sesión**. La app le abre una cuenta anónima de Firebase sin pantallas ni SMS, y solo pide su nombre y, si quiere, un celular de contacto sin verificar. Así las reglas pueden limitar cada pedido a su dueño sin poner fricción. Si aparecen pedidos falsos, la cuenta anónima puede pasar a exigir verificación por SMS sin perder sus datos. Los **taxistas sí inician sesión** con su celular verificado por SMS, porque verán ubicaciones de pasajeros; su aprobación la harán los administradores. Escala prevista del piloto: unos 91 taxistas. El límite del plan gratuito está en las escrituras de ubicación, no en la autenticación, así que la frecuencia con que se envía la ubicación se diseña en la etapa 2.

Nombre e identificador (5 de diciembre de 2026): la app todavía no tiene nombre definitivo; «Ztaxi» es provisional. El identificador de Android/iOS se cambia cuando haya nombre y antes de publicar.

Aspecto del seguimiento: se busca un acabado premium (taxi visto desde arriba que gira con la ruta, movimiento fluido, ruta que se acorta detrás del taxi, cámara que lo acompaña), no figuras básicas.

La autorización vigente es integrar MapLibre nativo, sin reescribir la aplicación a React ni convertir mapcn en una WebView. Los cambios locales preexistentes en el lockfile y registradores de plugins se guardaron en `../migration-backups/ztaxi-before-maplibre.patch` antes de resolver las nuevas dependencias.
