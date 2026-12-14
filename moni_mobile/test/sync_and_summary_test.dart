import 'package:flutter_test/flutter_test.dart';
import 'package:moni_mobile/features/sync/email_sync.dart';
import 'package:moni_mobile/features/transactions/domain/models.dart';
import 'package:moni_mobile/features/transactions/domain/month_summary.dart';

void main() {
  test('SyncResult lee las estadísticas del script', () {
    final r = SyncResult.fromJson({
      'ok': true,
      'stats': {'inserted': 3, 'duplicated': 1, 'skipped': 2, 'errors': 1},
      'syncedAt': '2026-12-10T15:00:00.000Z',
    });
    expect(r.inserted, 3);
    expect(r.duplicated, 1);
    expect(r.skipped, 2);
    expect(r.errors, 1);
    expect(r.syncedAt.toUtc(), DateTime.utc(2026, 12, 10, 15));
  });

  test('SyncResult tolera respuestas sin estadísticas', () {
    final r = SyncResult.fromJson({'ok': true});
    expect(r.inserted, 0);
    expect(r.errors, 0);
  });

  test('MonthSummary agrupa ingresos por categoría', () {
    MoneyTransaction t(TxType type, int cents, String cat) => MoneyTransaction(
          id: '$type$cents$cat',
          type: type,
          amountCents: cents,
          currency: 'PEN',
          occurredAt: DateTime(2026, 12, 1),
          description: '',
          source: TxSource.manual,
          status: TxStatus.confirmed,
          categoryId: cat,
        );
    final s = MonthSummary.from([
      t(TxType.income, 1000, 'sueldo'),
      t(TxType.income, 500, 'extra'),
      t(TxType.income, 2000, 'sueldo'),
      t(TxType.expense, 300, 'comida'),
    ], 'PEN');
    expect(s.incomeByCategory.map((c) => (c.categoryId, c.cents)),
        [('sueldo', 3000), ('extra', 500)]);
    expect(s.expenseByCategory.single.cents, 300);
  });
}