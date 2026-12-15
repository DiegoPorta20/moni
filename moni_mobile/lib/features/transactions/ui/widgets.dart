import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/money.dart';
import '../../../core/theme.dart';
import '../domain/models.dart';
import '../providers.dart';
import 'review_screen.dart';

class CategoryAvatar extends StatelessWidget {
  const CategoryAvatar({super.key, this.category, this.size = 38});

  final Category? category;
  final double size;

  @override
  Widget build(BuildContext context) {
    final color = category?.colorValue ?? Theme.of(context).colorScheme.outline;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(size * 0.32),
      ),
      child: Icon(
        category?.iconData ?? Icons.help_outline,
        color: color,
        size: size * 0.5,
      ),
    );
  }
}

class TransactionTile extends StatelessWidget {
  const TransactionTile({
    super.key,
    required this.tx,
    required this.category,
    this.onTap,
    this.trailingAction,
  });

  final MoneyTransaction tx;
  final Category? category;
  final VoidCallback? onTap;
  final Widget? trailingAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isIncome = tx.type == TxType.income;
    final subtitle = [
      category?.name ?? 'Sin categoría',
      DateFormat.Hm().format(tx.occurredAt),
    ].join(' · ');

    return ListTile(
      onTap: onTap,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14),
      minVerticalPadding: 8,
      leading: CategoryAvatar(category: category),
      title: Text(
        tx.title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
      ),
      subtitle: Row(
        children: [
          if (tx.source != TxSource.manual) ...[
            Icon(
                tx.source == TxSource.email
                    ? Icons.mail_outline
                    : Icons.notifications_none,
                size: 12,
                color: theme.colorScheme.outline),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              subtitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: theme.colorScheme.outline),
            ),
          ),
        ],
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            formatMoney(tx.signedCents, tx.currency, signed: true),
            style: theme.textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w700,
              fontFeatures: const [FontFeature.tabularFigures()],
              color: isIncome ? incomeColor : theme.colorScheme.onSurface,
            ),
          ),
          ?trailingAction,
        ],
      ),
    );
  }
}

/// "Hoy", "Ayer" o "lun 14 dic".
String dayLabel(DateTime date, {DateTime? now}) {
  final today = DateUtils.dateOnly(now ?? DateTime.now());
  final day = DateUtils.dateOnly(date);
  final diff = today.difference(day).inDays;
  if (diff == 0) return 'Hoy';
  if (diff == 1) return 'Ayer';
  return DateFormat('EEE d MMM', 'es').format(date);
}

class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.icon, required this.message});

  final IconData icon;
  final String message;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 32),
      child: Column(
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHighest.withValues(alpha: 0.6),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 26, color: scheme.outline),
          ),
          const SizedBox(height: 12),
          Text(message,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(color: scheme.outline)),
        ],
      ),
    );
  }
}

/// Título de sección con acción opcional a la derecha ("Ver todo").
class SectionHeader extends StatelessWidget {
  const SectionHeader({super.key, required this.title, this.action, this.onAction});

  final String title;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 18, 8, 4),
      child: Row(
        children: [
          Expanded(child: Text(title, style: theme.textTheme.titleSmall)),
          if (action != null)
            TextButton(onPressed: onAction, child: Text(action!)),
        ],
      ),
    );
  }
}

/// Selector de mes compartido por todas las secciones.
class MonthSelector extends ConsumerWidget {
  const MonthSelector({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final month = ref.watch(selectedMonthProvider);
    final notifier = ref.read(selectedMonthProvider.notifier);
    final now = DateTime.now();
    final isCurrent = month.year == now.year && month.month == now.month;
    final label = toBeginningOfSentenceCase(DateFormat.yMMMM('es').format(month));
    final scheme = Theme.of(context).colorScheme;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
      child: Container(
        decoration: BoxDecoration(
          color: Theme.of(context).cardTheme.color,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.4)),
        ),
        child: Row(
          children: [
            IconButton(
              onPressed: notifier.previous,
              iconSize: 20,
              icon: const Icon(Icons.chevron_left),
            ),
            Expanded(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.calendar_month_outlined, size: 16, color: scheme.primary),
                  const SizedBox(width: 8),
                  Text(label, style: Theme.of(context).textTheme.titleSmall),
                ],
              ),
            ),
            IconButton(
              onPressed: isCurrent ? null : notifier.next,
              iconSize: 20,
              icon: const Icon(Icons.chevron_right),
            ),
          ],
        ),
      ),
    );
  }
}

/// Selector de moneda. Solo se muestra si el mes tiene más de una.
class CurrencySwitcher extends ConsumerWidget {
  const CurrencySwitcher({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final currencies = ref.watch(monthCurrenciesProvider);
    if (currencies.length < 2) return const SizedBox.shrink();
    final currency = ref.watch(effectiveCurrencyProvider);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
      child: SegmentedButton<String>(
        showSelectedIcon: false,
        segments: [
          for (final c in currencies)
            ButtonSegment(value: c, label: Text(currencySymbols[c] ?? c)),
        ],
        selected: {currency},
        onSelectionChanged: (s) =>
            ref.read(selectedCurrencyProvider.notifier).select(s.first),
      ),
    );
  }
}

/// Aviso de movimientos pendientes de revisar. No ocupa espacio si no hay.
class ReviewBanner extends ConsumerWidget {
  const ReviewBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final count = ref.watch(pendingReviewProvider).length;
    if (count == 0) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
      child: Card(
        color: scheme.tertiaryContainer,
        child: ListTile(
          dense: true,
          leading: Icon(Icons.fact_check_outlined,
              size: 20, color: scheme.onTertiaryContainer),
          title: Text(
            count == 1 ? '1 movimiento por revisar' : '$count movimientos por revisar',
            style: TextStyle(
                color: scheme.onTertiaryContainer, fontWeight: FontWeight.w600),
          ),
          subtitle: Text('Llegaron por correo con datos incompletos',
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
