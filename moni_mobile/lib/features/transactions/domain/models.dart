import 'package:flutter/material.dart';

enum TxType { income, expense }

enum TxSource { manual, email, notification }

enum TxStatus { confirmed, review }

T _enumByName<T extends Enum>(List<T> values, Object? name, T fallback) =>
    values.firstWhere((v) => v.name == name, orElse: () => fallback);

int _toCents(Object? amount) {
  if (amount is num) return (amount * 100).round();
  return ((num.tryParse('$amount') ?? 0) * 100).round();
}

/// Íconos disponibles para categorías. La clave se guarda en la base de datos.
const categoryIcons = <String, IconData>{
  'restaurant': Icons.restaurant,
  'local_cafe': Icons.local_cafe,
  'shopping_cart': Icons.shopping_cart,
  'directions_car': Icons.directions_car,
  'local_gas_station': Icons.local_gas_station,
  'directions_bus': Icons.directions_bus,
  'flight': Icons.flight,
  'bolt': Icons.bolt,
  'phone_android': Icons.phone_android,
  'wifi': Icons.wifi,
  'home': Icons.home,
  'favorite': Icons.favorite,
  'local_hospital': Icons.local_hospital,
  'fitness_center': Icons.fitness_center,
  'movie': Icons.movie,
  'sports_esports': Icons.sports_esports,
  'subscriptions': Icons.subscriptions,
  'shopping_bag': Icons.shopping_bag,
  'checkroom': Icons.checkroom,
  'school': Icons.school,
  'pets': Icons.pets,
  'child_care': Icons.child_care,
  'card_giftcard': Icons.card_giftcard,
  'receipt_long': Icons.receipt_long,
  'credit_card': Icons.credit_card,
  'swap_horiz': Icons.swap_horiz,
  'savings': Icons.savings,
  'trending_up': Icons.trending_up,
  'work': Icons.work,
  'storefront': Icons.storefront,
  'more_horiz': Icons.more_horiz,
  'label': Icons.label,
};

/// Colores disponibles para categorías (ARGB).
const categoryColors = <int>[
  0xFFFF9800, 0xFFF44336, 0xFFE91E63, 0xFF9C27B0, 0xFF673AB7,
  0xFF3F51B5, 0xFF2196F3, 0xFF00BCD4, 0xFF009688, 0xFF4CAF50,
  0xFF8BC34A, 0xFFFFC107, 0xFF795548, 0xFF607D8B, 0xFF9E9E9E,
];

class Category {
  const Category({
    required this.id,
    required this.name,
    required this.type,
    required this.icon,
    required this.color,
  });

  final String id;
  final String name;
  final TxType type;
  final String icon;
  final int color;

  IconData get iconData => categoryIcons[icon] ?? Icons.label;
  Color get colorValue => Color(color);

  factory Category.fromJson(Map<String, dynamic> json) => Category(
        id: json['id'] as String,
        name: json['name'] as String,
        type: _enumByName(TxType.values, json['type'], TxType.expense),
        icon: json['icon'] as String? ?? 'label',
        color: (json['color'] as num?)?.toInt() ?? 0xFF607D8B,
      );
}

/// "Si el texto del movimiento contiene [pattern], usar [categoryId]".
class CategoryRule {
  const CategoryRule({
    required this.id,
    required this.pattern,
    required this.categoryId,
  });

  final String id;
  final String pattern;
  final String categoryId;

  factory CategoryRule.fromJson(Map<String, dynamic> json) => CategoryRule(
        id: json['id'] as String,
        pattern: json['pattern'] as String,
        categoryId: json['category_id'] as String,
      );
}

class MoneyTransaction {
  const MoneyTransaction({
    required this.id,
    required this.type,
    required this.amountCents,
    required this.currency,
    required this.occurredAt,
    required this.description,
    required this.source,
    required this.status,
    this.counterparty,
    this.categoryId,
    this.rawSubject,
  });

  final String id;
  final TxType type;
  final int amountCents;
  final String currency;
  final DateTime occurredAt;
  final String description;
  final String? counterparty;
  final String? categoryId;
  final TxSource source;
  final TxStatus status;
  final String? rawSubject;

  /// Monto con signo: positivo para ingresos, negativo para gastos.
  int get signedCents => type == TxType.income ? amountCents : -amountCents;

  /// Texto principal para mostrar en listas.
  String get title {
    if (description.isNotEmpty) return description;
    if (counterparty?.isNotEmpty ?? false) return counterparty!;
    return type == TxType.income ? 'Ingreso' : 'Gasto';
  }

  factory MoneyTransaction.fromJson(Map<String, dynamic> json) =>
      MoneyTransaction(
        id: json['id'] as String,
        type: _enumByName(TxType.values, json['type'], TxType.expense),
        amountCents: _toCents(json['amount']),
        currency: json['currency'] as String? ?? 'PEN',
        occurredAt: DateTime.parse(json['occurred_at'] as String).toLocal(),
        description: json['description'] as String? ?? '',
        counterparty: json['counterparty'] as String?,
        categoryId: json['category_id'] as String?,
        source: _enumByName(TxSource.values, json['source'], TxSource.manual),
        status: _enumByName(TxStatus.values, json['status'], TxStatus.confirmed),
        rawSubject: json['raw_subject'] as String?,
      );
}

/// Datos editables de un movimiento (crear o actualizar).
class TransactionDraft {
  const TransactionDraft({
    required this.type,
    required this.amountCents,
    required this.currency,
    required this.occurredAt,
    required this.description,
    this.counterparty,
    this.categoryId,
  });

  final TxType type;
  final int amountCents;
  final String currency;
  final DateTime occurredAt;
  final String description;
  final String? counterparty;
  final String? categoryId;

  Map<String, dynamic> toJson() => {
        'type': type.name,
        'amount': (amountCents / 100).toStringAsFixed(2),
        'currency': currency,
        'occurred_at': occurredAt.toUtc().toIso8601String(),
        'description': description.trim(),
        'counterparty': (counterparty?.trim().isEmpty ?? true)
            ? null
            : counterparty!.trim(),
        'category_id': categoryId,
      };
}
