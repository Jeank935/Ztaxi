import { readFileSync } from 'node:fs';
import {
  assertFails,
  assertSucceeds,
  initializeTestEnvironment,
} from '@firebase/rules-unit-testing';
import {
  GeoPoint,
  collection,
  deleteField,
  doc,
  getDoc,
  getDocs,
  query,
  serverTimestamp,
  setDoc,
  updateDoc,
  where,
  writeBatch,
} from 'firebase/firestore';

const env = await initializeTestEnvironment({
  projectId: 'demo-ztaxi',
  firestore: {
    rules: readFileSync(process.argv[2], 'utf8'),
    host: '127.0.0.1',
    port: 8085,
  },
});

const as = (uid, provider, phone) =>
  env.authenticatedContext(uid, {
    firebase: { sign_in_provider: provider },
    ...(phone ? { phone_number: phone } : {}),
  }).firestore();
const passenger = as('p1', 'anonymous');
const driver = as('d1', 'phone', '+593990000001');
const otherDriver = as('d2', 'phone', '+593990000002');

const registration = {
  name: 'Luis Jaramillo',
  vehicle_make: 'Chevrolet',
  vehicle_model: 'Aveo',
  vehicle_year: '2018',
  vehicle_number: 'ZAB-1234',
  vehicle_color: 'Amarillo',
  cooperative: 'Cooperativa Zamora',
  unit_number: '12',
  license_path: deleteField(),
  registration_path: deleteField(),
  driver_status: 'pendiente',
};

let failures = 0;
async function check(name, expectation, operation) {
  try {
    await (expectation === 'allow' ? assertSucceeds : assertFails)(operation());
    console.log(`ok    ${name}`);
  } catch (error) {
    failures++;
    console.log(`FALLA ${name}: ${error.message.split('\n')[0]}`);
  }
}

await check('pasajero guarda nombre y celular', 'allow', () =>
  setDoc(doc(passenger, 'users/p1'), { name: 'Ana', contact_phone: '+593991234567' }, { merge: true }));
await check('pasajero borra su celular', 'allow', () =>
  setDoc(doc(passenger, 'users/p1'), { name: 'Ana', contact_phone: null }, { merge: true }));
await check('pasajero no escribe datos de taxista', 'deny', () =>
  updateDoc(doc(passenger, 'users/p1'), { vehicle_number: 'ZAB-1234' }));
await check('pasajero no se pone driver_status', 'deny', () =>
  updateDoc(doc(passenger, 'users/p1'), { driver_status: 'pendiente' }));
await check('nadie lee el perfil de otro', 'deny', () =>
  getDoc(doc(driver, 'users/p1')));
await check('nombre de mas de 40 caracteres', 'deny', () =>
  updateDoc(doc(passenger, 'users/p1'), { name: 'a'.repeat(41) }));

await check('taxista envia su registro pendiente', 'allow', () =>
  setDoc(doc(driver, 'users/d1'), registration, { merge: true }));
await check('taxista no se aprueba solo', 'deny', () =>
  updateDoc(doc(driver, 'users/d1'), { driver_status: 'aprobado' }));
await check('taxista no se registra ya aprobado', 'deny', () =>
  setDoc(doc(otherDriver, 'users/d2'), { ...registration, driver_status: 'aprobado' }, { merge: true }));
await check('taxista no borra su estado', 'deny', () =>
  updateDoc(doc(driver, 'users/d1'), { driver_status: deleteField() }));
await check('cooperativa de mas de 60 caracteres', 'deny', () =>
  updateDoc(doc(driver, 'users/d1'), { cooperative: 'c'.repeat(61) }));
await check('taxista no escribe campos de administracion', 'deny', () =>
  updateDoc(doc(driver, 'users/d1'), { subscription_until: '2027-01-01' }));
await check('taxista no escribe en el perfil de otro', 'deny', () =>
  setDoc(doc(otherDriver, 'users/d1'), { name: 'X' }, { merge: true }));

