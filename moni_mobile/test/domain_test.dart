import 'package:flutter_test/flutter_test.dart';
import 'package:moni_mobile/core/money.dart';
import 'package:moni_mobile/features/transactions/domain/models.dart';
import 'package:moni_mobile/features/transactions/domain/month_summary.dart';

MoneyTransaction tx({
  required TxType type,
  required int cents,
  String currency = 'PEN',
  DateTime? at,
  String? category,
}) =>
    MoneyTransaction(
      id: '${type.name}-$cents-${at?.toIso8601String()}',
      type: type,
      amountCents: cents,
      currency: currency,
      occurredAt: at ?? DateTime(2026, 12, 10),
      description: '',
      source: TxSource.manual,
      status: TxStatus.confirmed,
      categoryId: category,
    );

void main() {
  group('parseAmountToCents', () {
    test('acepta formatos comunes', () {
      expect(parseAmountToCents('12'), 1200);
      expect(parseAmountToCents('12.5'), 1250);
      expect(parseAmountToCents('12,50'), 1250);
      expect(parseAmountToCents('1,234.50'), 123450);
      expect(parseAmountToCents('1.234,50'), 123450);
      expect(parseAmountToCents('1,234'), 123400);
      expect(parseAmountToCents(' 0.99 '), 99);
    });

    test('rechaza valores inválidos o cero', () {
      expect(parseAmountToCents(''), isNull);
      expect(parseAmountToCents('0'), isNull);
      expect(parseAmountToCents('abc'), isNull);
      expect(parseAmountToCents('1.234'), isNull); // ambiguo: 3 decimales
      expect(parseAmountToCents('12.345.6'), isNull);
    });
  });

  test('formatMoney', () {
    expect(formatMoney(123450, 'PEN'), 'S/ 1,234.50');
    expect(formatMoney(-2000, 'USD', signed: true), r'-US$ 20.00');
    expect(formatMoney(2000, 'PEN', signed: true), '+S/ 20.00');
  });

  test('MonthSummary separa por moneda y ordena categorías', () {
    final summary = MonthSummary.from([
      tx(type: TxType.income, cents: 500000),
      tx(type: TxType.expense, cents: 3000, category: 'comida'),
      tx(type: TxType.expense, cents: 9000, category: 'casa'),
      tx(type: TxType.expense, cents: 2000, category: 'comida'),
      tx(type: TxType.expense, cents: 10000, currency: 'USD'),
    ], 'PEN');

    expect(summary.incomeCents, 500000);
    expect(summary.expenseCents, 14000);
    expect(summary.balanceCents, 486000);
    expect(summary.expenseByCategory.map((c) => c.categoryId), ['casa', 'comida']);
    expect(summary.expenseByCategory.last.cents, 5000);
  });

  test('inMonth incluye el primer día y excluye el siguiente mes', () {
    final txs = [
      tx(type: TxType.expense, cents: 1, at: DateTime(2026, 11, 30, 23, 59)),
      tx(type: TxType.expense, cents: 2, at: DateTime(2026, 12, 1)),
      tx(type: TxType.expense, cents: 3, at: DateTime(2026, 12, 31, 23, 59)),
      tx(type: TxType.expense, cents: 4, at: DateTime(2027, 1, 1)),
    ];
    expect(inMonth(txs, DateTime(2026, 12)).map((t) => t.amountCents), [2, 3]);
  });

  test('fromJson convierte el monto numérico a céntimos', () {
    final t = MoneyTransaction.fromJson({
      'id': 'a',
      'type': 'expense',
      'amount': 19.9,
      'currency': 'PEN',
      'occurred_at': '2026-12-10T15:00:00Z',
      'source': 'email',
      'status': 'review',
    });
    expect(t.amountCents, 1990);
    expect(t.source, TxSource.email);
    expect(t.status, TxStatus.review);
    expect(t.title, 'Gasto');
  });
}
