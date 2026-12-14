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
    this.incomeByCategory = const [],
  });

  final int incomeCents;
  final int expenseCents;

  /// Gastos por categoría, de mayor a menor.
  final List<CategoryTotal> expenseByCategory;

  /// Ingresos por categoría, de mayor a menor.
  final List<CategoryTotal> incomeByCategory;

  int get balanceCents => incomeCents - expenseCents;

  factory MonthSummary.from(List<MoneyTransaction> txs, String currency) {
    var income = 0;
    var expense = 0;
    final expenseBy = <String?, int>{};
    final incomeBy = <String?, int>{};
    for (final tx in txs) {
      if (tx.currency != currency) continue;
      if (tx.type == TxType.income) {
        income += tx.amountCents;
        incomeBy[tx.categoryId] = (incomeBy[tx.categoryId] ?? 0) + tx.amountCents;
      } else {
        expense += tx.amountCents;
        expenseBy[tx.categoryId] = (expenseBy[tx.categoryId] ?? 0) + tx.amountCents;
      }
    }
    return MonthSummary(
      incomeCents: income,
      expenseCents: expense,
      expenseByCategory: _sorted(expenseBy),
      incomeByCategory: _sorted(incomeBy),
    );
  }

  static List<CategoryTotal> _sorted(Map<String?, int> totals) => totals.entries
      .map((e) => CategoryTotal(e.key, e.value))
      .toList()
    ..sort((a, b) => b.cents.compareTo(a.cents));
}

/// Movimientos que caen dentro del mes de [month].
List<MoneyTransaction> inMonth(List<MoneyTransaction> txs, DateTime month) {
  final start = DateTime(month.year, month.month);
  final end = DateTime(month.year, month.month + 1);
  return txs
      .where((t) => !t.occurredAt.isBefore(start) && t.occurredAt.isBefore(end))
      .toList();
}