await env.withSecurityRulesDisabled((admin) =>
  updateDoc(doc(admin.firestore(), 'users/d1'), {
    driver_status: 'aprobado',
    subscription_until: '2027-01-05',
  }));
await check('taxista aprobado no cambia su nombre sin volver a pendiente', 'deny', () =>
  updateDoc(doc(driver, 'users/d1'), { name: 'Luis J.' }));
await check('taxista aprobado cambia su celular de contacto', 'allow', () =>
  updateDoc(doc(driver, 'users/d1'), { contact_phone: '+593990000001' }));
await check('taxista aprobado sigue sin tocar la suscripcion', 'deny', () =>
  updateDoc(doc(driver, 'users/d1'), { subscription_until: '2030-01-01' }));
await check('taxista aprobado vuelve a enviar su registro', 'allow', () =>
  setDoc(doc(driver, 'users/d1'), registration, { merge: true }));

// ---- Viajes ----

const otherPassenger = as('p2', 'anonymous');
const thirdDriver = as('d3', 'phone', '+593990000003');
const card = {
  name: 'Luis J.',
  plate: 'ZAB-1234',
  color: 'Amarillo',
  vehicle: 'Chevrolet Aveo',
  unit: '12',
  cooperative: 'Cooperativa Zamora',
  phone: '+593990000001',
};
await env.withSecurityRulesDisabled(async (admin) => {
  const db = admin.firestore();
  await setDoc(doc(db, 'users/p2'), { name: 'Beto' });
  // El caso anterior volvió a enviar el registro, que lo deja pendiente.
  await setDoc(doc(db, 'users/d1'), {
    ...registration,
    license_path: null,
    registration_path: null,
    name: 'Luis J.',
    driver_status: 'aprobado',
  });
  await setDoc(doc(db, 'users/d2'), {
    ...registration,
    license_path: null,
    registration_path: null,
    name: 'Rosa',
    vehicle_number: 'ZCD-5678',
    unit_number: '7',
    driver_status: 'aprobado',
  });
  await setDoc(doc(db, 'users/d3'), {
    ...registration,
    license_path: null,
    registration_path: null,
    driver_status: 'pendiente',
  });
});

const center = new GeoPoint(-4.0691, -78.9567);
const approximateCenter = new GeoPoint(-4.069, -78.957);
const tripData = (uid, _name, extra = {}) => ({
  passenger_uid: uid,
  privacy_version: 1,
  pickup: approximateCenter,
  status: 'buscando',
  created_at: serverTimestamp(),
  status_at: serverTimestamp(),
  ...extra,
});
const passengerDetails = (name, extra = {}) => ({
  passenger_name: name,
  passenger_phone: '+593990000099',
  pickup: center,
  destination: null,
  reference: 'Casa verde junto a la tienda',
  ...extra,
});
const privateRef = (db, tripId) =>
  doc(db, `trips/${tripId}/private/passenger`);

function requestTrip(db, uid, name, tripId, extra = {}, details = {}) {
  const batch = writeBatch(db);
  batch.set(doc(db, `trips/${tripId}`), tripData(uid, name, extra));
  batch.set(privateRef(db, tripId), passengerDetails(name, details));
  batch.set(doc(db, `users/${uid}`), { active_trip: tripId }, { merge: true });
  return batch.commit();
}
function acceptTrip(db, uid, tripId, driverCard) {
  const batch = writeBatch(db);
  batch.update(doc(db, `trips/${tripId}`), {
    status: 'aceptado',
    status_at: serverTimestamp(),
    driver_uid: uid,
    driver: driverCard,
  });
  batch.set(doc(db, `users/${uid}`), { active_trip: tripId }, { merge: true });
  return batch.commit();
}
const setStatus = (db, tripId, status) =>
  updateDoc(doc(db, `trips/${tripId}`), { status, status_at: serverTimestamp() });
const openRequests = (db) =>
  getDocs(query(collection(db, 'trips'), where('status', '==', 'buscando'), where('privacy_version', '==', 1)));

