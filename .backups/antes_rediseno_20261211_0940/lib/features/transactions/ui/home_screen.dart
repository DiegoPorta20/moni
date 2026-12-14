import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/money.dart';
import '../../../core/theme.dart';
import '../../categories/categories_screen.dart';
import '../domain/models.dart';
import '../domain/month_summary.dart';
import '../providers.dart';
import 'review_screen.dart';
import 'transaction_form_screen.dart';
import 'widgets.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  String _currency = 'PEN';

  void _openForm([MoneyTransaction? tx]) {
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => TransactionFormScreen(existing: tx),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final month = ref.watch(selectedMonthProvider);
    final monthTxs = ref.watch(monthTransactionsProvider);
    final categories = ref.watch(categoriesByIdProvider);
    final pending = ref.watch(pendingReviewProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Moni'),
        actions: [
          PopupMenuButton<String>(
            onSelected: (value) {
              switch (value) {
                case 'categories':
                  Navigator.of(context).push(MaterialPageRoute<void>(
                    builder: (_) => const CategoriesScreen(),
                  ));
                case 'logout':
                  ref.read(supabaseProvider).auth.signOut();
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(
                value: 'categories',
                child: ListTile(
                  leading: Icon(Icons.category_outlined),
                  title: Text('Categorías y reglas'),
                ),
              ),
              PopupMenuItem(
                value: 'logout',
                child: ListTile(
                  leading: Icon(Icons.logout),
                  title: Text('Cerrar sesión'),
                ),
              ),
            ],
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openForm,
        icon: const Icon(Icons.add),
        label: const Text('Agregar'),
      ),
      body: monthTxs.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text('No se pudieron cargar los movimientos.\n$e',
                textAlign: TextAlign.center),
          ),
        ),
        data: (txs) {
          final currencies = {'PEN', ...txs.map((t) => t.currency)}.toList()..sort();
          final currency = currencies.contains(_currency) ? _currency : 'PEN';
          final summary = MonthSummary.from(txs, currency);
          final visible = txs.where((t) => t.currency == currency).toList();

          return CustomScrollView(
            slivers: [
              SliverToBoxAdapter(
                child: _MonthSelector(
                  month: month,
                  onPrevious: ref.read(selectedMonthProvider.notifier).previous,
                  onNext: ref.read(selectedMonthProvider.notifier).next,
                ),
              ),
              if (currencies.length > 1)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                    child: SegmentedButton<String>(
                      segments: [
                        for (final c in currencies)
                          ButtonSegment(value: c, label: Text(currencySymbols[c] ?? c)),
                      ],
                      selected: {currency},
                      onSelectionChanged: (s) => setState(() => _currency = s.first),
                    ),
                  ),
                ),
              SliverToBoxAdapter(
                child: _SummaryCard(summary: summary, currency: currency),
              ),
              if (pending.isNotEmpty)
                SliverToBoxAdapter(child: _ReviewBanner(count: pending.length)),
              if (summary.expenseByCategory.isNotEmpty)
                SliverToBoxAdapter(
                  child: _CategoryBreakdown(
                    summary: summary,
                    currency: currency,
                    categories: categories,
                  ),
                ),
              if (visible.isEmpty)
                const SliverToBoxAdapter(
                  child: EmptyState(
                    icon: Icons.receipt_long_outlined,
                    message: 'No hay movimientos este mes.\n'
                        'Los correos de BCP y Yape aparecerán aquí solos.',
                  ),
                )
              else
                ..._groupedList(visible, categories),
              const SliverToBoxAdapter(child: SizedBox(height: 96)),
            ],
          );
        },
      ),
    );
  }

  List<Widget> _groupedList(
    List<MoneyTransaction> txs,
    Map<String, Category> categories,
  ) {
    final groups = <DateTime, List<MoneyTransaction>>{};
    for (final tx in txs) {
      groups.putIfAbsent(DateUtils.dateOnly(tx.occurredAt), () => []).add(tx);
    }
    final theme = Theme.of(context);
    return [
      for (final entry in groups.entries) ...[
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 4),
            child: Text(
              dayLabel(entry.key),
              style: theme.textTheme.labelLarge?.copyWith(
                color: theme.colorScheme.outline,
              ),
            ),
          ),
        ),
        SliverList.list(
          children: [
            for (final tx in entry.value)
              TransactionTile(
                tx: tx,
                category: categories[tx.categoryId],
                onTap: () => _openForm(tx),
              ),
          ],
        ),
      ],
    ];
  }
}

