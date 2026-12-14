import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/money.dart';
import '../domain/models.dart';
import '../providers.dart';
import 'transaction_form_screen.dart';
import 'widgets.dart';

enum _Filter { all, expense, income }

/// Pestaña Movimientos: lista completa del mes con búsqueda y filtros.
class MovementsScreen extends ConsumerStatefulWidget {
  const MovementsScreen({super.key});

  @override
  ConsumerState<MovementsScreen> createState() => _MovementsScreenState();
}

class _MovementsScreenState extends ConsumerState<MovementsScreen> {
  final _search = TextEditingController();
  _Filter _filter = _Filter.all;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  bool _matches(MoneyTransaction tx, Map<String, Category> categories) {
    if (_filter == _Filter.expense && tx.type != TxType.expense) return false;
    if (_filter == _Filter.income && tx.type != TxType.income) return false;
    final q = _search.text.trim().toLowerCase();
    if (q.isEmpty) return true;
    return [
      tx.description,
      tx.counterparty ?? '',
      categories[tx.categoryId]?.name ?? '',
    ].any((s) => s.toLowerCase().contains(q));
  }

  @override
  Widget build(BuildContext context) {
    final monthTxs = ref.watch(monthTransactionsProvider);
    final categories = ref.watch(categoriesByIdProvider);
    final currency = ref.watch(effectiveCurrencyProvider);

    return CustomScrollView(
      slivers: [
        const SliverAppBar(pinned: true, title: Text('Movimientos')),
        const SliverToBoxAdapter(child: MonthSelector()),
        const SliverToBoxAdapter(child: CurrencySwitcher()),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
            child: TextField(
              controller: _search,
              onChanged: (_) => setState(() {}),
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: 'Buscar por descripción, comercio o categoría',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _search.text.isEmpty
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.close),
                        onPressed: () => setState(_search.clear),
                      ),
              ),
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
            child: Wrap(
              spacing: 8,
              children: [
                for (final (f, label) in const [
                  (_Filter.all, 'Todos'),
                  (_Filter.expense, 'Gastos'),
                  (_Filter.income, 'Ingresos'),
                ])
                  ChoiceChip(
                    label: Text(label),
                    selected: _filter == f,
                    onSelected: (_) => setState(() => _filter = f),
                  ),
              ],
            ),
          ),
        ),
        const SliverToBoxAdapter(child: ReviewBanner()),
        ...monthTxs.when(
          loading: () => const [
            SliverFillRemaining(
              hasScrollBody: false,
              child: Center(child: CircularProgressIndicator()),
            ),
          ],
          error: (e, _) => [
            SliverToBoxAdapter(
              child: EmptyState(
                icon: Icons.cloud_off_outlined,
                message: 'No se pudieron cargar los movimientos.\n$e',
              ),
            ),
          ],
          data: (txs) {
            final visible = txs
                .where((t) => t.currency == currency && _matches(t, categories))
                .toList();
            if (visible.isEmpty) {
              return [
                SliverToBoxAdapter(
                  child: EmptyState(
                    icon: Icons.search_off,
                    message: txs.isEmpty
                        ? 'No hay movimientos este mes.'
                        : 'Nada coincide con tu búsqueda.',
                  ),
                ),
              ];
            }
            return _groups(visible, categories, currency);
          },
        ),
        const SliverToBoxAdapter(child: SizedBox(height: 96)),
      ],
    );
  }

  List<Widget> _groups(
    List<MoneyTransaction> txs,
    Map<String, Category> categories,
    String currency,
  ) {
    final groups = <DateTime, List<MoneyTransaction>>{};
    for (final tx in txs) {
      groups.putIfAbsent(DateUtils.dateOnly(tx.occurredAt), () => []).add(tx);
    }
    final theme = Theme.of(context);
    return [
      for (final entry in groups.entries)
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 0, 4, 6),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          dayLabel(entry.key),
                          style: theme.textTheme.labelMedium
                              ?.copyWith(color: theme.colorScheme.outline),
                        ),
                      ),
                      Text(
                        formatMoney(
                          entry.value.fold(0, (sum, t) => sum + t.signedCents),
                          currency,
                          signed: true,
                        ),
                        style: theme.textTheme.labelMedium
                            ?.copyWith(color: theme.colorScheme.outline),
                      ),
                    ],
                  ),
                ),
                Card(
                  child: Column(
                    children: [
                      for (final tx in entry.value)
                        TransactionTile(
                          tx: tx,
                          category: categories[tx.categoryId],
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => TransactionFormScreen(existing: tx),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
    ];
  }
}
