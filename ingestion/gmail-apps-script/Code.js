/**
 * Moni: lee los correos de BCP y Yape y los envía a Supabase.
 *
 * La lectura se hace a pedido: la app llama a este script (publicado como
 * aplicación web) cuando presionas "Sincronizar correos".
 *
 * Configuración (Proyecto > Configuración > Propiedades del script):
 *   SUPABASE_URL         https://TU-PROYECTO.supabase.co
 *   SUPABASE_KEY         clave publishable (sb_publishable_...) o anon
 *   MONI_INGEST_TOKEN    token generado con admin_create_ingest_token
 *   MONI_ALLOWED_EMAIL   correo de tu usuario de Supabase (el que usas en la app)
 *
 * Luego ejecuta `setup` una vez y publica el script como aplicación web
 * (Implementar > Nueva implementación > Aplicación web). Ver README.
 */

var GMAIL_LABEL = 'moni';           // la pone tu filtro de Gmail
var ERROR_LABEL = 'moni/error';     // correos que el parser no entendió
var OVERLAP_MS = 10 * 60 * 1000;    // margen por demoras de indexación de Gmail
var PAGE_SIZE = 100;
var MAX_THREADS_PER_RUN = 500;

/**
 * Deja solo el ping diario y crea la etiqueta de errores. Ejecutar una vez.
 * Borra el trigger automático de cada 5 minutos si existía.
 */
function setup() {
  config_();
  ScriptApp.getProjectTriggers().forEach(function (t) { ScriptApp.deleteTrigger(t); });
  ScriptApp.newTrigger('ping').timeBased().everyDays(1).atHour(9).create();
  if (!GmailApp.getUserLabelByName(ERROR_LABEL)) GmailApp.createLabel(ERROR_LABEL);
  ping();
  Logger.log('Listo. Los correos se leen solo cuando sincronizas desde la app.');
}

/** Opcional: vuelve al modo automático (lee los correos cada 5 minutos). */
function enableAutoSync() {
  ScriptApp.getProjectTriggers().forEach(function (t) {
    if (t.getHandlerFunction() === 'syncEmails') ScriptApp.deleteTrigger(t);
  });
  ScriptApp.newTrigger('syncEmails').timeBased().everyMinutes(5).create();
  Logger.log('Sincronización automática activada (cada 5 minutos).');
}

/**
 * Llamado por la app con { "accessToken": "<sesión de Supabase>" }.
 * Solo sincroniza si la sesión es válida y pertenece a MONI_ALLOWED_EMAIL.
 */
function doPost(e) {
  try {
    var body = JSON.parse((e && e.postData && e.postData.contents) || '{}');
    var email = verifySupabaseUser_(body.accessToken);
    if (!email) return json_({ ok: false, error: 'unauthorized' });

    var result = syncEmails();
    if (result.busy) return json_({ ok: false, error: 'busy' });
    return json_({ ok: true, stats: result.stats, syncedAt: new Date().toISOString() });
  } catch (err) {
    Logger.log('doPost: %s', err && err.stack || err);
    return json_({ ok: false, error: 'server', message: String(err && err.message || err) });
  }
}

/** Procesa lo nuevo desde la última sincronización. */
function syncEmails() {
  var props = PropertiesService.getScriptProperties();
  var cursor = Number(props.getProperty('CURSOR_MS')) || Date.now() - 7 * 24 * 3600 * 1000;
  var result = processSince_(cursor);
  if (!result.busy) props.setProperty('CURSOR_MS', String(result.cursor));
  return result;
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
  if (!lock.tryLock(10 * 1000)) return { busy: true, cursor: cursorMs };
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
        // Crea la etiqueta si falta (por ejemplo, si no se ejecutó setup).
        var errorLabel = GmailApp.getUserLabelByName(ERROR_LABEL) || GmailApp.createLabel(ERROR_LABEL);
        m.getThread().addLabel(errorLabel);
        Logger.log('No entendí "%s" (%s)', m.getSubject(), result.reason);
      }
      maxMs = Math.max(maxMs, m.getDate().getTime());
    });

    Logger.log(JSON.stringify(stats));
    return { busy: false, cursor: maxMs, stats: stats };
  } finally {
    lock.releaseLock();
  }
}

/**
 * Valida la sesión de Supabase que envía la app. Devuelve el correo del
 * usuario si es el permitido, o null.
 */
function verifySupabaseUser_(accessToken) {
  if (!accessToken || typeof accessToken !== 'string') return null;
  var cfg = config_();
  var allowed = PropertiesService.getScriptProperties().getProperty('MONI_ALLOWED_EMAIL');
  if (!allowed) throw new Error('Falta la propiedad del script MONI_ALLOWED_EMAIL');

  var res = UrlFetchApp.fetch(cfg.url.replace(/\/$/, '') + '/auth/v1/user', {
    method: 'get',
    headers: { apikey: cfg.key, Authorization: 'Bearer ' + accessToken },
    muteHttpExceptions: true,
  });
  if (res.getResponseCode() !== 200) return null;
  var user = JSON.parse(res.getContentText());
  var email = String(user.email || '').toLowerCase();
  return email && email === allowed.trim().toLowerCase() ? email : null;
}

function json_(obj) {
  return ContentService.createTextOutput(JSON.stringify(obj))
    .setMimeType(ContentService.MimeType.JSON);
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
