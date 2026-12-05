# Prueba de las reglas de Firestore

Comprueba `firestore.rules` contra el emulador de Firestore, con un proyecto ficticio (`demo-ztaxi`) que nunca toca el proyecto real. Hay que correrla cada vez que cambien las reglas y antes de desplegarlas.

Requisitos: Node, Firebase CLI y Java 21 en el `PATH` (el emulador es un `.jar`).

```powershell
cd tool/rules_test
npm install
npm test
```

Debe terminar con `TODAS LAS REGLAS OK`. Los avisos `PERMISSION_DENIED` que aparecen en medio son de los casos que deben rechazarse.
