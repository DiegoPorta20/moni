import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/models.dart';

class TransactionsRepository {
  TransactionsRepository(this._db);

  final SupabaseClient _db;

  /// Todos los movimientos del usuario, actualizados en tiempo real
  /// (incluye los que llegan por correo).
  Stream<List<MoneyTransaction>> watchAll() => _db
      .from('transactions')
      .stream(primaryKey: ['id'])
      .order('occurred_at', ascending: false)
      .map((rows) => rows.map(MoneyTransaction.fromJson).toList());

  Future<List<Category>> fetchCategories() async {
    await _db.rpc('ensure_default_categories');
    final rows = await _db.from('categories').select().order('name');
    return rows.map(Category.fromJson).toList();
  }

  Future<void> create(TransactionDraft draft) =>
      _db.from('transactions').insert({...draft.toJson(), 'source': 'manual'});

  /// Guardar una edición también confirma el movimiento.
  Future<void> update(String id, TransactionDraft draft) => _db
      .from('transactions')
      .update({...draft.toJson(), 'status': TxStatus.confirmed.name})
      .eq('id', id);

  Future<void> confirm(String id) => _db
      .from('transactions')
      .update({'status': TxStatus.confirmed.name})
      .eq('id', id);

  Future<void> delete(String id) =>
      _db.from('transactions').delete().eq('id', id);

  // --- Categorías ---------------------------------------------------------

  Future<void> createCategory({
    required String name,
    required TxType type,
    required String icon,
    required int color,
  }) =>
      _db.from('categories').insert({
        'name': name.trim(),
        'type': type.name,
        'icon': icon,
        'color': color,
      });

  Future<void> updateCategory(
    String id, {
    required String name,
    required String icon,
    required int color,
  }) =>
      _db
          .from('categories')
          .update({'name': name.trim(), 'icon': icon, 'color': color})
          .eq('id', id);

  /// Los movimientos de la categoría quedan sin categoría y sus reglas se borran.
  Future<void> deleteCategory(String id) =>
      _db.from('categories').delete().eq('id', id);

  // --- Reglas -------------------------------------------------------------

  Future<List<CategoryRule>> fetchRules() async {
    final rows = await _db.from('category_rules').select().order('pattern');
    return rows.map(CategoryRule.fromJson).toList();
  }

  /// Crea la regla, o cambia su categoría si ya existe ese patrón.
  /// Devuelve el id de la regla.
  Future<String> saveRule(String pattern, String categoryId) async {
    final row = await _db
        .from('category_rules')
        .upsert(
          {'pattern': pattern.trim(), 'category_id': categoryId},
          onConflict: 'user_id,pattern',
        )
        .select('id')
        .single();
    return row['id'] as String;
  }

  Future<void> deleteRule(String id) =>
      _db.from('category_rules').delete().eq('id', id);

  Future<String> updateRule(String id, String pattern, String categoryId) async {
    await _db
        .from('category_rules')
        .update({'pattern': pattern.trim(), 'category_id': categoryId})
        .eq('id', id);
    return id;
  }

  /// Cuántos movimientos anteriores cambiarían de categoría con esta regla.
  Future<int> countRuleMatches(String ruleId) async => (await _db.rpc(
        'apply_category_rule',
        params: {'p_rule_id': ruleId, 'p_dry_run': true},
      ) as num)
          .toInt();

  /// Aplica la regla a los movimientos anteriores. Devuelve cuántos cambió.
  Future<int> applyRule(String ruleId) async => (await _db.rpc(
        'apply_category_rule',
        params: {'p_rule_id': ruleId, 'p_dry_run': false},
      ) as num)
          .toInt();
}
