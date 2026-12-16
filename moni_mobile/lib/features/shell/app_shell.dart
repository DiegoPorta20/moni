import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../notifications/notification_ingest.dart';
import '../settings/settings_screen.dart';
import '../stats/stats_screen.dart';
import '../transactions/providers.dart';
import '../transactions/ui/home_screen.dart';
import '../transactions/ui/movements_screen.dart';
import '../transactions/ui/transaction_form_screen.dart';

/// Navegación principal con barra inferior: Inicio, Movimientos, Análisis, Ajustes.
class AppShell extends ConsumerStatefulWidget {
  const AppShell({super.key});

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> with WidgetsBindingObserver {
  int _index = 0;

  void _go(int index) => setState(() => _index = index);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _uploadPending());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    // Al volver de los ajustes de Android, el permiso pudo haber cambiado.
    ref.invalidate(notificationAccessProvider);
    _uploadPending();
  }

  /// Sube los movimientos de Interbank que el teléfono guardó mientras Moni estaba cerrada.
  Future<void> _uploadPending() async {
    int count;
    try {
      count = await ref.read(notificationSyncProvider.notifier).run();
    } catch (_) {
      return; // Sin internet: se reintenta la próxima vez.
    }
    if (count == 0 || !mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(count == 1
          ? '1 movimiento de Interbank registrado'
          : '$count movimientos de Interbank registrados'),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final pending = ref.watch(pendingReviewProvider).length;
    final showFab = _index <= 1;

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: IndexedStack(
          index: _index,
          children: [
            HomeScreen(onSeeMovements: () => _go(1), onSeeStats: () => _go(2)),
            const MovementsScreen(),
            const StatsScreen(),
            const SettingsScreen(),
          ],
        ),
      ),
      floatingActionButton: showFab
          ? FloatingActionButton.extended(
              onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => const TransactionFormScreen(),
              )),
              icon: const Icon(Icons.add),
              label: const Text('Agregar'),
            )
          : null,
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: _go,
        destinations: [
          const NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home_rounded),
            label: 'Inicio',
          ),
          NavigationDestination(
            icon: Badge(
              isLabelVisible: pending > 0,
              label: Text('$pending'),
              child: const Icon(Icons.receipt_long_outlined),
            ),
            selectedIcon: Badge(
              isLabelVisible: pending > 0,
              label: Text('$pending'),
              child: const Icon(Icons.receipt_long),
            ),
            label: 'Movimientos',
          ),
          const NavigationDestination(
            icon: Icon(Icons.pie_chart_outline),
            selectedIcon: Icon(Icons.pie_chart),
            label: 'Análisis',
          ),
          const NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            selectedIcon: Icon(Icons.settings),
            label: 'Ajustes',
          ),
        ],
      ),
    );
  }
}
