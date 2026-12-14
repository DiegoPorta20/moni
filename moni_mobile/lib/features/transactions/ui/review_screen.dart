import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers.dart';
import 'transaction_form_screen.dart';
import 'widgets.dart';

/// Movimientos detectados por correo que el parser no pudo completar con seguridad.
class ReviewScreen extends ConsumerWidget {
  const ReviewScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pending = ref.watch(pendingReviewProvider);
    final categories = ref.watch(categoriesByIdProvider);
    final repo = ref.read(transactionsRepositoryProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Por revisar')),
      body: pending.isEmpty
          ? const EmptyState(
              icon: Icons.done_all,
              message: 'Todo revisado.',
            )
          : ListView(
              children: [
                const Padding(
                  padding: EdgeInsets.fromLTRB(20, 0, 20, 8),
                  child: Text(
                    'Toca un movimiento para corregirlo, o confirma si ya está bien.',
                  ),
                ),
                for (final tx in pending)
                  TransactionTile(
                    tx: tx,
                    category: categories[tx.categoryId],
                    onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                      builder: (_) => TransactionFormScreen(existing: tx),
                    )),
                    trailingAction: IconButton(
                      tooltip: 'Confirmar',
                      icon: const Icon(Icons.check_circle_outline),
                      onPressed: () => repo.confirm(tx.id),
                    ),
                  ),
              ],
            ),
    );
  }
}
