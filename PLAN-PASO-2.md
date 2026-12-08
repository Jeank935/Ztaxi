# Paso 2: viajes reales (en discusión)

## Trabajo de privacidad y cifrado

[Inventario, retención y derechos del piloto](PRIVACIDAD-PILOTO.md) · [Decisión de cifrado](CIFRADO-PILOTO.md) · [Prueba local con dos Android](tool/LOCAL-ANDROID.md)

**Backend de pruebas.** Firebase Authentication gestiona cuentas anónimas y acceso de taxistas por SMS. Cloud Firestore guarda perfiles y registros en `users`, pedidos en `trips` y disponibilidad de taxistas en `available_taxis`. La región documentada es `us-east1`. Cloud Storage para fotos está pendiente de activar. Las consultas de rutas y direcciones requieren configurar una instancia HTTPS aprobada, según [Mapas de Ztaxi](MAPAS.md). La demo guarda sus viajes en memoria.

1. **Reducir lo que reciben los taxistas.** El pedido disponible muestra una recogida aproximada. El nombre, teléfono opcional, referencia y coordenadas exactas viven en un documento separado que solo puede leer el pasajero o el taxista aprobado asignado durante el viaje. Los pedidos antiguos con datos mezclados se excluyen de la búsqueda de taxistas. La nueva versión requiere actualizar juntos los clientes de pruebas, las reglas y el índice. Revisar los pedidos previos y la caché de instalaciones antiguas antes de migrar. Criterio de cierre: reglas en emulador y un viaje completo con dos Android.
2. **Mantener el cifrado y definir quién controla las claves.** Firestore cifra en reposo con claves administradas por Google y la app mantiene TLS habilitado. La caché persistente de Firestore queda deshabilitada en el modo con servidor para limitar copias en el dispositivo. Las operaciones en cola ya no sobreviven al cierre del proceso. Si la evaluación de riesgos justifica control adicional, probar una base con CMEK o cifrado de campos con AES-256-GCM y claves de datos protegidas por Cloud KMS desde un servicio autenticado. Comparar qué protege cada opción, revisar IAM, rotación, restauración y revocación antes de elegir. Los clientes no deben guardar una clave compartida. El cambio actual no incorpora cifrado de campos ni llaves propias.
3. **Documentar el tratamiento antes del piloto.** Registrar finalidades, bases de legitimación, responsables y encargados, destinatarios, retención y eliminación. Revisar el manejo de la región de Firebase, SMS y proveedores cartográficos, incluidos los datos que reciben para resolver rutas. Preparar el aviso de privacidad y el flujo de solicitudes de acceso, rectificación y eliminación. Evaluar el riesgo de la geolocalización y si corresponde una evaluación de impacto. Definir accesos administrativos y un procedimiento de incidentes.
4. **Preparar documentos de taxistas.** Si se decide recoger fotos, usar un entorno privado con acceso del titular y revisores autorizados, plazos de conservación y eliminación comprobada. Definir la entrega de documentos, el registro de accesos y las medidas de cifrado antes de habilitar su carga.

