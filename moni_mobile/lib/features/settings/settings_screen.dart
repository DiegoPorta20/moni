import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/config.dart';
import '../categories/categories_screen.dart';
import '../sync/email_sync.dart';
import '../sync/sync_ui.dart';
import '../transactions/providers.dart';
import '../transactions/ui/review_screen.dart';

/// Pestaña Ajustes: cuenta, correos y organización.
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  Future<void> _signOut(BuildContext context, WidgetRef ref) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('¿Cerrar sesión?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Cerrar sesión'),
          ),
        ],
      ),
    );
    if (ok == true) await ref.read(supabaseProvider).auth.signOut();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final email = ref.watch(supabaseProvider).auth.currentUser?.email ?? '';
    final pending = ref.watch(pendingReviewProvider).length;
    final syncing = ref.watch(emailSyncProvider).running;

    return CustomScrollView(
      slivers: [
        const SliverAppBar(pinned: true, title: Text('Ajustes')),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
          sliver: SliverList.list(
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 21,
                        backgroundColor: scheme.primaryContainer,
                        child: Text(
                          email.isEmpty ? '?' : email[0].toUpperCase(),
                          style: theme.textTheme.titleMedium
                              ?.copyWith(color: scheme.onPrimaryContainer),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Mi cuenta', style: theme.textTheme.titleSmall),
                            Text(email,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodySmall
                                    ?.copyWith(color: scheme.outline)),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const _GroupLabel('Correos'),
              _Group(children: [
                ListTile(
                  leading: const Icon(Icons.sync),
                  title: const Text('Sincronizar correos'),
                  subtitle: Text(AppConfig.isSyncConfigured
                      ? 'Lee los correos nuevos de BCP y Yape'
                      : 'Falta configurar MONI_SYNC_URL'),
                  trailing: syncing
                      ? const SizedBox.square(
                          dimension: 20,
                          child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.chevron_right),
                  onTap: syncing ? null : () => confirmAndSync(context, ref),
                ),
                ListTile(
                  leading: const Icon(Icons.fact_check_outlined),
                  title: const Text('Por revisar'),
                  subtitle: const Text('Movimientos con datos incompletos'),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (pending > 0) Badge(label: Text('$pending')),
                      const SizedBox(width: 8),
                      const Icon(Icons.chevron_right),
                    ],
                  ),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(builder: (_) => const ReviewScreen()),
                  ),
                ),
              ]),
              const _GroupLabel('Organización'),
              _Group(children: [
                ListTile(
                  leading: const Icon(Icons.category_outlined),
                  title: const Text('Categorías y reglas'),
                  subtitle: const Text('Íconos, colores y categorización automática'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(builder: (_) => const CategoriesScreen()),
                  ),
                ),
              ]),
              const _GroupLabel('Cuenta'),
              _Group(children: [
                ListTile(
                  leading: Icon(Icons.logout, color: scheme.error),
                  title: Text('Cerrar sesión', style: TextStyle(color: scheme.error)),
                  onTap: () => _signOut(context, ref),
                ),
              ]),
            ],
          ),
        ),
      ],
    );
  }
}

class _GroupLabel extends StatelessWidget {
  const _GroupLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 20, 4, 6),
      child: Text(text.toUpperCase(),
          style: theme.textTheme.labelSmall?.copyWith(
            color: theme.colorScheme.outline,
            letterSpacing: 1.1,
            fontWeight: FontWeight.w700,
          )),
    );
  }
}

class _Group extends StatelessWidget {
  const _Group({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Column(
        children: [
          for (final (i, child) in children.indexed) ...[
            if (i > 0) const Divider(height: 1, indent: 48),
            child,
          ],
        ],
      ),
    );
  }
}