await check('pasajero pide un taxi', 'allow', () =>
  requestTrip(passenger, 'p1', 'Ana', 't1'));
await check('pasajero no pide otro taxi con uno abierto', 'deny', () =>
  requestTrip(passenger, 'p1', 'Ana', 't2'));
await check('pedido sin marcarlo como viaje activo', 'deny', () =>
  setDoc(doc(otherPassenger, 'trips/t3'), tripData('p2', 'Beto')));
await check('pedido fuera de Zamora', 'deny', () =>
  requestTrip(otherPassenger, 'p2', 'Beto', 't3', {
    pickup: new GeoPoint(-3.99, -79.2),
  }));
await check('pedido a nombre de otro pasajero', 'deny', () =>
  requestTrip(otherPassenger, 'p1', 'Ana', 't3'));
await check('referencia de mas de 120 caracteres', 'deny', () =>
  requestTrip(otherPassenger, 'p2', 'Beto', 't3', {}, { reference: 'r'.repeat(121) }));
await check('pasajero no apunta su viaje activo a uno ajeno', 'deny', () =>
  setDoc(doc(otherPassenger, 'users/p2'), { active_trip: 't1' }, { merge: true }));

await check('el propietario puede leer sus datos exactos', 'allow', () =>
  getDoc(privateRef(passenger, 't1')));
await check('taxista aprobado sin asignar no lee detalles', 'deny', () =>
  getDoc(privateRef(otherDriver, 't1')));
await check('otro pasajero no lee detalles', 'deny', () =>
  getDoc(privateRef(otherPassenger, 't1')));
await check('no se publica el telefono en el documento de despacho', 'deny', () =>
  requestTrip(otherPassenger, 'p2', 'Beto', 'leak', { passenger_phone: '+593990000099' }));
await check('no se publica el punto exacto en el documento de despacho', 'deny', () =>
  requestTrip(otherPassenger, 'p2', 'Beto', 'exact', { pickup: center }));
await check('zona aproximada corresponde al punto privado', 'deny', () =>
  requestTrip(otherPassenger, 'p2', 'Beto', 'different', { pickup: new GeoPoint(-4.08, -78.95) }));
await check('cliente antiguo no puede crear pedido con datos mezclados', 'deny', async () => {
  const batch = writeBatch(otherPassenger);
  batch.set(doc(otherPassenger, 'trips/legacy-client'), {
    passenger_uid: 'p2', ...passengerDetails('Beto'), status: 'buscando',
    created_at: serverTimestamp(), status_at: serverTimestamp(),
  });
  batch.set(doc(otherPassenger, 'users/p2'), { active_trip: 'legacy-client' }, { merge: true });
  await batch.commit();
});
await env.withSecurityRulesDisabled(async (admin) => {
  const db = admin.firestore();
  await setDoc(doc(db, 'trips/legacy'), {
    passenger_uid: 'p1', ...passengerDetails('Ana'), status: 'buscando',
    created_at: new Date(), status_at: new Date(),
  });
});
await check('taxista no lee pedidos antiguos con datos mezclados', 'deny', () =>
  getDoc(doc(otherDriver, 'trips/legacy')));
await check('taxista no lista pedidos sin filtro de privacidad', 'deny', () =>
  getDocs(query(collection(otherDriver, 'trips'), where('status', '==', 'buscando'))));
await check('taxista aprobado ve los pedidos', 'allow', () => openRequests(otherDriver));
await check('taxista pendiente no ve los pedidos', 'deny', () => openRequests(thirdDriver));
await check('pasajero no ve el viaje de otro', 'deny', () =>
  getDoc(doc(otherPassenger, 'trips/t1')));
await check('taxista pendiente no acepta', 'deny', () =>
  acceptTrip(thirdDriver, 'd3', 't1', { ...card, phone: '+593990000003' }));
