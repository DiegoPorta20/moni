// Sin uso en la app desde que Moni lee las notificaciones de Interbank.
// Se conserva para poder volver a sincronizar correos (ver README).
import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/config.dart';
import '../transactions/providers.dart';

/// Resultado de una sincronización de correos.
class SyncResult {
  const SyncResult({
    required this.inserted,
    required this.duplicated,
    required this.skipped,
    required this.errors,
    required this.syncedAt,
  });

  final int inserted;
  final int duplicated;
  final int skipped;
  final int errors;
  final DateTime syncedAt;

  factory SyncResult.fromJson(Map<String, dynamic> json) {
    final stats = (json['stats'] as Map?)?.cast<String, dynamic>() ?? const {};
    int n(String key) => (stats[key] as num?)?.toInt() ?? 0;
    return SyncResult(
      inserted: n('inserted'),
      duplicated: n('duplicated'),
      skipped: n('skipped'),
      errors: n('errors'),
      syncedAt: DateTime.tryParse('${json['syncedAt']}')?.toLocal() ?? DateTime.now(),
    );
  }
}

class SyncException implements Exception {
  const SyncException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Pide al script de Google (aplicación web) que lea los correos nuevos.
///
/// El script valida la sesión de Supabase que se le envía, así que no hace
/// falta guardar otra clave en la app.
class EmailSyncService {
  EmailSyncService(this._db);

  final SupabaseClient _db;

  static const _timeout = Duration(minutes: 5);

  Future<SyncResult> sync() async {
    if (!AppConfig.isSyncConfigured) {
      throw const SyncException('Falta MONI_SYNC_URL en config.json.');
    }
    var session = _db.auth.currentSession;
    if (session == null) throw const SyncException('Inicia sesión de nuevo.');
    if (session.isExpired) {
      session = (await _db.auth.refreshSession()).session ?? session;
    }

    final client = http.Client();
    try {
      final request = http.Request('POST', Uri.parse(AppConfig.syncUrl))
        ..followRedirects = false
        ..headers['Content-Type'] = 'application/json'
        ..body = jsonEncode({'accessToken': session.accessToken});
      var response =
          await http.Response.fromStream(await client.send(request)).timeout(_timeout);

      // Apps Script ejecuta el POST y responde con una redirección al resultado.
      final location = response.headers['location'];
      if (response.isRedirect || (response.statusCode ~/ 100 == 3 && location != null)) {
        response = await client.get(Uri.parse(location!)).timeout(_timeout);
      }
      return _parse(response);
    } on TimeoutException {
      throw const SyncException('El script tardó demasiado. Inténtalo de nuevo.');
    } on SyncException {
      rethrow;
    } on Exception {
      throw const SyncException('No se pudo conectar. Revisa tu internet.');
    } finally {
      client.close();
    }
  }

  SyncResult _parse(http.Response response) {
    Map<String, dynamic>? body;
    try {
      body = jsonDecode(response.body) as Map<String, dynamic>;
    } catch (_) {
      throw const SyncException(
        'El script no respondió como se esperaba. Revisa que la aplicación web '
        'esté implementada con acceso "Cualquier persona".',
      );
    }
    if (body['ok'] == true) return SyncResult.fromJson(body);
    throw SyncException(switch (body['error']) {
      'unauthorized' =>
        'El script no reconoció tu cuenta. Revisa MONI_ALLOWED_EMAIL en el script.',
      'busy' => 'Ya hay una sincronización en curso. Espera unos segundos.',
      _ => 'El script falló: ${body['message'] ?? 'error desconocido'}',
    });
  }
}

class SyncState {
  const SyncState({this.running = false, this.lastResult});

  final bool running;

  /// Última sincronización exitosa en esta sesión de la app.
  final SyncResult? lastResult;
}

class EmailSync extends Notifier<SyncState> {
  @override
  SyncState build() => const SyncState();

  Future<SyncResult> run() async {
    if (state.running) throw const SyncException('Ya se está sincronizando.');
    state = SyncState(running: true, lastResult: state.lastResult);
    try {
      final result = await EmailSyncService(ref.read(supabaseProvider)).sync();
      state = SyncState(lastResult: result);
      return result;
    } catch (_) {
      state = SyncState(lastResult: state.lastResult);
      rethrow;
    }
  }
}

final emailSyncProvider = NotifierProvider<EmailSync, SyncState>(EmailSync.new);
