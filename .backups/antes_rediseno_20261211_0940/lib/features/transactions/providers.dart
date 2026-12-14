import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'data/transactions_repository.dart';
import 'domain/models.dart';
import 'domain/month_summary.dart';

final supabaseProvider = Provider<SupabaseClient>((ref) => Supabase.instance.client);

final authStateProvider = StreamProvider<AuthState>(
  (ref) => ref.watch(supabaseProvider).auth.onAuthStateChange,
);

/// Id del usuario con sesión, o null. Cambia al iniciar o cerrar sesión.
final currentUserIdProvider = Provider<String?>((ref) {
  ref.watch(authStateProvider);
  return ref.watch(supabaseProvider).auth.currentUser?.id;
});

final transactionsRepositoryProvider = Provider(
  (ref) => TransactionsRepository(ref.watch(supabaseProvider)),
);

final transactionsProvider = StreamProvider<List<MoneyTransaction>>((ref) {
  if (ref.watch(currentUserIdProvider) == null) return Stream.value(const []);
  return ref.watch(transactionsRepositoryProvider).watchAll();
});

final categoriesProvider = FutureProvider<List<Category>>((ref) {
  if (ref.watch(currentUserIdProvider) == null) return const [];
  return ref.watch(transactionsRepositoryProvider).fetchCategories();
});

final categoriesByIdProvider = Provider<Map<String, Category>>((ref) {
  final list = ref.watch(categoriesProvider).value ?? const [];
  return {for (final c in list) c.id: c};
});

final rulesProvider = FutureProvider<List<CategoryRule>>((ref) {
  if (ref.watch(currentUserIdProvider) == null) return const <CategoryRule>[];
  return ref.watch(transactionsRepositoryProvider).fetchRules();
});

class SelectedMonth extends Notifier<DateTime> {
  @override
  DateTime build() {
    final now = DateTime.now();
    return DateTime(now.year, now.month);
  }

  void previous() => state = DateTime(state.year, state.month - 1);
  void next() => state = DateTime(state.year, state.month + 1);
}

final selectedMonthProvider =
    NotifierProvider<SelectedMonth, DateTime>(SelectedMonth.new);

final monthTransactionsProvider = Provider<AsyncValue<List<MoneyTransaction>>>(
  (ref) {
    final month = ref.watch(selectedMonthProvider);
    return ref.watch(transactionsProvider).whenData((all) => inMonth(all, month));
  },
);

final pendingReviewProvider = Provider<List<MoneyTransaction>>((ref) {
  final all = ref.watch(transactionsProvider).value ?? const [];
  return all.where((t) => t.status == TxStatus.review).toList();
});