class _MonthSelector extends StatelessWidget {
  const _MonthSelector({
    required this.month,
    required this.onPrevious,
    required this.onNext,
  });

  final DateTime month;
  final VoidCallback onPrevious;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final isCurrent = month.year == now.year && month.month == now.month;
    final label = toBeginningOfSentenceCase(DateFormat.yMMMM('es').format(month));
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      child: Row(
        children: [
          IconButton(onPressed: onPrevious, icon: const Icon(Icons.chevron_left)),
          Expanded(
            child: Text(
              label,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          IconButton(
            onPressed: isCurrent ? null : onNext,
            icon: const Icon(Icons.chevron_right),
          ),
        ],
      ),
    );
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({required this.summary, required this.currency});

  final MonthSummary summary;
  final String currency;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Container(
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(28),
          gradient: LinearGradient(
            colors: [scheme.primary, Color.lerp(scheme.primary, Colors.black, 0.25)!],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Balance del mes',
                style: theme.textTheme.bodyMedium?.copyWith(
                    color: scheme.onPrimary.withValues(alpha: 0.8))),
            const SizedBox(height: 4),
            Text(
              formatMoney(summary.balanceCents, currency),
              style: theme.textTheme.headlineLarge?.copyWith(
                color: scheme.onPrimary,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: _SummaryFigure(
                    icon: Icons.south_west,
                    label: 'Ingresos',
                    value: formatMoney(summary.incomeCents, currency),
                  ),
                ),
                Expanded(
                  child: _SummaryFigure(
                    icon: Icons.north_east,
                    label: 'Gastos',
                    value: formatMoney(summary.expenseCents, currency),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _SummaryFigure extends StatelessWidget {
  const _SummaryFigure({required this.icon, required this.label, required this.value});

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final onPrimary = theme.colorScheme.onPrimary;
    return Row(
      children: [
        CircleAvatar(
          radius: 16,
          backgroundColor: onPrimary.withValues(alpha: 0.18),
          child: Icon(icon, size: 16, color: onPrimary),
        ),
        const SizedBox(width: 8),
        Flexible(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label,
                  style: theme.textTheme.labelMedium
                      ?.copyWith(color: onPrimary.withValues(alpha: 0.8))),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(value,
                    style: theme.textTheme.titleSmall?.copyWith(
                        color: onPrimary, fontWeight: FontWeight.w700)),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ReviewBanner extends StatelessWidget {
  const _ReviewBanner({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
      child: Card(
        color: scheme.tertiaryContainer,
        child: ListTile(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          leading: Icon(Icons.fact_check_outlined, color: scheme.onTertiaryContainer),
          title: Text(
            count == 1 ? '1 movimiento por revisar' : '$count movimientos por revisar',
            style: TextStyle(
                color: scheme.onTertiaryContainer, fontWeight: FontWeight.w600),
          ),
          subtitle: Text('Detectados por correo con datos incompletos',
              style: TextStyle(color: scheme.onTertiaryContainer)),
          trailing: Icon(Icons.chevron_right, color: scheme.onTertiaryContainer),
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => const ReviewScreen()),
          ),
        ),
      ),
    );
  }
}

class _CategoryBreakdown extends StatelessWidget {
  const _CategoryBreakdown({
    required this.summary,
    required this.currency,
    required this.categories,
  });

  final MonthSummary summary;
  final String currency;
  final Map<String, Category> categories;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final top = summary.expenseByCategory.take(5).toList();
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('¿En qué se fue?', style: theme.textTheme.titleMedium),
              const SizedBox(height: 16),
              for (final item in top) ...[
                _CategoryBar(
                  category: categories[item.categoryId],
                  cents: item.cents,
                  fraction: item.cents / summary.expenseCents,
                  currency: currency,
                ),
                const SizedBox(height: 12),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _CategoryBar extends StatelessWidget {
  const _CategoryBar({
    required this.category,
    required this.cents,
    required this.fraction,
    required this.currency,
  });

  final Category? category;
  final int cents;
  final double fraction;
  final String currency;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = category?.colorValue ?? expenseColor;
    return Row(
      children: [
        CategoryAvatar(category: category, size: 36),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(category?.name ?? 'Sin categoría',
                        style: theme.textTheme.bodyMedium),
                  ),
                  Text(formatMoney(cents, currency),
                      style: theme.textTheme.bodyMedium
                          ?.copyWith(fontWeight: FontWeight.w600)),
                ],
              ),
              const SizedBox(height: 6),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: fraction,
                  minHeight: 6,
                  color: color,
                  backgroundColor: color.withValues(alpha: 0.12),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