await check('taxista no acepta con una tarjeta falsa', 'deny', () =>
  acceptTrip(otherDriver, 'd2', 't1', { ...card, phone: '+593990000002' }));
await check('taxista no acepta sin marcar su viaje activo', 'deny', () =>
  updateDoc(doc(driver, 'trips/t1'), {
    status: 'aceptado',
    status_at: serverTimestamp(),
    driver_uid: 'd1',
    driver: card,
  }));
await check('taxista acepta con su tarjeta', 'allow', () =>
  acceptTrip(driver, 'd1', 't1', card));
await check('taxista asignado puede leer detalles', 'allow', () =>
  getDoc(privateRef(driver, 't1')));
await check('taxista ajeno sigue sin acceso a detalles', 'deny', () =>
  getDoc(privateRef(otherDriver, 't1')));
await check('taxista asignado no modifica detalles del pasajero', 'deny', () =>
  updateDoc(privateRef(driver, 't1'), { passenger_name: 'Alterado' }));
await check('otro taxista no acepta un viaje tomado', 'deny', () =>
  acceptTrip(otherDriver, 'd2', 't1', {
    ...card,
    name: 'Rosa',
    plate: 'ZCD-5678',
    unit: '7',
    phone: '+593990000002',
  }));
await check('pasajero ve a su taxista', 'allow', () => getDoc(doc(passenger, 'trips/t1')));
await check('taxista comparte su posicion', 'allow', () =>
  updateDoc(doc(driver, 'trips/t1'), {
    driver_position: new GeoPoint(-4.07, -78.955),
    driver_heading: 90,
    driver_position_at: serverTimestamp(),
  }));
await check('otro taxista no escribe la posicion', 'deny', () =>
  updateDoc(doc(otherDriver, 'trips/t1'), {
    driver_position: new GeoPoint(-4.07, -78.955),
    driver_heading: 90,
    driver_position_at: serverTimestamp(),
  }));
await check('pasajero no marca que subio', 'deny', () =>
  setStatus(passenger, 't1', 'en_viaje'));
await check('taxista no salta a terminado', 'deny', () =>
  setStatus(driver, 't1', 'terminado'));
await check('taxista llega', 'allow', () => setStatus(driver, 't1', 'llego'));
await check('taxista empieza el viaje', 'allow', () => setStatus(driver, 't1', 'en_viaje'));
await check('pasajero no cancela a bordo', 'deny', () =>
  setStatus(passenger, 't1', 'cancelado'));
await check('taxista termina el viaje', 'allow', () => setStatus(driver, 't1', 'terminado'));
await check('taxista pierde acceso privado al terminar el viaje', 'deny', () =>
  getDoc(privateRef(driver, 't1')));
await check('nadie reabre un viaje terminado', 'deny', () =>
  setStatus(driver, 't1', 'en_viaje'));
await check('pasajero pide otro despues de terminar', 'allow', () =>
  requestTrip(passenger, 'p1', 'Ana', 't4'));
await check('pasajero cancela mientras busca', 'allow', () =>
  setStatus(passenger, 't4', 'cancelado'));
