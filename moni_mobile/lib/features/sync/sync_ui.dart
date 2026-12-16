import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../notifications/notification_ingest.dart';
import '../transactions/domain/models.dart';
import '../transactions/providers.dart';
import '../transactions/ui/widgets.dart';

/// Sube los movimientos de Interbank guardados en el teléfono. Si falta el
/// permiso de notificaciones, explica cómo activarlo.
Future<void> syncNow(BuildContext context, WidgetRef ref) async {
  final messenger = ScaffoldMessenger.of(context);
  if (!NotificationBridge.isSupported) {
    messenger.showSnackBar(const SnackBar(
      content: Text('La lectura de notificaciones solo funciona en Android.'),
    ));
    return;
  }
  if (!await NotificationBridge.isEnabled()) {
    if (context.mounted) await explainNotificationAccess(context, enabled: false);
    return;
  }

  try {
    final count = await ref.read(notificationSyncProvider.notifier).run();
    messenger.showSnackBar(SnackBar(
      content: Text(switch (count) {
        0 => 'Sin movimientos nuevos.',
        1 => '1 movimiento nuevo.',
        _ => '$count movimientos nuevos.',
      }),
    ));
  } catch (_) {
    messenger.showSnackBar(const SnackBar(
      content: Text('No se pudo sincronizar. Revisa tu internet e inténtalo de nuevo.'),
    ));
  }
}

/// Explica el permiso "Acceso a notificaciones" y abre los ajustes de Android.
Future<void> explainNotificationAccess(BuildContext context, {required bool enabled}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      icon: const Icon(Icons.notifications_active_outlined),
      title: Text(enabled ? 'Desactivar lectura' : 'Leer notificaciones de Interbank'),
      content: Text(enabled
          ? 'En la pantalla siguiente, desactiva Moni. Los movimientos que hagas '
              'después ya no se registrarán solos.'
          : 'Interbank te avisa con una notificación cada vez que envías o recibes '
              'un Plin, pagas con tarjeta o haces una transferencia. Moni la lee y '
              'registra el movimiento sola.\n\n'
              'Moni solo guarda las notificaciones de Interbank; las de otras apps '
              'se descartan.\n\n'
              'En la pantalla siguiente, activa Moni. Si aparece como '
              '"Ajuste restringido", ve a Ajustes > Apps > Moni > ⋮ > '
              'Permitir ajustes restringidos y vuelve a intentarlo.'),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Abrir ajustes'),
        ),
      ],
    ),
  );
  if (ok == true) await NotificationBridge.openSettings();
}

/// Botón de sincronizar para la barra superior.
class SyncIconButton extends ConsumerWidget {
  const SyncIconButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final running = ref.watch(notificationSyncProvider).running;
    return IconButton.filledTonal(
      tooltip: 'Sincronizar',
      onPressed: running ? null : () => syncNow(context, ref),
      icon: running
          ? const SizedBox.square(
              dimension: 18, child: CircularProgressIndicator(strokeWidth: 2.5))
          : const Icon(Icons.sync, size: 20),
    );
  }
}

/// Tarjeta con el estado de la lectura de notificaciones de Interbank.
class SyncCard extends ConsumerWidget {
  const SyncCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final sync = ref.watch(notificationSyncProvider);
    final enabled = ref.watch(notificationAccessProvider).value ?? true;
    final all = ref.watch(transactionsProvider).value ?? const [];
    final lastTx = all.where((t) => t.source == TxSource.notification).firstOrNull;

    final String subtitle;
    if (!NotificationBridge.isSupported) {
      subtitle = 'Solo disponible en Android';
    } else if (!enabled) {
      subtitle = 'Toca para activar la lectura de notificaciones';
    } else if (sync.running) {
      subtitle = 'Subiendo movimientos…';
    } else if (sync.lastSyncedAt != null) {
      subtitle = 'Sincronizado a las ${DateFormat.Hm().format(sync.lastSyncedAt!)}';
    } else if (lastTx != null) {
      subtitle = 'Último: ${dayLabel(lastTx.occurredAt).toLowerCase()}, '
          '${DateFormat.Hm().format(lastTx.occurredAt)}';
    } else {
      subtitle = 'Plin, tarjetas y transferencias';
    }

    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: enabled || !NotificationBridge.isSupported
            ? null
            : () => explainNotificationAccess(context, enabled: false),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: enabled ? scheme.secondaryContainer : scheme.errorContainer,
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(
                    enabled
                        ? Icons.notifications_active_outlined
                        : Icons.notifications_off_outlined,
                    size: 18,
                    color: enabled
                        ? scheme.onSecondaryContainer
                        : scheme.onErrorContainer),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Interbank', style: theme.textTheme.titleSmall),
                    const SizedBox(height: 1),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(color: scheme.outline),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              FilledButton.tonalIcon(
                onPressed: sync.running ? null : () => syncNow(context, ref),
                icon: sync.running
                    ? const SizedBox.square(
                        dimension: 16, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.sync, size: 16),
                label: const Text('Sincronizar'),
                style: FilledButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
