import 'models.dart';

class CategoryTotal {
  const CategoryTotal(this.categoryId, this.cents);
  final String? categoryId;
  final int cents;
}

/// Totales de un mes para una moneda.
class MonthSummary {
  const MonthSummary({
    required this.incomeCents,
    required this.expenseCents,
    required this.expenseByCategory,
  });

  final int incomeCents;
  final int expenseCents;

  /// Gastos por categoría, de mayor a menor.
  final List<CategoryTotal> expenseByCategory;

  int get balanceCents => incomeCents - expenseCents;

  factory MonthSummary.from(List<MoneyTransaction> txs, String currency) {
    var income = 0;
    var expense = 0;
    final byCategory = <String?, int>{};
    for (final tx in txs) {
      if (tx.currency != currency) continue;
      if (tx.type == TxType.income) {
        income += tx.amountCents;
      } else {
        expense += tx.amountCents;
        byCategory[tx.categoryId] = (byCategory[tx.categoryId] ?? 0) + tx.amountCents;
      }
    }
    final totals = byCategory.entries
        .map((e) => CategoryTotal(e.key, e.value))
        .toList()
      ..sort((a, b) => b.cents.compareTo(a.cents));
    return MonthSummary(
      incomeCents: income,
      expenseCents: expense,
      expenseByCategory: totals,
    );
  }
}

/// Movimientos que caen dentro del mes de [month].
List<MoneyTransaction> inMonth(List<MoneyTransaction> txs, DateTime month) {
  final start = DateTime(month.year, month.month);
  final end = DateTime(month.year, month.month + 1);
  return txs
      .where((t) => !t.occurredAt.isBefore(start) && t.occurredAt.isBefore(end))
      .toList();
}
