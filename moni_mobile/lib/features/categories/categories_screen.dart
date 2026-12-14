import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../transactions/domain/models.dart';
import '../transactions/providers.dart';
import '../transactions/ui/widgets.dart';
import 'category_editor.dart';
import 'dialogs.dart';
import 'rule_editor.dart';

/// Administrar categorías de gasto, de ingreso y reglas automáticas.
class CategoriesScreen extends ConsumerStatefulWidget {
  const CategoriesScreen({super.key});

  @override
  ConsumerState<CategoriesScreen> createState() => _CategoriesScreenState();
}

class _CategoriesScreenState extends ConsumerState<CategoriesScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 3, vsync: this)
    ..addListener(() => setState(() {}));

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  void _add() {
    switch (_tabs.index) {
      case 0:
        showCategoryEditor(context, type: TxType.expense);
      case 1:
        showCategoryEditor(context, type: TxType.income);
      default:
        showRuleEditor(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final categories = ref.watch(categoriesProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Categorías y reglas'),
        bottom: TabBar(
          controller: _tabs,
          tabs: const [Tab(text: 'Gastos'), Tab(text: 'Ingresos'), Tab(text: 'Reglas')],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _add,
        icon: const Icon(Icons.add),
        label: Text(_tabs.index == 2 ? 'Nueva regla' : 'Nueva categoría'),
      ),
      body: categories.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text(friendlyError(e))),
        data: (list) => TabBarView(
          controller: _tabs,
          children: [
            _CategoryList(categories: list.where((c) => c.type == TxType.expense).toList()),
            _CategoryList(categories: list.where((c) => c.type == TxType.income).toList()),
            const _RuleList(),
          ],
        ),
      ),
    );
  }
}

class _CategoryList extends StatelessWidget {
  const _CategoryList({required this.categories});

  final List<Category> categories;

  @override
  Widget build(BuildContext context) {
    if (categories.isEmpty) {
      return const EmptyState(
        icon: Icons.category_outlined,
        message: 'No tienes categorías aquí. Crea una con el botón de abajo.',
      );
    }
    return ListView(
      padding: const EdgeInsets.only(top: 8, bottom: 96),
      children: [
        for (final c in categories)
          ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 2),
            leading: CategoryAvatar(category: c),
            title: Text(c.name),
            trailing: const Icon(Icons.edit_outlined),
            onTap: () => showCategoryEditor(context, type: c.type, existing: c),
          ),
      ],
    );
  }
}

class _RuleList extends ConsumerWidget {
  const _RuleList();

  Future<void> _apply(BuildContext context, WidgetRef ref, CategoryRule rule) async {
    final repo = ref.read(transactionsRepositoryProvider);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final count = await repo.countRuleMatches(rule.id);
      if (!context.mounted) return;
      if (count == 0) {
        messenger.showSnackBar(const SnackBar(
          content: Text('No hay movimientos anteriores que cambiar.'),
        ));
        return;
      }
      if (!await confirmApplyRule(context, rule.pattern, count)) return;
      final changed = await repo.applyRule(rule.id);
      messenger.showSnackBar(SnackBar(
        content: Text(changed == 1
            ? '1 movimiento actualizado.'
            : '$changed movimientos actualizados.'),
      ));
    } catch (e) {
      if (context.mounted) showError(context, e);
    }
  }

  Future<void> _delete(BuildContext context, WidgetRef ref, CategoryRule rule) async {
    final ok = await confirmDelete(
      context,
      '¿Eliminar la regla «${rule.pattern}»?',
      'Los movimientos ya categorizados no cambian. '
          'Los nuevos correos ya no usarán esta regla.',
    );
    if (!ok) return;
    try {
      await ref.read(transactionsRepositoryProvider).deleteRule(rule.id);
      ref.invalidate(rulesProvider);
    } catch (e) {
      if (context.mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rules = ref.watch(rulesProvider);
    final categories = ref.watch(categoriesByIdProvider);
    final theme = Theme.of(context);

    return rules.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text(friendlyError(e))),
      data: (list) {
        if (list.isEmpty) {
          return const EmptyState(
            icon: Icons.auto_fix_high_outlined,
            message: 'Aún no tienes reglas.\n\n'
                'Crea una aquí, o marca «Usar siempre esta categoría» '
                'al corregir un movimiento que llegó por correo.',
          );
        }
        return ListView(
          padding: const EdgeInsets.only(top: 8, bottom: 96),
          children: [
            for (final rule in list)
              ListTile(
                contentPadding: const EdgeInsets.only(left: 20, right: 8),
                leading: CategoryAvatar(category: categories[rule.categoryId]),
                title: Text('Si contiene «${rule.pattern}»'),
                subtitle: Text('→ ${categories[rule.categoryId]?.name ?? '—'}'),
                onTap: () => showRuleEditor(context, existing: rule),
                trailing: PopupMenuButton<String>(
                  onSelected: (action) => action == 'apply'
                      ? _apply(context, ref, rule)
                      : _delete(context, ref, rule),
                  itemBuilder: (_) => [
                    const PopupMenuItem(
                      value: 'apply',
                      child: ListTile(
                        leading: Icon(Icons.history),
                        title: Text('Aplicar a anteriores'),
                      ),
                    ),
                    PopupMenuItem(
                      value: 'delete',
                      child: ListTile(
                        leading: Icon(Icons.delete_outline, color: theme.colorScheme.error),
                        title: Text('Eliminar',
                            style: TextStyle(color: theme.colorScheme.error)),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }
}
