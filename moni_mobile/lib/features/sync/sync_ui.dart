import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/config.dart';
import '../notifications/notification_ingest.dart';
import '../transactions/domain/models.dart';
import '../transactions/providers.dart';
import '../transactions/ui/widgets.dart';
import 'email_sync.dart';

/// Pide confirmación y, si el usuario acepta, sincroniza los correos.
Future<void> confirmAndSync(BuildContext context, WidgetRef ref) async {
  if (!AppConfig.isSyncConfigured) {
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        icon: const Icon(Icons.link_off),
        title: const Text('Sincronización sin configurar'),
        content: const Text(
          'Agrega MONI_SYNC_URL (la URL de la aplicación web de Apps Script) '
          'a config.json y vuelve a compilar la app. Los pasos están en el README.',
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Entendido'),
          ),
        ],
      ),
    );
    return;
  }

  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      icon: const Icon(Icons.mark_email_unread_outlined),
      title: const Text('¿Sincronizar correos?'),
      content: const Text(
        'Se leerán los correos nuevos de BCP y Yape desde la última '
        'sincronización. Puede tardar hasta un minuto.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Sincronizar'),
        ),
      ],
    ),
  );
  if (ok != true || !context.mounted) return;

  final messenger = ScaffoldMessenger.of(context);
  // Los yapeos recibidos (notificaciones) se suben aunque falle el correo.
  var received = 0;
  try {
    received = await ref.read(notificationIngestProvider).upload();
  } catch (_) {}
  try {
    final r = await ref.read(emailSyncProvider.notifier).run();
    final parts = [
      if (r.inserted > 0 || received == 0)
        switch (r.inserted) {
          0 => 'Sin movimientos nuevos',
          1 => '1 movimiento nuevo',
          _ => '${r.inserted} movimientos nuevos',
        },
      if (received > 0)
        received == 1 ? '1 yapeo recibido' : '$received yapeos recibidos',
      if (r.errors > 0)
        r.errors == 1 ? '1 correo no se entendió' : '${r.errors} correos no se entendieron',
    ];
    messenger.showSnackBar(SnackBar(content: Text('${parts.join('. ')}.')));
  } on SyncException catch (e) {
    messenger.showSnackBar(SnackBar(content: Text(e.message)));
  } catch (_) {
    messenger.showSnackBar(
      const SnackBar(content: Text('No se pudo sincronizar. Inténtalo de nuevo.')),
    );
  }
}

/// Botón de sincronizar para la barra superior.
class SyncIconButton extends ConsumerWidget {
  const SyncIconButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final running = ref.watch(emailSyncProvider).running;
    return IconButton.filledTonal(
      tooltip: 'Sincronizar correos',
      onPressed: running ? null : () => confirmAndSync(context, ref),
      icon: running
          ? const SizedBox.square(
              dimension: 18, child: CircularProgressIndicator(strokeWidth: 2.5))
          : const Icon(Icons.sync, size: 20),
    );
  }
}

/// Tarjeta con el estado de la sincronización de correos.
class SyncCard extends ConsumerWidget {
  const SyncCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final sync = ref.watch(emailSyncProvider);
    final all = ref.watch(transactionsProvider).value ?? const [];
    final lastEmailTx = all.where((t) => t.source == TxSource.email).firstOrNull;

    final String subtitle;
    if (sync.running) {
      subtitle = 'Leyendo tus correos…';
    } else if (sync.lastResult != null) {
      subtitle = 'Sincronizado a las ${DateFormat.Hm().format(sync.lastResult!.syncedAt)}';
    } else if (lastEmailTx != null) {
      subtitle = 'Último por correo: ${dayLabel(lastEmailTx.occurredAt).toLowerCase()}, '
          '${DateFormat.Hm().format(lastEmailTx.occurredAt)}';
    } else {
      subtitle = 'Trae tus movimientos de BCP y Yape';
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: scheme.secondaryContainer,
                borderRadius: BorderRadius.circular(11),
              ),
              child: Icon(Icons.mail_outline,
                  size: 18, color: scheme.onSecondaryContainer),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Correos bancarios', style: theme.textTheme.titleSmall),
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
              onPressed: sync.running ? null : () => confirmAndSync(context, ref),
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
    );
  }
}
