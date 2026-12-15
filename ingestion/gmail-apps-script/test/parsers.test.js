// Ejecutar con: node --test   (desde ingestion/gmail-apps-script)
//
// Los correos de ejemplo son INVENTADOS a partir de formatos típicos.
// Reemplázalos por copias reales (con datos sensibles tapados) apenas las tengas.

const test = require('node:test');
const assert = require('node:assert/strict');
const { parseBankEmail } = require('../Parsers.js');

const date = new Date('2026-12-10T15:30:00Z');
const email = (subject, body) => ({ id: 'msg-1', subject, date, body });

test('yapeo recibido: ingreso confirmado', () => {
  const r = parseBankEmail(email(
    'Juan Pérez te yapeó S/ 25.00',
    'Monto\nS/ 25.00\nEnviado por: Juan Pérez\nFecha: 10/12/2026 10:30',
  ));
  assert.equal(r.ok, true);
  assert.equal(r.tx.type, 'income');
  assert.equal(r.tx.amount, 25);
  assert.equal(r.tx.currency, 'PEN');
  assert.equal(r.tx.counterparty, 'Juan Pérez');
  assert.equal(r.tx.status, 'confirmed');
  assert.equal(r.tx.externalId, 'msg-1');
  assert.equal(r.tx.occurredAt, '2026-12-10T15:30:00.000Z');
});

test('yapeo enviado: gasto confirmado', () => {
  const r = parseBankEmail(email(
    'Constancia de Yapeo',
    'Yapeaste\nMonto: S/ 1,250.50\nDestinatario: Maria L.\nNro. de operación: 12345678',
  ));
  assert.equal(r.ok, true);
  assert.equal(r.tx.type, 'expense');
  assert.equal(r.tx.amount, 1250.5);
  assert.equal(r.tx.counterparty, 'Maria L.');
  assert.equal(r.tx.status, 'confirmed');
});

test('consumo con tarjeta en dólares', () => {
  const r = parseBankEmail(email(
    'Realizaste un consumo con tu Tarjeta de Crédito BCP',
    'Hola Diego,\nPara tu seguridad te informamos:\nComercio: NETFLIX.COM\nMonto: US$ 9.99',
  ));
  assert.equal(r.ok, true);
  assert.equal(r.tx.type, 'expense');
  assert.equal(r.tx.currency, 'USD');
  assert.equal(r.tx.amount, 9.99);
  assert.equal(r.tx.counterparty, 'NETFLIX.COM');
});

test('transferencia recibida sin contraparte: queda para revisar', () => {
  const r = parseBankEmail(email(
    'Transferencia recibida',
    'Te informamos que se realizó un abono en tu cuenta por S/ 3,500.00',
  ));
  assert.equal(r.ok, true);
  assert.equal(r.tx.type, 'income');
  assert.equal(r.tx.amount, 3500);
  assert.equal(r.tx.status, 'review');
  assert.equal(r.tx.description, 'Transferencia recibida');
});

test('no confunde número de cuenta con contraparte', () => {
  const r = parseBankEmail(email(
    'Constancia de Transferencia',
    'Monto: S/ 100.00\nDestinatario: ****1234',
  ));
  assert.equal(r.ok, true);
  assert.equal(r.tx.counterparty, null);
  assert.equal(r.tx.status, 'review');
});

test('ignora publicidad', () => {
  const r = parseBankEmail(email('¡Oferta! 20% de descuento en tu compra', 'Compra desde S/ 10.00'));
  assert.deepEqual(r, { ok: false, reason: 'not-a-transaction' });
});

test('sin monto: error', () => {
  const r = parseBankEmail(email('Constancia de pago', 'Tu pago fue procesado.'));
  assert.deepEqual(r, { ok: false, reason: 'no-amount' });
});

test('correo que no es movimiento', () => {
  const r = parseBankEmail(email('Bienvenido a BCP', 'Gracias por ser cliente.'));
  assert.deepEqual(r, { ok: false, reason: 'unknown-type' });
});

// Correo real de Yape (diciembre 2026), con los datos sensibles ya enmascarados por Yape.
const yapeSubject = 'Por tu seguridad, te notificaremos por cada yapeo que realices';
const yapeFields = [
  ['Monto de yapeo*', 'S/ 10.00'],
  ['Yapero', 'Diego Por*'],
  ['Tu número de celular', 'XXXXXXXXX606'],
  ['Fecha y Hora de la operación', '14 diciembre 2026 - 09:02 p. m.'],
  ['Celular del Beneficiario', 'XXXXXXXXX919'],
  ['Nombre del Beneficiario', 'Madian Cor*'],
  ['Nº de operación', '34429546'],
];
const yapeIntro = '¡Hola, Diego Por*!\n¡Acabas de yapear exitosamente!\n';

for (const [layout, sep] of [['valor en la línea siguiente', '\n'], ['valor en la misma línea', ' ']]) {
  test(`yapeo enviado (formato real, ${layout}): gasto confirmado`, () => {
    const body = yapeIntro + yapeFields.map(([k, v]) => k + sep + v).join('\n');
    const r = parseBankEmail(email(yapeSubject, body));
    assert.equal(r.ok, true);
    assert.equal(r.tx.type, 'expense');
    assert.equal(r.tx.amount, 10);
    assert.equal(r.tx.currency, 'PEN');
    assert.equal(r.tx.counterparty, 'Madian Cor');
    assert.equal(r.tx.status, 'confirmed');
  });
}
