import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../transactions/providers.dart';
import 'interbank_notification_parser.dart';

/// Una notificación de Interbank tal como la guardó Android.
class CapturedNotification {
  const CapturedNotification({
    required this.id,
    required this.packageName,
    required this.title,
    required this.text,
    required this.postedAt,
  });

  final String id;
  final String packageName;
  final String title;
  final String text;
  final DateTime postedAt;

  factory CapturedNotification.fromJson(Map<String, dynamic> json) =>
      CapturedNotification(
        id: '${json['id'] ?? ''}',
        packageName: '${json['package'] ?? ''}',
        title: '${json['title'] ?? ''}',
        text: '${json['text'] ?? ''}',
        postedAt: DateTime.fromMillisecondsSinceEpoch(
          (json['postedAt'] as num?)?.toInt() ?? DateTime.now().millisecondsSinceEpoch,
        ),
      );

  /// La cola puede tener notificaciones de Yape de versiones anteriores de Moni.
  bool get isInterbank => packageName.toLowerCase().contains('interbank');

  BankNotification? parse() => parseInterbankNotification(title, text);

  String get rawText => [title, text].where((s) => s.trim().isNotEmpty).join(' · ');
}

/// Puente con el servicio de Android que guarda las notificaciones de
/// Interbank (android/.../MoniNotificationListener.kt).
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

  /// Pendientes de subir a Supabase.
  static Future<List<CapturedNotification>> readQueue() => _read('readQueue');

  /// Las últimas capturadas, ya subidas o no. La más reciente primero.
  static Future<List<CapturedNotification>> readRecent() async =>
      (await _read('readRecent')).reversed.toList();

  static Future<void> clearRecent() async {
    if (isSupported) await _channel.invokeMethod<void>('clearRecent');
  }

  static Future<void> remove(List<String> ids) async {
    if (ids.isNotEmpty) {
      await _channel.invokeMethod<void>('removeFromQueue', {'ids': ids});
    }
  }

  static Future<List<CapturedNotification>> _read(String method) async {
    if (!isSupported) return const [];
    final raw = await _channel.invokeMethod<String>(method) ?? '[]';
    return (jsonDecode(raw) as List)
        .cast<Map<String, dynamic>>()
        .map(CapturedNotification.fromJson)
        .toList();
  }
}

/// Sube a Supabase los movimientos de Interbank que se guardaron en el teléfono.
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
        if (item.id.isEmpty) continue;
        final tx = item.isInterbank ? item.parse() : null;
        if (tx == null) {
          // No es un movimiento (o es de otra app): se descarta sin subirlo.
          // Sigue visible en Ajustes > Notificaciones capturadas.
          done.add(item.id);
          continue;
        }

        final res = await _db.rpc('ingest_notification_transaction', params: {
          'p_external_id': item.id,
          'p_type': tx.isIncome ? 'income' : 'expense',
          'p_amount': tx.amount,
          'p_currency': tx.currency,
          'p_occurred_at': item.postedAt.toUtc().toIso8601String(),
          'p_description': tx.description,
          'p_counterparty': tx.counterparty,
          'p_status': tx.confident ? 'confirmed' : 'review',
          'p_raw_subject': item.rawText,
        });
        if (res is Map && res['inserted'] == true) inserted++;
        done.add(item.id);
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

class NotificationSyncState {
  const NotificationSyncState({this.running = false, this.lastSyncedAt});

  final bool running;

  /// Última subida exitosa en esta sesión de la app.
  final DateTime? lastSyncedAt;
}

/// Sube la cola evitando dos subidas a la vez (al abrir la app y al tocar
/// Sincronizar, por ejemplo). Si ya hay una en curso, devuelve 0.
class NotificationSync extends Notifier<NotificationSyncState> {
  @override
  NotificationSyncState build() => const NotificationSyncState();

  Future<int> run() async {
    if (state.running) return 0;
    state = NotificationSyncState(running: true, lastSyncedAt: state.lastSyncedAt);
    try {
      final count = await ref.read(notificationIngestProvider).upload();
      state = NotificationSyncState(lastSyncedAt: DateTime.now());
      return count;
    } catch (_) {
      state = NotificationSyncState(lastSyncedAt: state.lastSyncedAt);
      rethrow;
    }
  }
}

final notificationSyncProvider =
    NotifierProvider<NotificationSync, NotificationSyncState>(NotificationSync.new);

final recentNotificationsProvider =
    FutureProvider.autoDispose<List<CapturedNotification>>(
  (ref) => NotificationBridge.readRecent(),
);
