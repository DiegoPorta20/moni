/**
 * Convierte un correo de BCP o Yape en un movimiento.
 *
 * No depende de APIs de Google: se puede probar con Node (`node --test`).
 *
 * IMPORTANTE: las palabras clave y etiquetas están basadas en formatos típicos
 * de correos bancarios peruanos. Ajusta INCOME_KEYWORDS, EXPENSE_KEYWORDS y
 * FIELD_LABELS con tus correos reales y agrega cada caso a los tests.
 */

/** Asuntos que no son movimientos (publicidad, seguridad, etc.). */
var IGNORE_SUBJECT = /(promo|oferta|descuento|campa[ñn]a|sorteo|gana |beneficio|encuesta|actualiza tus datos|c[oó]digo de verificaci[oó]n|clave din[aá]mica|token|inicio de sesi[oó]n)/i;

/** Frases que indican dinero que ENTRA. */
var INCOME_KEYWORDS = [
  /te yape[oó]/i,
  /te yapearon/i,
  /recibiste/i,
  /has recibido/i,
  /te (han )?(enviado|transferido|depositado)/i,
  /transferencia recibida/i,
  /abono (en|a) tu cuenta/i,
  /dep[oó]sito (en|a) tu cuenta/i,
  /ingreso de dinero/i,
];

/** Frases que indican dinero que SALE. */
var EXPENSE_KEYWORDS = [
  /yapeaste/i,
  /acabas de yapear/i,
  /cada yapeo que realices/i,
  /enviaste/i,
  /constancia de yapeo/i,
  /constancia de (pago|transferencia)/i,
  /realizaste (un|una)/i,
  /consumo/i,
  /compra/i,
  /pago de servicio/i,
  /transferencia (a terceros|interbancaria|realizada|enviada)/i,
  /retiro/i,
  /cargo en tu/i,
];

/** Etiquetas de campos en el cuerpo, por ejemplo "Monto: S/ 20.00". */
var FIELD_LABELS = {
  amount: /^(monto( total| enviado| de yapeo| de la operaci[oó]n| yapeado)?|importe|total)\b/i,
  counterparty: /^(destinatario|beneficiario|nombre del beneficiario|enviado a|para|comercio|establecimiento|empresa|remitente|ordenante|enviado por|de)\b/i,
};

var AMOUNT_RE = /(S\/\.?|PEN|US\$|USD|\$)\s*(\d{1,3}(?:,\d{3})+(?:\.\d{1,2})?|\d+(?:\.\d{1,2})?)/i;

function normalizeText_(text) {
  return String(text || '')
    .replace(/\u00a0/g, ' ')
    .replace(/\r/g, '')
    .split('\n')
    .map(function (l) { return l.replace(/[ \t]+/g, ' ').trim(); })
    .filter(function (l) { return l.length > 0; });
}

function parseAmount_(text) {
  var m = AMOUNT_RE.exec(text);
  if (!m) return null;
  var symbol = m[1].toUpperCase();
  var currency = symbol.indexOf('S/') === 0 || symbol === 'PEN' ? 'PEN' : 'USD';
  var value = Number(m[2].replace(/,/g, ''));
  if (!(value > 0)) return null;
  return { amount: Math.round(value * 100) / 100, currency: currency };
}

/**
 * Busca "Etiqueta: valor" o "Etiqueta" sola con el valor en la línea siguiente.
 * Ignora frases como "Para tu seguridad..." (etiqueta sin ":" seguida de texto).
 */
function findField_(lines, labelRe) {
  for (var i = 0; i < lines.length; i++) {
    var line = lines[i];
    var m = labelRe.exec(line);
    if (!m) continue;
    // Yape marca algunas etiquetas con "*" (por ejemplo "Monto de yapeo*").
    var after = line.slice(m[0].length).replace(/^\*+/, '');
    var hasSeparator = /^\s*[:\-]/.test(after);
    var startsWithAmount = new RegExp('^\\s*' + AMOUNT_RE.source, 'i').test(after);
    // Las etiquetas largas ("Nombre del Beneficiario") pueden ir seguidas del
    // valor sin ":". Las cortas ("Para", "De") no, para no confundirlas con frases.
    var longLabel = m[0].length >= 12;
    if (after.trim() && !hasSeparator && !startsWithAmount && !longLabel) continue;
    var rest = after.replace(/^\s*[:\-]\s*/, '').trim();
    if (rest) return rest;
    if (i + 1 < lines.length) return lines[i + 1];
  }
  return null;
}

function score_(text, patterns) {
  var n = 0;
  for (var i = 0; i < patterns.length; i++) if (patterns[i].test(text)) n++;
  return n;
}

function detectType_(subject, body) {
  var inc = score_(subject, INCOME_KEYWORDS) * 3 + score_(body, INCOME_KEYWORDS);
  var exp = score_(subject, EXPENSE_KEYWORDS) * 3 + score_(body, EXPENSE_KEYWORDS);
  if (inc === 0 && exp === 0) return null;
  return {
    type: inc > exp ? 'income' : 'expense',
    // Seguro si el asunto define el tipo y no hay empate.
    sure: inc !== exp && (score_(subject, INCOME_KEYWORDS) + score_(subject, EXPENSE_KEYWORDS)) > 0,
  };
}

function cleanCounterparty_(value) {
  if (!value) return null;
  // Quita el monto y el "*" con que Yape enmascara los nombres ("Madian Cor*").
  var v = value.replace(AMOUNT_RE, '').replace(/\*+/g, '').replace(/\s{2,}/g, ' ').trim();
  // Descarta valores que son solo números (cuentas, celulares enmascarados).
  if (v.length < 2 || /^[\d*\s\-]+$/.test(v)) return null;
  return v.slice(0, 120);
}

/**
 * @param {{id: string, subject: string, body: string, date: Date}} email
 * @returns {{ok: true, tx: object} | {ok: false, reason: string}}
 */
function parseBankEmail(email) {
  var subject = String(email.subject || '').trim();
  if (IGNORE_SUBJECT.test(subject)) return { ok: false, reason: 'not-a-transaction' };

  var lines = normalizeText_(email.body);
  var body = lines.join('\n');

  var kind = detectType_(subject, body);
  if (!kind) return { ok: false, reason: 'unknown-type' };

  var labeledAmount = findField_(lines, FIELD_LABELS.amount);
  var money = (labeledAmount && parseAmount_(labeledAmount)) || parseAmount_(subject) || parseAmount_(body);
  if (!money) return { ok: false, reason: 'no-amount' };

  var counterparty = cleanCounterparty_(findField_(lines, FIELD_LABELS.counterparty));
  var sure = kind.sure && Boolean(labeledAmount || parseAmount_(subject)) && Boolean(counterparty);

  return {
    ok: true,
    tx: {
      externalId: email.id,
      type: kind.type,
      amount: money.amount,
      currency: money.currency,
      occurredAt: email.date.toISOString(),
      description: counterparty || subject.slice(0, 200),
      counterparty: counterparty,
      status: sure ? 'confirmed' : 'review',
      rawSubject: subject.slice(0, 300),
    },
  };
}

if (typeof module !== 'undefined') {
  module.exports = { parseBankEmail: parseBankEmail };
}
