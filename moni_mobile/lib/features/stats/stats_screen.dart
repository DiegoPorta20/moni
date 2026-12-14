import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/money.dart';
import '../../core/theme.dart';
import '../transactions/domain/models.dart';
import '../transactions/domain/month_summary.dart';
import '../transactions/providers.dart';
import '../transactions/ui/home_screen.dart' show CategoryBar;
import '../transactions/ui/widgets.dart';

/// Pestaña Análisis: en qué se va el dinero y cómo evoluciona mes a mes.
class StatsScreen extends ConsumerStatefulWidget {
  const StatsScreen({super.key});

  @override
  ConsumerState<StatsScreen> createState() => _StatsScreenState();
}

class _StatsScreenState extends ConsumerState<StatsScreen> {
  TxType _type = TxType.expense;

  @override
  Widget build(BuildContext context) {
    final all = ref.watch(transactionsProvider);
    final month = ref.watch(selectedMonthProvider);
    final currency = ref.watch(effectiveCurrencyProvider);
    final categories = ref.watch(categoriesByIdProvider);

    return CustomScrollView(
      slivers: [
        const SliverAppBar(pinned: true, title: Text('Análisis')),
        const SliverToBoxAdapter(child: MonthSelector()),
        const SliverToBoxAdapter(child: CurrencySwitcher()),
        ...all.when(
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
            final monthTxs = inMonth(txs, month);
            final summary = MonthSummary.from(monthTxs, currency);
            final isExpense = _type == TxType.expense;
            final totals =
                isExpense ? summary.expenseByCategory : summary.incomeByCategory;
            final total = isExpense ? summary.expenseCents : summary.incomeCents;
            final fallback = isExpense ? expenseColor : incomeColor;

            return [
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                  child: _QuickStats(
                    txs: monthTxs.where((t) => t.currency == currency).toList(),
                    month: month,
                    summary: summary,
                    currency: currency,
                  ),
                ),
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 18, 20, 8),
                  child: SegmentedButton<TxType>(
                    showSelectedIcon: false,
                    segments: const [
                      ButtonSegment(value: TxType.expense, label: Text('Gastos')),
                      ButtonSegment(value: TxType.income, label: Text('Ingresos')),
                    ],
                    selected: {_type},
                    onSelectionChanged: (s) => setState(() => _type = s.first),
                  ),
                ),
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: totals.isEmpty
                          ? EmptyState(
                              icon: Icons.pie_chart_outline,
                              message: isExpense
                                  ? 'Sin gastos este mes.'
                                  : 'Sin ingresos este mes.',
                            )
                          : Column(
                              children: [
                                _Donut(
                                  totals: totals,
                                  total: total,
                                  currency: currency,
                                  categories: categories,
                                  fallbackColor: fallback,
                                  label: isExpense ? 'Gastado' : 'Recibido',
                                ),
                                const SizedBox(height: 18),
                                for (final (i, item) in totals.indexed) ...[
                                  if (i > 0) const SizedBox(height: 12),
                                  CategoryBar(
                                    category: categories[item.categoryId],
                                    cents: item.cents,
                                    fraction: item.cents / total,
                                    currency: currency,
                                    fallbackColor: fallback,
                                  ),
                                ],
                              ],
                            ),
                    ),
                  ),
                ),
              ),
              const SliverToBoxAdapter(child: SectionHeader(title: 'Últimos 6 meses')),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: _Trend(
                    txs: txs,
                    selected: month,
                    currency: currency,
                    onSelect: ref.read(selectedMonthProvider.notifier).select,

                  ),
                ),
              ),
            ];
          },
        ),
        const SliverToBoxAdapter(child: SizedBox(height: 32)),
      ],
    );
  }
}

class _QuickStats extends StatelessWidget {
  const _QuickStats({
    required this.txs,
    required this.month,
    required this.summary,
    required this.currency,
  });

  final List<MoneyTransaction> txs;
  final DateTime month;
  final MonthSummary summary;
  final String currency;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final isCurrent = month.year == now.year && month.month == now.month;
    final days = isCurrent ? now.day : DateUtils.getDaysInMonth(month.year, month.month);
    final expenses = txs.where((t) => t.type == TxType.expense).toList();
    final biggest = expenses.isEmpty
        ? null
        : expenses.reduce((a, b) => a.amountCents >= b.amountCents ? a : b);

