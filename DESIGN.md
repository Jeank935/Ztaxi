# Dirección visual de Ztaxi

Rediseño del 5 de diciembre de 2026. El código es la referencia: los colores están en `lib/ui/ztaxi_theme.dart` (`ZColors`) y las piezas compartidas en `lib/ui/`.

## Idea

Una app de noche, del mismo tono que el mapa oscuro, con el amarillo taxi reservado para la acción principal de cada pantalla. Nada de bandejas blancas pegadas sobre un mapa oscuro.

- **Mapa:** gris azulado oscuro, sin edificios 3D ni exceso de etiquetas, vías principales legibles y locales discretos en verde apagado. Nunca con el aspecto de OSM por defecto.
- **Bandeja inferior:** casi negra, esquinas de 28 px, el mapa sigue por debajo de las esquinas (`MapWithSheet`). Se desplaza en pantallas pequeñas.
- **Controles sobre el mapa:** redondos de 48 px, oscuros y un poco translúcidos (`MapButton`, `MapPill`).
- **Una sola acción amarilla por pantalla:** «Pedir Ztaxi», «Aceptar», «Llegué». Conectarse es verde.

## Colores

| Uso | Color |
|---|---|
| Fondo de pantallas y bandeja | `#11161b` |
| Tarjetas sobre la bandeja | `#1a2128` |
| Campos de texto | `#161c22` |
| Bordes | `#2a333d` |
| Texto | `#f2f4f3` |
| Texto secundario | `#9aa6b2` |
| Acción principal, taxis | `#ffc72c` (texto encima `#14110a`) |
| Recogida, conectado, listo | `#34c77b` |
| Destino | `#ff8a5b` |
| Errores | `#ff7a6e` |
| Fondo del mapa | `#1f252c` |

La recogida (círculo verde) y el destino (cuadrado coral) también se distinguen por la forma, no solo por el color. Todos los textos sobre el fondo oscuro pasan 4.5:1.

## Interacción

- **Elegir un punto:** el mapa se mueve bajo un pin fijo en el centro (`CenterPin`), como en las apps grandes. El pin se levanta mientras el mapa se mueve y al soltar se busca la dirección. Un toque también elige el punto. Mientras no hay recogida, el botón dice «Recogerme aquí» y toma el punto del pin.
- **Recogida y destino:** van en una tarjeta tipo boleto; tocar una fila mueve el pin a ese punto. El destino es opcional.
- **Taxis cerca:** una píldora arriba con un punto verde («4 taxis cerca · llega en 3 min»).
- **Buscando taxi:** ondas de radar alrededor de un taxi amarillo (`RadarPulse`).
- **Taxi en camino:** los minutos en grande sobre amarillo y la placa dibujada como placa. Cuando llega, la placa se agranda («Busca esta placa»).
- **Taxista:** píldora de estado arriba (conectado, desconectado, en un viaje), pedido nuevo con una etiqueta amarilla y botones de 64 px.
- **Avisos:** en una tarjeta junto a la acción (`NoticeCard`), nunca en diálogos.

## Reglas

- Tipografía de la plataforma (Roboto en Android), títulos en peso 900. No se descarga ninguna fuente.
- Controles de al menos 48 px, botones principales de 56 a 64 px.
- Todo cabe en 320 × 640.
- Los créditos del mapa siguen visibles: el botón de atribución se sube por encima de la parte del mapa que queda bajo la bandeja.
