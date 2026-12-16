import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/money.dart';
import '../../../core/theme.dart';
import '../../sync/sync_ui.dart';
import '../domain/models.dart';
import '../domain/month_summary.dart';
import '../providers.dart';
import 'transaction_form_screen.dart';
import 'widgets.dart';

/// Pestaña Inicio: resumen del mes, sincronización y lo más reciente.
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key, this.onSeeMovements, this.onSeeStats});

  final VoidCallback? onSeeMovements;
  final VoidCallback? onSeeStats;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final monthTxs = ref.watch(monthTransactionsProvider);
    final categories = ref.watch(categoriesByIdProvider);
    final currency = ref.watch(effectiveCurrencyProvider);

    return CustomScrollView(
      slivers: [
        const SliverAppBar(
          pinned: true,
          title: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Image(
                image: AssetImage('assets/brand/moni_logo.png'),
                width: 28,
                height: 28,
              ),
              SizedBox(width: 10),
              Text('Moni'),
            ],
          ),
          actions: [SyncIconButton(), SizedBox(width: 12)],
        ),
        const SliverToBoxAdapter(child: MonthSelector()),
        const SliverToBoxAdapter(child: CurrencySwitcher()),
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
            final summary = MonthSummary.from(txs, currency);
            final recent = txs.where((t) => t.currency == currency).take(5).toList();
            return [
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                  child: BalanceCard(summary: summary, currency: currency),
                ),
              ),
              const SliverToBoxAdapter(child: ReviewBanner()),
              const SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(20, 12, 20, 0),
                  child: SyncCard(),
                ),
              ),
              if (summary.expenseByCategory.isNotEmpty) ...[
                SliverToBoxAdapter(
                  child: SectionHeader(
                    title: 'Top gastos',
                    action: 'Ver análisis',
                    onAction: onSeeStats,
                  ),
                ),
                SliverToBoxAdapter(
                  child: _TopCategories(
                    summary: summary,
                    currency: currency,
                    categories: categories,
                  ),
                ),
              ],
              SliverToBoxAdapter(
                child: SectionHeader(
                  title: 'Recientes',
                  action: recent.isEmpty ? null : 'Ver todos',
                  onAction: onSeeMovements,
                ),
              ),
              if (recent.isEmpty)
                const SliverToBoxAdapter(
                  child: EmptyState(
                    icon: Icons.receipt_long_outlined,
                    message: 'No hay movimientos este mes.\n'
                        'Activa la lectura de notificaciones o agrega uno a mano.',
                  ),
                )
              else
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Card(
                      child: Column(
                        children: [
                          for (final tx in recent)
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
                  ),
                ),
            ];
          },
        ),
        const SliverToBoxAdapter(child: SizedBox(height: 96)),
      ],
    );
  }
}

/// Tarjeta principal con el balance, ingresos y gastos del mes.
class BalanceCard extends StatelessWidget {
  const BalanceCard({super.key, required this.summary, required this.currency});

  final MonthSummary summary;
  final String currency;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final dark = Color.lerp(scheme.primary, Colors.black, 0.45)!;
    final saved = summary.incomeCents == 0
        ? null
        : (summary.balanceCents / summary.incomeCents * 100).round();

    return Container(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: LinearGradient(
          colors: [scheme.primary, dark],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        boxShadow: [
          BoxShadow(
            color: scheme.primary.withValues(alpha: 0.25),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text('Balance del mes',
                  style: theme.textTheme.bodySmall
                      ?.copyWith(color: Colors.white.withValues(alpha: 0.8))),
              const Spacer(),
              if (saved != null)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    saved >= 0 ? 'Ahorras $saved%' : 'Gastas ${-saved}% de más',
                    style: theme.textTheme.labelSmall?.copyWith(
                        color: Colors.white, fontWeight: FontWeight.w600),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              formatMoney(summary.balanceCents, currency),
              style: theme.textTheme.headlineLarge?.copyWith(
                color: Colors.white,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: _Figure(
                  icon: Icons.south_west,
                  label: 'Ingresos',
                  value: formatMoney(summary.incomeCents, currency),
                  accent: const Color(0xFFB9F6CA),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _Figure(
                  icon: Icons.north_east,
                  label: 'Gastos',
                  value: formatMoney(summary.expenseCents, currency),
                  accent: const Color(0xFFFFCDD2),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Figure extends StatelessWidget {
  const _Figure({
    required this.icon,
    required this.label,
    required this.value,
    required this.accent,
  });

  final IconData icon;
  final String label;
  final String value;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 12,
            backgroundColor: accent.withValues(alpha: 0.25),
            child: Icon(icon, size: 14, color: accent),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label,
                    style: theme.textTheme.labelSmall
                        ?.copyWith(color: Colors.white.withValues(alpha: 0.8))),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(value,
                      style: theme.textTheme.titleSmall?.copyWith(
                          color: Colors.white, fontWeight: FontWeight.w700)),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _TopCategories extends StatelessWidget {
  const _TopCategories({
    required this.summary,
    required this.currency,
    required this.categories,
  });

  final MonthSummary summary;
  final String currency;
  final Map<String, Category> categories;

  @override
  Widget build(BuildContext context) {
    final top = summary.expenseByCategory.take(3).toList();
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            children: [
              for (final (i, item) in top.indexed) ...[
                if (i > 0) const SizedBox(height: 12),
                CategoryBar(
                  category: categories[item.categoryId],
                  cents: item.cents,
                  fraction: item.cents / summary.expenseCents,
                  currency: currency,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Categoría con su monto, porcentaje y barra de progreso.
class CategoryBar extends StatelessWidget {
  const CategoryBar({
    super.key,
    required this.category,
    required this.cents,
    required this.fraction,
    required this.currency,
    this.fallbackColor = expenseColor,
  });

  final Category? category;
  final int cents;
  final double fraction;
  final String currency;
  final Color fallbackColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = category?.colorValue ?? fallbackColor;
    return Row(
      children: [
        CategoryAvatar(category: category, size: 34),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(category?.name ?? 'Sin categoría',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall
                            ?.copyWith(fontWeight: FontWeight.w600)),
                  ),
                  Text(formatMoney(cents, currency),
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      )),
                ],
              ),
              const SizedBox(height: 5),
              Row(
                children: [
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: fraction,
                        minHeight: 5,
                        color: color,
                        backgroundColor: color.withValues(alpha: 0.12),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  SizedBox(
                    width: 36,
                    child: Text(
                      '${(fraction * 100).round()}%',
                      textAlign: TextAlign.end,
                      style: theme.textTheme.labelSmall
                          ?.copyWith(color: theme.colorScheme.outline),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}
