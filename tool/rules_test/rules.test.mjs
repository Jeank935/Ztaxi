import { readFileSync } from 'node:fs';
import {
  assertFails,
  assertSucceeds,
  initializeTestEnvironment,
} from '@firebase/rules-unit-testing';
import { deleteField, doc, getDoc, setDoc, updateDoc } from 'firebase/firestore';

const env = await initializeTestEnvironment({
  projectId: 'demo-ztaxi',
  firestore: {
    rules: readFileSync(process.argv[2], 'utf8'),
    host: '127.0.0.1',
    port: 8085,
  },
});

const as = (uid, provider) =>
  env.authenticatedContext(uid, { firebase: { sign_in_provider: provider } })
    .firestore();
const passenger = as('p1', 'anonymous');
const driver = as('d1', 'phone');
const otherDriver = as('d2', 'phone');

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
await check('taxista aprobado cambia su nombre', 'allow', () =>
  updateDoc(doc(driver, 'users/d1'), { name: 'Luis J.' }));
await check('taxista aprobado sigue sin tocar la suscripcion', 'deny', () =>
  updateDoc(doc(driver, 'users/d1'), { subscription_until: '2030-01-01' }));
await check('taxista aprobado vuelve a enviar su registro', 'allow', () =>
  setDoc(doc(driver, 'users/d1'), registration, { merge: true }));

await env.cleanup();
console.log(failures === 0 ? 'TODAS LAS REGLAS OK' : `${failures} FALLAS`);
process.exit(failures === 0 ? 0 : 1);
