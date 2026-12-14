/**
 * Moni: lee los correos de BCP y Yape y los envía a Supabase.
 *
 * Configuración (Proyecto > Configuración > Propiedades del script):
 *   SUPABASE_URL        https://TU-PROYECTO.supabase.co
 *   SUPABASE_KEY        clave publishable (sb_publishable_...) o anon
 *   MONI_INGEST_TOKEN   token generado con admin_create_ingest_token
 *
 * Luego ejecuta `setup` una vez. Opcional: `backfill` para importar historial.
 */

var GMAIL_LABEL = 'moni';           // la pone tu filtro de Gmail
var ERROR_LABEL = 'moni/error';     // correos que el parser no entendió
var OVERLAP_MS = 10 * 60 * 1000;    // margen por demoras de indexación de Gmail
var PAGE_SIZE = 100;
var MAX_THREADS_PER_RUN = 500;

/** Crea los triggers y la etiqueta de errores. Ejecutar una vez. */
function setup() {
  config_();
  ScriptApp.getProjectTriggers().forEach(function (t) { ScriptApp.deleteTrigger(t); });
  ScriptApp.newTrigger('syncEmails').timeBased().everyMinutes(5).create();
  ScriptApp.newTrigger('ping').timeBased().everyDays(1).atHour(9).create();
  if (!GmailApp.getUserLabelByName(ERROR_LABEL)) GmailApp.createLabel(ERROR_LABEL);
  ping();
  Logger.log('Listo. Se revisarán los correos con la etiqueta "%s" cada 5 minutos.', GMAIL_LABEL);
}

/** Trigger cada 5 minutos: procesa lo nuevo desde la última ejecución. */
function syncEmails() {
  var props = PropertiesService.getScriptProperties();
  var cursor = Number(props.getProperty('CURSOR_MS')) || Date.now() - 7 * 24 * 3600 * 1000;
  var newCursor = processSince_(cursor);
  props.setProperty('CURSOR_MS', String(newCursor));
}

/** Importa el historial de los últimos `days` días. Ejecutar a mano. */
function backfill() {
  var days = 90;
  processSince_(Date.now() - days * 24 * 3600 * 1000);
}

/** Mantiene activo el proyecto gratuito de Supabase (se pausa tras 7 días sin uso). */
function ping() {
  rpc_('moni_ping', {});
}

function processSince_(cursorMs) {
  var lock = LockService.getScriptLock();
  if (!lock.tryLock(10 * 1000)) return cursorMs;
  try {
    var fromMs = cursorMs - OVERLAP_MS;
    var query = 'label:' + GMAIL_LABEL + ' after:' + Math.floor(fromMs / 1000);
    var messages = [];
    for (var start = 0; start < MAX_THREADS_PER_RUN; start += PAGE_SIZE) {
      var threads = GmailApp.search(query, start, PAGE_SIZE);
      threads.forEach(function (thread) {
        thread.getMessages().forEach(function (m) {
          if (m.getDate().getTime() >= fromMs) messages.push(m);
        });
      });
      if (threads.length < PAGE_SIZE) break;
    }
    messages.sort(function (a, b) { return a.getDate() - b.getDate(); });

    var maxMs = cursorMs;
    var stats = { inserted: 0, duplicated: 0, skipped: 0, errors: 0 };
    messages.forEach(function (m) {
      var result = parseBankEmail({
        id: m.getId(),
        subject: m.getSubject(),
        body: m.getPlainBody(),
        date: m.getDate(),
      });

      if (result.ok) {
        // Si falla la red o Supabase, lanza y el cursor no avanza: se reintenta luego.
        var res = rpc_('ingest_email_transaction', {
          p_token: config_().token,
          p_external_id: result.tx.externalId,
          p_type: result.tx.type,
          p_amount: result.tx.amount,
          p_currency: result.tx.currency,
          p_occurred_at: result.tx.occurredAt,
          p_description: result.tx.description,
          p_counterparty: result.tx.counterparty,
          p_status: result.tx.status,
          p_raw_subject: result.tx.rawSubject,
        });
        if (res.inserted) stats.inserted++; else stats.duplicated++;
      } else if (result.reason === 'not-a-transaction') {
        stats.skipped++;
      } else {
        stats.errors++;
        m.getThread().addLabel(GmailApp.getUserLabelByName(ERROR_LABEL));
        Logger.log('No entendí "%s" (%s)', m.getSubject(), result.reason);
      }
      maxMs = Math.max(maxMs, m.getDate().getTime());
    });

    Logger.log(JSON.stringify(stats));
    return maxMs;
  } finally {
    lock.releaseLock();
  }
}

function config_() {
  var p = PropertiesService.getScriptProperties();
  var cfg = {
    url: p.getProperty('SUPABASE_URL'),
    key: p.getProperty('SUPABASE_KEY'),
    token: p.getProperty('MONI_INGEST_TOKEN'),
  };
  if (!cfg.url || !cfg.key || !cfg.token) {
    throw new Error('Faltan propiedades del script: SUPABASE_URL, SUPABASE_KEY, MONI_INGEST_TOKEN');
  }
  return cfg;
}

function rpc_(fn, payload) {
  var cfg = config_();
  var headers = { apikey: cfg.key };
  // Las claves anon antiguas son JWT y además van en Authorization.
  if (cfg.key.indexOf('eyJ') === 0) headers.Authorization = 'Bearer ' + cfg.key;

  var res = UrlFetchApp.fetch(cfg.url.replace(/\/$/, '') + '/rest/v1/rpc/' + fn, {
    method: 'post',
    contentType: 'application/json',
    headers: headers,
    payload: JSON.stringify(payload),
    muteHttpExceptions: true,
  });
  var code = res.getResponseCode();
  if (code >= 300) {
    throw new Error('Supabase ' + fn + ' respondió ' + code + ': ' + res.getContentText().slice(0, 300));
  }
  var text = res.getContentText();
  return text ? JSON.parse(text) : null;
}
