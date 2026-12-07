# Decisión de cifrado para el piloto

**Decisión del 7 de diciembre de 2026.** Mantener TLS y el cifrado de Firestore con claves administradas por Google. Para el piloto, restringir el acceso a datos exactos y acortar su vida útil tiene un efecto directo en los riesgos identificados. Aplazar CMEK y el cifrado por campo hasta que la evaluación, el contrato o una nueva categoría de datos identifique una necesidad concreta. El piloto de datos reales depende de los controles descritos en el [plan de privacidad](PRIVACIDAD-PILOTO.md).

| Riesgo o necesidad | Decisión |
| --- | --- |
| Intercepción en tránsito o coordenadas enviadas a un proveedor de mapas | TLS y consultas externas de rutas y direcciones desactivadas por defecto. TLS protege el transporte; el proveedor recibe las coordenadas que necesita procesar una vez habilitado. |
| Un taxista consulta datos de un viaje ajeno | Reglas por documento y estado del viaje, zona aproximada en la búsqueda y datos exactos solo para el titular y conductor asignado durante el viaje. |
| Copias antiguas o datos conservados de más | Caché persistente de Firestore deshabilitada, retención y purgas verificadas, acceso mínimo y prueba de restauración. |
| Requisito contractual o de riesgo para controlar claves de toda la base | Evaluar CMEK. Da control sobre la clave de cifrado en reposo, incluidos índices y respaldos de la base. Las lecturas autorizadas siguen entregando datos legibles. La base actual requiere una ruta de migración a una base con CMEK. Confirmar región, IAM, costos, rotación, restauración y efecto de revocar la clave. |
| Un operador de base de datos necesita operar sin poder leer ciertos datos | Evaluar cifrado por campo mediante un servicio autenticado y autorizado con permiso de descifrado separado de los permisos de Firestore. Esto requiere cambiar el acceso directo de Flutter a los campos protegidos. |

## Prueba de concepto si se justifica cifrado por campo

1. Limitar el primer ensayo a un campo ficticio del documento privado o a un documento sintético. Mantener fuera los campos necesarios para filtrar y ordenar el despacho. Usar un proyecto aislado.
2. El servicio valida el token de Firebase, el recurso, la asignación y el estado vigente para cada operación. Si usa el SDK de administración, debe aplicar estos controles por sí mismo porque el SDK omite las reglas de Firestore. Si se cifra la recogida exacta, el servicio también debe validar su coherencia con la recogida aproximada, hoy comprobada en las reglas. El SDK del cliente y Firestore no reciben las claves. La identidad del servicio cuenta con permisos mínimos en Cloud KMS.
3. Usar cifrado por envoltura con una biblioteca mantenida. Cifrar con AES-256-GCM mediante una clave de datos aleatoria y nonce único de 96 bits. Vincular entorno, documento, campo y versión de esquema como datos autenticados. Guardar versión de formato, versión de clave KMS, clave de datos envuelta, nonce y texto cifrado con etiqueta de autenticación.
4. Probar restauración, rotación y revocación sin usar datos reales. Rechazar otra cuenta, otro viaje y un conductor que perdió acceso. Detectar sustitución de documento, manipulación y uso de una versión de clave no disponible. Medir latencia y errores en Android, verificar que los registros omitan datos sensibles y conciliar eliminación con respaldos y obligaciones de conservación.

La decisión se revisa si se incorporan fotos de documentos, pagos, acceso administrativo más amplio o una obligación de custodia de claves. Comparar primero el riesgo residual con el costo operativo y la disponibilidad antes de migrar.

## Referencias

- [Cifrado de Firestore](https://docs.cloud.google.com/firestore/native/docs/server-side-encryption) · [CMEK en Firestore](https://docs.cloud.google.com/firestore/native/docs/cmek) · [Cifrado por envoltura con Cloud KMS](https://docs.cloud.google.com/kms/docs/envelope-encryption)
- [Guía de protección desde el diseño y por defecto — SPDP](https://www.spdp.gob.ec/docs/guias/2025-3/guia-de-proteccion-de-datos-desde-el-diseno-y-por-defecto/)