    return Row(
      children: [
        Expanded(
          child: _StatTile(
            icon: Icons.today_outlined,
            label: 'Gasto por día',
            value: formatMoney((summary.expenseCents / days).round(), currency),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _StatTile(
            icon: Icons.local_fire_department_outlined,
            label: 'Mayor gasto',
            value: biggest == null ? '—' : formatMoney(biggest.amountCents, currency),
            caption: biggest?.title,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _StatTile(
            icon: Icons.receipt_long_outlined,
            label: 'Movimientos',
            value: '${txs.length}',
          ),
        ),
      ],
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.icon,
    required this.label,
    required this.value,
    this.caption,
  });

  final IconData icon;
  final String label;
  final String value;
  final String? caption;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 18, color: scheme.primary),
            const SizedBox(height: 8),
            Text(label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall?.copyWith(color: scheme.outline)),
            const SizedBox(height: 2),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(value,
                  style: theme.textTheme.titleSmall
                      ?.copyWith(fontWeight: FontWeight.w800)),
            ),
            Text(
              caption ?? ' ',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelSmall?.copyWith(color: scheme.outline),
            ),
          ],
        ),
      ),
    );
  }
}

class _Donut extends StatelessWidget {
  const _Donut({
    required this.totals,
    required this.total,
    required this.currency,
    required this.categories,
    required this.fallbackColor,
    required this.label,
  });

  final List<CategoryTotal> totals;
  final int total;
  final String currency;
  final Map<String, Category> categories;
  final Color fallbackColor;
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final segments = [
      for (final t in totals)
        (t.cents / total, categories[t.categoryId]?.colorValue ?? fallbackColor),
    ];
    return SizedBox(
      height: 156,
      child: Stack(
        alignment: Alignment.center,
        children: [
          SizedBox.square(
            dimension: 156,
            child: CustomPaint(painter: _DonutPainter(segments)),
          ),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(label,
                  style: theme.textTheme.labelMedium
                      ?.copyWith(color: theme.colorScheme.outline)),
              const SizedBox(height: 2),
              SizedBox(
                width: 100,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(formatMoney(total, currency),
                      style: theme.textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.w800)),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _DonutPainter extends CustomPainter {
  _DonutPainter(this.segments);

  final List<(double, Color)> segments;

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 18.0;
    final rect = Offset.zero & size;
    final arcRect = rect.deflate(stroke / 2);
    final gap = segments.length > 1 ? 0.04 : 0.0;
    var start = -math.pi / 2;
    for (final (fraction, color) in segments) {
      final sweep = fraction * 2 * math.pi;
      final paint = Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.butt;
      final visible = math.max(0.0, sweep - gap);
      if (visible > 0) canvas.drawArc(arcRect, start + gap / 2, visible, false, paint);
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(_DonutPainter old) => old.segments != segments;
}

class _Trend extends StatelessWidget {
  const _Trend({
    required this.txs,
    required this.selected,
    required this.currency,
    required this.onSelect,
  });

  final List<MoneyTransaction> txs;
  final DateTime selected;
  final String currency;
  final ValueChanged<DateTime> onSelect;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final now = DateTime.now();
    final months = [
      for (var i = 5; i >= 0; i--) DateTime(now.year, now.month - i),
    ];
    final summaries = [for (final m in months) MonthSummary.from(inMonth(txs, m), currency)];
    final maxCents = summaries
        .expand((s) => [s.incomeCents, s.expenseCents])
        .fold<int>(1, math.max);

    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(10, 16, 10, 10),
        child: Column(
          children: [
            SizedBox(
              height: 116,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (final (i, m) in months.indexed)
                    Expanded(
                      child: InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: () => onSelect(m),
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          decoration: BoxDecoration(
                            color: m == selected
                                ? theme.colorScheme.primaryContainer.withValues(alpha: 0.5)
                                : null,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              _Bar(fraction: summaries[i].incomeCents / maxCents,
                                  color: incomeColor),
                              const SizedBox(width: 4),
                              _Bar(fraction: summaries[i].expenseCents / maxCents,
                                  color: expenseColor),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                for (final m in months)
                  Expanded(
                    child: Text(
                      toBeginningOfSentenceCase(DateFormat('MMM', 'es').format(m))
                          .replaceAll('.', ''),
                      textAlign: TextAlign.center,
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontWeight: m == selected ? FontWeight.w800 : FontWeight.w500,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: const [
                _Legend(color: incomeColor, label: 'Ingresos'),
                SizedBox(width: 20),
                _Legend(color: expenseColor, label: 'Gastos'),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Bar extends StatelessWidget {
  const _Bar({required this.fraction, required this.color});

  final double fraction;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 400),
      curve: Curves.easeOutCubic,
      width: 8,
      height: math.max(4, 96 * fraction),
      decoration: BoxDecoration(
        color: fraction == 0 ? color.withValues(alpha: 0.2) : color,
        borderRadius: BorderRadius.circular(6),
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3)),
        ),
        const SizedBox(width: 6),
        Text(label, style: Theme.of(context).textTheme.labelSmall),
      ],
    );
  }
}
