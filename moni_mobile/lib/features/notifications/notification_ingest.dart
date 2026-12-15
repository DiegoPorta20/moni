import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../transactions/providers.dart';
import 'yape_notification_parser.dart';

/// Puente con el servicio de Android que guarda las notificaciones de Yape
/// (android/.../MoniNotificationListener.kt).
class NotificationBridge {
  static const _channel = MethodChannel('moni/notifications');

  static bool get isSupported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static Future<bool> isEnabled() async {
    if (!isSupported) return false;
    return await _channel.invokeMethod<bool>('isEnabled') ?? false;
  }

  /// Abre la pantalla de Android "Acceso a notificaciones".
  static Future<void> openSettings() async {
    if (isSupported) await _channel.invokeMethod<void>('openSettings');
  }

  static Future<List<Map<String, dynamic>>> readQueue() async {
    if (!isSupported) return const [];
    final raw = await _channel.invokeMethod<String>('readQueue') ?? '[]';
    return (jsonDecode(raw) as List).cast<Map<String, dynamic>>();
  }

  static Future<void> remove(List<String> ids) async {
    if (ids.isNotEmpty) {
      await _channel.invokeMethod<void>('removeFromQueue', {'ids': ids});
    }
  }
}

/// Sube a Supabase los yapeos recibidos que se guardaron en el teléfono.
///
/// Devuelve cuántos movimientos nuevos se crearon. Si falla la red, lo que no
/// se pudo subir queda en la cola para la próxima vez.
class NotificationIngestService {
  NotificationIngestService(this._db);

  final SupabaseClient _db;

  Future<int> upload() async {
    if (!NotificationBridge.isSupported || _db.auth.currentSession == null) return 0;

    final items = await NotificationBridge.readQueue();
    var inserted = 0;
    final done = <String>[];
    try {
      for (final item in items) {
        final id = '${item['id'] ?? ''}';
        if (id.isEmpty) continue;
        final title = '${item['title'] ?? ''}';
        final text = '${item['text'] ?? ''}';
        final income = parseYapeNotification(title, text);
        if (income == null) {
          // No es un yapeo recibido: se descarta sin subirlo.
          done.add(id);
          continue;
        }

        final postedAt = DateTime.fromMillisecondsSinceEpoch(
          (item['postedAt'] as num?)?.toInt() ?? DateTime.now().millisecondsSinceEpoch,
        );
        final res = await _db.rpc('ingest_notification_transaction', params: {
          'p_external_id': id,
          'p_type': 'income',
          'p_amount': income.amount,
          'p_currency': income.currency,
          'p_occurred_at': postedAt.toUtc().toIso8601String(),
          'p_description': income.counterparty ?? 'Yapeo recibido',
          'p_counterparty': income.counterparty,
          'p_status': income.counterparty == null ? 'review' : 'confirmed',
          'p_raw_subject': [title, text].where((s) => s.trim().isNotEmpty).join(' · '),
        });
        if (res is Map && res['inserted'] == true) inserted++;
        done.add(id);
      }
    } finally {
      await NotificationBridge.remove(done);
    }
    return inserted;
  }
}

/// Si el permiso de notificaciones está activo. Se recalcula al volver a la app.
final notificationAccessProvider = FutureProvider.autoDispose<bool>(
  (ref) => NotificationBridge.isEnabled(),
);

final notificationIngestProvider = Provider<NotificationIngestService>(
  (ref) => NotificationIngestService(ref.watch(supabaseProvider)),
);
