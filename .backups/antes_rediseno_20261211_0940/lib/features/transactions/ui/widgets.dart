import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../core/money.dart';
import '../../../core/theme.dart';
import '../domain/models.dart';

class CategoryAvatar extends StatelessWidget {
  const CategoryAvatar({super.key, this.category, this.size = 44});

  final Category? category;
  final double size;

  @override
  Widget build(BuildContext context) {
    final color = category?.colorValue ?? Theme.of(context).colorScheme.outline;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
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
      contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 2),
      leading: CategoryAvatar(category: category),
      title: Text(
        tx.title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: theme.textTheme.bodyLarge?.copyWith(fontWeight: FontWeight.w600),
      ),
      subtitle: Row(
        children: [
          if (tx.source == TxSource.email) ...[
            Icon(Icons.mail_outline, size: 14, color: theme.colorScheme.outline),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
        ],
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            formatMoney(tx.signedCents, tx.currency, signed: true),
            style: theme.textTheme.bodyLarge?.copyWith(
              fontWeight: FontWeight.w700,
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
    final color = Theme.of(context).colorScheme.outline;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 32),
      child: Column(
        children: [
          Icon(icon, size: 48, color: color),
          const SizedBox(height: 12),
          Text(message, textAlign: TextAlign.center, style: TextStyle(color: color)),
        ],
      ),
    );
  }
}
