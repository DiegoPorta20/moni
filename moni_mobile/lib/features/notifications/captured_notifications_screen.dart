import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/money.dart';
import '../../core/theme.dart';
import '../transactions/ui/widgets.dart';
import 'notification_ingest.dart';

/// Últimas notificaciones de Interbank que Moni capturó, con lo que entendió
/// de cada una. Sirve para copiar el texto real cuando el parser se equivoca.
class CapturedNotificationsScreen extends ConsumerWidget {
  const CapturedNotificationsScreen({super.key});

  Future<void> _clear(BuildContext context, WidgetRef ref) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('¿Borrar el historial?'),
        content: const Text(
          'Solo se borra esta lista del teléfono. Los movimientos ya registrados '
          'no cambian.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Borrar'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await NotificationBridge.clearRecent();
    ref.invalidate(recentNotificationsProvider);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final recent = ref.watch(recentNotificationsProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Notificaciones capturadas'),
        actions: [
          IconButton(
            tooltip: 'Borrar historial',
            onPressed: () => _clear(context, ref),
            icon: const Icon(Icons.delete_sweep_outlined),
          ),
        ],
      ),
      body: recent.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => EmptyState(icon: Icons.error_outline, message: '$e'),
        data: (items) => items.isEmpty
            ? const EmptyState(
                icon: Icons.notifications_none,
                message: 'Todavía no llega ninguna notificación de Interbank.\n'
                    'Haz o recibe un Plin y vuelve aquí.',
              )
            : RefreshIndicator(
                onRefresh: () => ref.refresh(recentNotificationsProvider.future),
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                  children: [
                    const Padding(
                      padding: EdgeInsets.only(bottom: 8),
                      child: Text(
                        'Toca una para copiar su texto. Si Moni la entendió mal, '
                        'pégala en el test del parser para corregirlo.',
                      ),
                    ),
                    for (final n in items) _CapturedTile(n),
                  ],
                ),
              ),
      ),
    );
  }
}

class _CapturedTile extends StatelessWidget {
  const _CapturedTile(this.n);

  final CapturedNotification n;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tx = n.parse();

    final String result;
    final Color color;
    if (tx == null) {
      result = 'No es un movimiento (se ignora)';
      color = scheme.outline;
    } else {
      final cents = (tx.amount * 100).round() * (tx.isIncome ? 1 : -1);
      result = '${formatMoney(cents, tx.currency, signed: true)} · ${tx.description}'
          '${tx.confident ? '' : ' · por revisar'}';
      color = tx.isIncome ? incomeColor : expenseColor;
    }

    return Card(
      child: ListTile(
        isThreeLine: true,
        title: Text(n.title.isEmpty ? '(sin título)' : n.title),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 2),
            Text(n.text),
            const SizedBox(height: 6),
            Text(result,
                style: theme.textTheme.bodySmall
                    ?.copyWith(color: color, fontWeight: FontWeight.w600)),
            Text(
              '${dayLabel(n.postedAt)}, ${DateFormat.Hm().format(n.postedAt)}',
              style: theme.textTheme.bodySmall?.copyWith(color: scheme.outline),
            ),
          ],
        ),
        onTap: () async {
          await Clipboard.setData(ClipboardData(text: '${n.title}\n${n.text}'));
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Texto copiado')),
            );
          }
        },
      ),
    );
  }
}
