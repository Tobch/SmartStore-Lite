import 'package:flutter/material.dart';
import '../core/database/db_helper.dart';
import '../core/services/connectivity_service.dart';
import '../data/repositories/movement_repository.dart';

enum SyncState { online, offline, changesWaiting }

class DashboardViewModel extends ChangeNotifier {
  DashboardViewModel({ConnectivityService? connectivity})
      : _connectivity = connectivity {
    _connectivity?.addListener(notifyListeners);
  }

  final DBHelper _dbHelper = DBHelper.instance;
  final MovementRepository _movementRepo = MovementRepository();
  final ConnectivityService? _connectivity;

  double _totalStockValue = 0.0;
  int _lowStockCount = 0;
  int _todaysMovements = 0;
  int _pendingSyncCount = 0;
  bool _isLoading = true;

  double get totalStockValue => _totalStockValue;
  int get lowStockCount => _lowStockCount;
  int get todaysMovements => _todaysMovements;
  int get pendingSyncCount => _pendingSyncCount;
  bool get isLoading => _isLoading;
  bool get isOnline => _connectivity?.isOnline ?? true;

  SyncState get syncState {
    if (_pendingSyncCount > 0) return SyncState.changesWaiting;
    return isOnline ? SyncState.online : SyncState.offline;
  }

  String get syncStatus {
    switch (syncState) {
      case SyncState.changesWaiting:
        return isOnline ? 'Changes Waiting' : 'Offline • Changes Waiting';
      case SyncState.offline:
        return 'Offline';
      case SyncState.online:
        return 'Online • Synced';
    }
  }

  Future<void> loadDashboardMetrics() async {
    _isLoading = _totalStockValue == 0 && _pendingSyncCount == 0;
    notifyListeners();

    final db = await _dbHelper.database;

    final products = await db.query('products',
        columns: ['id', 'price', 'min_stock_threshold']);
    final stock = await _movementRepo.stockByProduct();

    _totalStockValue = 0.0;
    _lowStockCount = 0;
    for (final p in products) {
      final qty = stock[p['id']] ?? 0;
      final price = (p['price'] as num).toDouble();
      final threshold = (p['min_stock_threshold'] as num? ?? 0).toInt();
      _totalStockValue += qty * price;
      if (qty < threshold) _lowStockCount++;
    }

    final moveQuery = await db.rawQuery(
      'SELECT COUNT(*) AS count FROM stock_movements WHERE timestamp LIKE ?',
      ['${MovementRepository.todayPrefix()}%'],
    );
    _todaysMovements = (moveQuery.first['count'] as num).toInt();

    final syncQuery =
        await db.rawQuery('SELECT COUNT(*) AS count FROM pending_changes');
    _pendingSyncCount = (syncQuery.first['count'] as num).toInt();

    _isLoading = false;
    notifyListeners();
  }

  @override
  void dispose() {
    _connectivity?.removeListener(notifyListeners);
    super.dispose();
  }
}