Referencias: [LOPDP y Reglamento General (SPDP)](https://www.spdp.gob.ec/docs/proteccion-de-datos-personales/general/normativa/), en particular los principios del art. 10 y las medidas de seguridad y diseño de los arts. 37 a 39. [Guías de la SPDP](https://www.spdp.gob.ec/docs/guias/), [lecturas por documento en Firestore](https://firebase.google.com/docs/firestore/security/rules-fields), [cifrado de Firestore](https://docs.cloud.google.com/firestore/native/docs/server-side-encryption) y [CMEK](https://docs.cloud.google.com/firestore/native/docs/cmek).

Notas de las conversaciones del 5 de diciembre de 2026. Lo que se decida pasa a `PRODUCT.md`. La parte de viajes ya está en el código (ver abajo); los dilemas siguen sin decidir.

## Qué ya está en el código

Hecho el 5 de diciembre de 2026, siguiendo la propuesta de «Ubicación de los taxistas». Funciona en el plan gratis de Firebase, sin servidor propio. Cómo probarlo con dos teléfonos: `MAPAS.md`, «Probar un viaje real».

- **Pasajero:**
  - Ve los taxis conectados cerca y cuánto tarda el más cercano.
  - Pide con la recogida y, si quiere, el destino y una referencia ("casa verde junto a la tienda").
  - Ve al taxi llegar en vivo, con nombre, placa, color, unidad, cooperativa y un botón para llamarlo.
  - Si en 3 minutos nadie acepta, la app se lo dice y conserva los puntos para pedir de nuevo.
  - Si el taxi deja de mandar su ubicación por más de 90 s, ve un aviso de que puede no estar donde aparece.
  - Si cierra la app, al volver sigue en su viaje.
- **Taxista:**
  - «Conectarme» y «Desconectarme».
  - Recibe los pedidos cercanos con el radio que crece como la radio (1 km, 3 km, todos) y vibra con cada pedido nuevo.
  - Aceptar o ignorar.
  - Después: «Llegué», «Empezar viaje», «Terminar viaje» o cancelar antes de recoger.
  - Puede llamar al pasajero si dejó su número.
- **Ubicación:**
  - Como la tabla de abajo, pero más espaciada para no gastar la cuota.
  - Mientras espera: aproximada (~110 m), cada 2 minutos o al cambiar de cuadra (como mucho una vez por minuto). Los taxis sin actualizar en 5 minutos se ocultan.
  - Con un pasajero: exacta y solo para él.
  - En Android usa una notificación fija mientras está conectado.
  - El pasajero solo escucha los taxis del mapa mientras lo tiene abierto y antes de que le asignen uno.
- **Cuota del plan gratis (Spark):** 20.000 escrituras y 50.000 lecturas al día.
  - Con 30 taxis conectados 8 horas, el mapa usa unas 11.000 escrituras.
  - Cada pasajero que mira el mapa unos minutos gasta del orden de 100 lecturas.
  - Para las pruebas alcanza. Para el piloto con ~91 taxistas hay que pasar a Blaze con alerta de presupuesto, como dice «Costos». Si se acaba la cuota, Firestore deja de responder hasta el día siguiente, también para los viajes.
- **Reglas de Firestore:**
  - Un solo viaje abierto por persona.
  - Un pedido lo toma un solo taxi.
  - Solo un taxista aprobado ve pedidos y aparece en el mapa.
  - La tarjeta del taxista que ve el pasajero tiene que coincidir con su registro aprobado.
  - Cada cambio de estado solo lo hace quien corresponde.
  - Un taxista aprobado no puede cambiar sus datos sin volver a «pendiente».
  - Nadie acepta pedidos de hace más de 10 minutos ni sus propios pedidos.
  - En el mapa solo entran posiciones redondeadas dentro de Zamora.
  - Nadie puede borrar su perfil para saltarse el límite de un viaje.
  - 61 casos probados en el emulador.
- **Demo:** después del registro de prueba, «Probar la pantalla del taxista» muestra pedidos simulados.
- **Falta, a propósito, hasta decidirlo:**
  - Bloquear a quien no pagó la suscripción (dilemas 4 y 5).
  - Google en vez de SMS (dilema 1).
  - Reportar pedidos falsos y App Check (dilema 8).
  - El servidor de rutas propio (dilema 7).

## Costos

- **Ingreso:** suscripción de $10 al mes por taxista (confirmado). Con los ~91 taxistas del piloto, unos $910 al mes si todos pagan.
- **Pago único:** Play Store $25. App Store $99 al año solo si se publica en iPhone (hace falta una Mac).
- **Estimación mensual de costos**

| Qué | Al mes |
|---|---|
| Ingreso de taxistas con Google y de pasajeros anónimos | $0 |
| Firebase: datos, ubicación durante los viajes, notificaciones | $0–3 |
| Servidor de rutas propio en la máquina gratis de Google Cloud (`us-east1`) | $0 |
| Direcciones: instancia propia o proveedor aprobado | Por calcular |
| Fotos de documentos (5 GB gratis en Cloud Storage) | $0 |
| Política de privacidad en Firebase Hosting | $0 |
| **Subtotal de partidas estimadas** | **$0–3** |

Falta sumar el costo del servicio de direcciones cuando se elija la opción aprobada.

- **Plan Blaze:** hace falta para las fotos y para Cloud Functions. Es gratis dentro de las cuotas, pero pide tarjeta. Al activarlo, poner una alerta de presupuesto de $5–10. La alerta solo avisa, no corta el servicio.
- **La cuenta puede subir** si los taxis disponibles mandan su ubicación cada pocos segundos y cada pasajero recibe la posición exacta de todos. La sección de ubicación estima las escrituras con la cadencia adoptada. El costo depende también de las lecturas y de la cuota de Firestore.
- **Impuestos (confirmar con un contador):**
  - IVA 15%: decidir si los $10 lo incluyen (quedan unos $8,70) o si se cobran $11,50.
  - Para facturar hacen falta RUC y firma electrónica, que cuesta unos $20–30 al año.
  - Con unos $11.000 al año quizás aplique el régimen RIMPE.

## Servidor de rutas y direcciones

- **Hoy:** la app permite pedir taxi con los puntos marcados sin consultar rutas ni direcciones a terceros. Para habilitarlas, se requiere configurar un proveedor HTTPS aprobado.
- **OSRM es de código abierto (licencia BSD) y permite uso comercial si lo alojamos nosotros.** Seguimos con OSRM: la app ya lo usa y solo cambia la dirección del servidor (`ZTAXI_OSRM_URL`).

| Motor | Uso comercial alojado por nosotros | Nota |
|---|---|---|
| **OSRM** | Sí (BSD) | El más rápido. Calcula a la vez cuánto tarda cada taxi en llegar a un punto. **Recomendado.** |
| Valhalla | Sí (MIT) | Más flexible; no lo necesitamos por ahora |
| GraphHopper | Sí (Apache 2.0) | Pide más recursos |
| openrouteservice (servicio externo) | No se pudieron confirmar sus términos comerciales | No depender de él |

- **Dónde alojarlo:**
  - Gratis: la máquina e2-micro del nivel gratuito de Google Cloud en `us-east1`, la misma región de Firestore. Alcanza para el área de Zamora. Los datos se preparan en una computadora y se suben ya procesados.
  - Producción: un servidor de 4 GB por $5–8 al mes, con rutas y direcciones de todo Ecuador.
- **Direcciones:** evaluar Nominatim propio o un proveedor aprobado antes de enviar coordenadas.
- **Calidad de los datos de Zamora** (OpenStreetMap, área de prueba, consulta del 5 de diciembre de 2026):

| Dato | Cantidad | Qué significa |
|---|---|---|
| Tramos de calle | 787 | — |
| Marcados como una sola vía | 94 | Si falta alguno, la ruta puede mandar al taxi en contra |
| Con nombre | 367 (47%) | Más de la mitad sale sin nombre |
| Con número de casa | 4 | En la práctica no hay direcciones con número |
| Negocios, iglesias, escuelas y similares | 456 | Sirven como referencias |

- **Acciones:**
  1. Revisar las calles de una sola vía del centro y corregirlas en OpenStreetMap. Con servidor propio, la corrección llega a la app en un día.
  2. Pedir al pasajero una **referencia** ("casa verde junto a la tienda X"), porque así se dan direcciones en Zamora.
  3. Que el taxista llame al pasajero al llegar.

## Ubicación de los taxistas

| Momento | Se sube la ubicación |
|---|---|
| No disponible | Nunca |
| Disponible, sin viaje | **Aproximada (~110 m)** y sin datos del taxista. Al cambiar de celda, con al menos 60 s entre envíos, o cada 120 s como respaldo |
| Viaje asignado, desde la aceptación hasta el cierre | **Exacta** para el pasajero de ese viaje. Primera posición válida de inmediato. Después de 30 s, se envía al desplazarse al menos 150 m en línea recta desde la última posición enviada. Si sigue disponible el GPS, se refresca a los 60 s aunque el taxi vaya lento o esté detenido |
| Terminó el viaje | Se deja de compartir |

- **Asignación como la radio de la cooperativa:**
  - El pedido aparece primero a los taxis a menos de 1 km, a los 15 s se amplía a 3 km y después a todos.
  - El primero que acepta se lo lleva, y la base de datos impide que dos taxis lo tomen.
  - Cada celular calcula su propia distancia al pedido.
- **Qué ve el pasajero antes de pedir** (acordado: como en Uber):
  - Los taxis disponibles cerca, como íconos que se mueven suavemente entre actualizaciones.
  - "El taxi más cercano llega en ~4 min", calculado con una ruta de OSRM desde el más cercano.
  - Si no hay taxis, "No hay taxis disponibles cerca ahora".
- **Cuidados para proteger a los taxistas** (llevan efectivo):
  - El celular del taxista redondea la posición a ~100 m antes de subirla. La posición exacta no sale del teléfono mientras espera.
  - Los íconos del mapa no muestran nombre, placa ni unidad.
  - Un taxi en carrera desaparece del mapa, para que nadie siga a un taxi con pasajero.
  - Los íconos sin actualizar durante más de 5 minutos se ocultan.
- **Qué ve el pasajero al asignarse el viaje:** su taxi en vivo y exacto, con placa, color, número de unidad y cooperativa.
- **Se estiman 10.800–21.600 envíos de disponibilidad al día** si 30 taxistas esperan 12 horas con GPS válido, según cuánto se muevan. Por cada minuto de viaje, se envía hasta una posición si el taxi está detenido o hasta dos si recorre la distancia mínima, además de la posición inicial. Las escrituras de estado y las lecturas de los pasajeros también contribuyen al costo.
- **Privacidad:**
  - El pasajero puede usar su GPS al pulsar «Usar mi ubicación». Al pedir, se guarda el punto de recogida elegido y el viaje conserva ese punto.
  - La ubicación del taxista se actualiza en el documento del viaje y cada envío reemplaza el anterior.
  - La Ley Orgánica de Protección de Datos Personales trata la ubicación como dato personal y pide recoger solo lo necesario. El taxista lo acepta en los términos.
- **Si pasan más de 90 s sin recibir ubicación del taxi**, el pasajero ve un aviso de que su posición en el mapa puede estar desactualizada.
- **Celular del taxista:**
  - Mientras comparte la ubicación, Android exige una notificación fija.
  - En Xiaomi y Samsung hay que desactivar el ahorro de batería para Ztaxi.
  - Se pide un celular con Google Play. Algunos Huawei no lo tienen.
- **Dónde se guarda:** en Firestore, que ya tiene reglas y pruebas. Realtime Database solo si hubiera muchos más taxistas.

## Ingreso de taxistas: Google en vez de SMS (propuesta)

| Opción | Costo | Para el taxista |
|---|---|---|
| SMS (lo que hay hoy) | $0,12–0,34 por SMS a Ecuador | Fácil, pero necesita Blaze, habilitar Ecuador en la política de regiones de SMS y cuidarse del fraude con SMS |
| Correo + contraseña | $0 | Olvida la contraseña; más soporte |
| Enlace al correo | $0 | Tiene que salir de la app y abrir el correo. En Android necesita configuración extra. |
| **Google** ("Continuar con Google") | **$0** | **Un toque.** Todo Android con Play Store ya tiene una cuenta de Google. |

- **Ventajas de Google:**
  - No hay costo por mensaje.
  - No hay riesgo de fraude con SMS.
  - No dependemos de las operadoras.
  - Funciona en el plan gratis.
- **Lo que se pierde: el celular verificado automáticamente.** Se compensa así:
  - El registro pide el celular como un campo más.
  - El administrador lo confirma con la cooperativa o con una llamada antes de aprobar.
- **Cambios en la app:**
  - Botón "Continuar con Google" en lugar de número y código.
  - La regla reconoce al taxista por haber entrado con Google y no con teléfono.
  - Campo de celular en el registro, con su límite en las reglas.
  - Actualizar las pruebas y la demo.
- **Cada computadora que compile la APK** debe registrar la huella de su firma (SHA-1 y SHA-256) en Firebase, sea con Google o con SMS. La de la computadora principal ya está registrada.
- **Si se queda el SMS:**
  1. Activar Blaze.
  2. Permitir solo Ecuador en la política de regiones de SMS. En proyectos nuevos viene con todos los países bloqueados.
  3. Probar con chips de Claro, Movistar y CNT.

## Dilemas por decidir

Cada uno tiene opciones y una propuesta. Marquen su decisión o comenten.

### 1. ¿Cómo entra el taxista: Google o SMS?

| Opción | A favor | En contra |
|---|---|---|
| **Google** | $0, un toque, sin fraude con SMS, funciona en el plan gratis | El celular no queda verificado solo; lo confirma el administrador al aprobar |
| SMS (lo que hay hoy) | El celular queda verificado | $0,12–0,34 por SMS, necesita Blaze y la política de regiones, depende de las operadoras |

**Propuesta:** Google, con el celular como campo del registro. Detalle en la sección de ingreso.

### 2. ¿Cómo se cobra la suscripción?

| Opción | A favor | En contra |
|---|---|---|
| **Transferencia o efectivo, fuera de la app** | Sin comisiones y sin desarrollo extra | Hay que revisar los pagos a mano |
| A través de la tesorería de cada cooperativa | Las cooperativas ya cobran cuotas a sus socios; un pago por cooperativa | Depende de que cada cooperativa acepte hacerlo |
| Pago dentro de la app (pasarela) | Automático | Comisión por pago, más desarrollo y trámites |

**Propuesta:** transferencia o efectivo al inicio. El administrador anota "pagado hasta" en un campo que la app no puede escribir. Si alguna cooperativa ofrece cobrar por sus socios, mejor.

### 3. ¿Los $10 incluyen IVA?

| Opción | Le queda a Ztaxi |
|---|---|
| $10 con IVA incluido | ~$8,70 |
| $10 + IVA = $11,50 | $10 |

**Propuesta:** decidir con un contador junto con el RUC, la firma electrónica y si aplica el RIMPE. Para el taxista, "$10 al mes" es más fácil de vender.

### 4. ¿Hay piloto gratis?

El taxista no va a pagar si todavía no hay pasajeros pidiendo taxis, y sin taxis en la app no llegan pasajeros.

| Opción | A favor | En contra |
|---|---|---|
| Sin piloto, se cobra desde el inicio | Ingreso desde el primer mes | Difícil que se registren al principio |
| **1–2 meses gratis** | Da tiempo a que lleguen pasajeros | Dos meses sin ingreso (el costo es casi $0) |
| Gratis hasta llegar a cierta cantidad de viajes al mes | El cobro empieza cuando la app ya sirve | Hay que medir y comunicar la meta |

**Propuesta:** 1–2 meses gratis, avisando desde el registro cuándo empieza el cobro.

### 5. ¿Qué pasa si un taxista no paga?

**Propuesta:** 5–7 días de gracia después del vencimiento. Luego deja de recibir pedidos y de aparecer en el mapa hasta que pague. La cuenta y los datos se mantienen. Esto llega con los viajes reales.

### 6. ¿Los taxistas aceptan aparecer en el mapa?

Mientras están disponibles se verían como un ícono aproximado, sin nombre ni placa.

**Propuesta:** preguntarles a algunos taxistas antes de construirlo y explicarlo en el registro.

### 7. ¿Dónde va el servidor de rutas?

| Opción | Costo | Nota |
|---|---|---|
| **Máquina gratis de Google Cloud (e2-micro, `us-east1`)** | $0 | Alcanza para el área de Zamora |
| Servidor de 4 GB (Hetzner, DigitalOcean u otro) | $5–8 al mes | Rutas y direcciones de todo Ecuador |

**Propuesta:** empezar con la máquina gratis y cambiar si crece.

### 8. ¿Cómo evitamos pedidos falsos de pasajeros? (pendiente de conversar)

El pasajero entra sin verificar nada, así que alguien podría hacer pedidos de broma.

**Opciones:**
- Un solo pedido activo por pasajero. **Ya está en las reglas.**
- Un límite de tiempo entre pedidos de la misma cuenta (por ejemplo, uno por minuto).
- Que el taxista pueda reportar un pedido falso.
- Pedir verificación solo a quien acumule reportes.
- App Check, para que solo nuestra app pueda escribir en la base de datos. Es lo que más frena a alguien que crea muchas cuentas anónimas.

**Hallazgo de la revisión de seguridad (5 de diciembre de 2026):**
- Mientras un pedido busca taxi, todos los taxistas aprobados ven el punto exacto, el nombre y el celular que escribió el pasajero, como hoy en la radio de la cooperativa.
- El celular no está verificado: alguien podría poner el de otra persona.
- **Cambio en `feat/privacidad-lopdp-cifrado`:** mientras se busca taxi solo se comparte la zona aproximada. Los datos exactos y de contacto se reservan al taxista asignado. El número opcional sigue sin verificar.

## Fuentes

- Política del servidor de demostración de OSRM: https://github.com/Project-OSRM/osrm-backend/wiki/API%20Usage%20Policy y https://routing.openstreetmap.de/about.html
- Precios de Firebase: https://firebase.google.com/pricing
- Precios de Firestore: https://cloud.google.com/firestore/pricing
- Precios de SMS (Identity Platform): https://cloud.google.com/identity-platform/pricing
- Ingreso por teléfono en Android: https://firebase.google.com/docs/auth/android/phone-auth
- Regiones de SMS: https://docs.cloud.google.com/identity-platform/docs/admin/sms-regions
- Nivel gratuito de Google Cloud: https://docs.cloud.google.com/free/docs/free-cloud-features
- Datos de calles: OpenStreetMap (ODbL), consultados con la API de Overpass.