await check('pasajero pide y se rinde sin taxi', 'allow', async () => {
  await requestTrip(otherPassenger, 'p2', 'Beto', 't5');
  await setStatus(otherPassenger, 't5', 'sin_taxi');
});
await check('pedido perdido se cierra al pedir otro', 'allow', async () => {
  await requestTrip(otherPassenger, 'p2', 'Beto', 't6');
  const batch = writeBatch(otherPassenger);
  batch.update(doc(otherPassenger, 'trips/t6'), {
    status: 'sin_taxi',
    status_at: serverTimestamp(),
  });
  batch.set(doc(otherPassenger, 'trips/t7'), tripData('p2', 'Beto'));
  batch.set(privateRef(otherPassenger, 't7'), passengerDetails('Beto'));
  batch.set(doc(otherPassenger, 'users/p2'), { active_trip: 't7' }, { merge: true });
  await batch.commit();
});
await check('taxista no acepta dos viajes a la vez', 'deny', async () => {
  await env.withSecurityRulesDisabled((admin) =>
    setDoc(doc(admin.firestore(), 'trips/t8'), {
      ...tripData('p3', 'Carla'),
      status: 'aceptado',
      driver_uid: 'd1',
      driver: card,
      created_at: new Date(),
      status_at: new Date(),
    }).then(() => updateDoc(doc(admin.firestore(), 'users/d1'), { active_trip: 't8' })));
  await acceptTrip(driver, 'd1', 't7', card);
});
await check('nadie borra su perfil para pedir otro taxi', 'deny', async () => {
  const { deleteDoc } = await import('firebase/firestore');
  await deleteDoc(doc(otherPassenger, 'users/p2'));
});
await check('taxista no acepta un pedido viejo', 'deny', async () => {
  await env.withSecurityRulesDisabled((admin) =>
    setDoc(doc(admin.firestore(), 'trips/old'), {
      ...tripData('p9', 'Zoila'),
      created_at: new Date('2020-01-01'),
      status_at: new Date('2020-01-01'),
    }));
  await acceptTrip(otherDriver, 'd2', 'old', {
    ...card,
    name: 'Rosa',
    plate: 'ZCD-5678',
    unit: '7',
    phone: '+593990000002',
  });
});
await check('taxista no acepta su propio pedido', 'deny', async () => {
  await requestTrip(otherDriver, 'd2', 'Rosa', 'own');
  await acceptTrip(otherDriver, 'd2', 'own', {
    ...card,
    name: 'Rosa',
    plate: 'ZCD-5678',
    unit: '7',
    phone: '+593990000002',
  });
});
await check('nadie borra un viaje', 'deny', async () => {
  const { deleteDoc } = await import('firebase/firestore');
  await deleteDoc(doc(passenger, 'trips/t4'));
});

// ---- Taxis disponibles ----

const availability = (extra = {}) => ({
  position: new GeoPoint(-4.069, -78.957),
  heading: 90,
  updated_at: serverTimestamp(),
  ...extra,
});
await check('taxista aprobado aparece en el mapa', 'allow', () =>
  setDoc(doc(otherDriver, 'available_taxis/d2'), availability()));
await check('taxista pendiente no aparece en el mapa', 'deny', () =>
  setDoc(doc(thirdDriver, 'available_taxis/d3'), availability()));
await check('rumbo fuera de rango', 'deny', () =>
  setDoc(doc(otherDriver, 'available_taxis/d2'), availability({ heading: 400 })));
await check('campos de mas en el mapa', 'deny', () =>
  setDoc(doc(otherDriver, 'available_taxis/d2'), availability({ plate: 'ZCD-5678' })));
await check('posicion exacta en el mapa', 'deny', () =>
  setDoc(doc(otherDriver, 'available_taxis/d2'), availability({
    position: new GeoPoint(-4.06912, -78.95678),
  })));
await check('taxi fuera de Zamora en el mapa', 'deny', () =>
  setDoc(doc(otherDriver, 'available_taxis/d2'), availability({
    position: new GeoPoint(40.416, -3.703),
  })));
await check('rumbo sin redondear', 'deny', () =>
  setDoc(doc(otherDriver, 'available_taxis/d2'), availability({ heading: 30 })));
await check('nadie publica el taxi de otro', 'deny', () =>
  setDoc(doc(driver, 'available_taxis/d2'), availability()));
await check('pasajero ve los taxis disponibles', 'allow', () =>
  getDocs(collection(passenger, 'available_taxis')));
await check('taxista se quita del mapa', 'allow', async () => {
  const { deleteDoc } = await import('firebase/firestore');
  await deleteDoc(doc(otherDriver, 'available_taxis/d2'));
});

await env.cleanup();
console.log(failures === 0 ? 'TODAS LAS REGLAS OK' : `${failures} FALLAS`);
process.exit(failures === 0 ? 0 : 1);
