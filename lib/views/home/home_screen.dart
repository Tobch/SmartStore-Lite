import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/localization/app_strings.dart';
import '../../core/services/connectivity_service.dart';
import '../../core/services/sync_service.dart';
import '../../viewmodels/auth_viewmodel.dart';
import '../../viewmodels/dashboard_viewmodel.dart';
import '../../viewmodels/product_viewmodel.dart';
import '../../viewmodels/reports_viewmodel.dart';
import '../../viewmodels/stock_movement_viewmodel.dart';
import '../dashboard/dashboard_screen.dart';
import '../movements/movement_history_screen.dart';
import '../reports/reports_screen.dart';
import '../responsive/product_master_detail_landscape.dart';
import '../settings/settings_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final SyncService _syncService = SyncService();
  int _currentIndex = 0;

  @override
  void initState() {
    super.initState();
    _syncService.dataVersion.addListener(_reloadAfterSync);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      context.read<ConnectivityService>().start();
      await _syncService.startRealtimeSync();
      _reloadAfterSync();
    });
  }

  @override
  void dispose() {
    _syncService.dataVersion.removeListener(_reloadAfterSync);
    super.dispose();
  }

  /// Local data changed because of a sync: refresh what is on screen.
  void _reloadAfterSync() {
    if (!mounted) return;
    context.read<DashboardViewModel>().loadDashboardMetrics();
    context.read<ProductViewModel>().loadProducts();
    context.read<StockMovementViewModel>().reloadMovements();
  }

  @override
  Widget build(BuildContext context) {
    final isManager = context.watch<AuthViewModel>().isManager;

    final screens = <Widget>[
      const DashboardScreen(),
      const ProductResponsiveWrapper(),
      const MovementHistoryScreen(),
      if (isManager) const ReportsScreen(),
      const SettingsScreen(),
    ];

    final destinations = <NavigationDestination>[
      NavigationDestination(icon: const Icon(Icons.dashboard), label: context.tr('dashboard')),
      NavigationDestination(icon: const Icon(Icons.inventory_2), label: context.tr('products')),
      NavigationDestination(icon: const Icon(Icons.swap_horiz), label: context.tr('movements')),
      if (isManager)
        NavigationDestination(icon: const Icon(Icons.bar_chart), label: context.tr('reports')),
      NavigationDestination(icon: const Icon(Icons.settings), label: context.tr('settings')),
    ];

    if (_currentIndex >= screens.length) {
      _currentIndex = 0;
    }

    return Scaffold(
      body: IndexedStack(
        index: _currentIndex,
        children: screens,
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _currentIndex,
        destinations: destinations,
        onDestinationSelected: (index) {
          setState(() => _currentIndex = index);
          if (index == 0) {
            context.read<DashboardViewModel>().loadDashboardMetrics();
          } else if (index == 1) {
            context.read<ProductViewModel>().loadProducts();
          } else if (index == 2) {
            context.read<StockMovementViewModel>().loadMovements();
          } else if (isManager && index == 3) {
            context.read<ReportsViewModel>().loadReports();
          }
        },
      ),
    );
  }
}
