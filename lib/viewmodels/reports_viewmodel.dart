import 'dart:io';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:csv/csv.dart';
import '../core/database/db_helper.dart';

class DailyStockFlow {
  final String dateKey;
  final String label;
  final int inQty;
  final int outQty;

  const DailyStockFlow({
    required this.dateKey,
    required this.label,
    required this.inQty,
    required this.outQty,
  });
}

class ReportsViewModel extends ChangeNotifier {
  final DBHelper _dbHelper = DBHelper.instance;

  bool _isLoading = false;
  String? _errorMessage;

  Map<String, double> _categoryStockValue = {};
  List _fastestMoving = [];
  List _movementHistory = [];
  List<DailyStockFlow> _dailyStockFlow = [];

  DateTime? _startDate;
  DateTime? _endDate;

  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;
  Map<String, double> get categoryStockValue => _categoryStockValue;
  List get fastestMoving => _fastestMoving;
  List get movementHistory => _movementHistory;
  List<DailyStockFlow> get dailyStockFlow => _dailyStockFlow;
  DateTime? get startDate => _startDate;
  DateTime? get endDate => _endDate;

  double get totalStockValue =>
      _categoryStockValue.values.fold(0.0, (sum, val) => sum + val);

  int get totalUnitsMoved => _movementHistory.fold<int>(
        0,
        (sum, row) => sum + ((row['quantity'] as num?)?.toInt() ?? 0),
      );

  Future<void> loadReports() async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final db = await _dbHelper.database;

      // 1. Calculate stock value per category from ledger
      final valueQuery = await db.rawQuery('''
        SELECT p.category, 
          SUM(
            p.price * (
              COALESCE((SELECT SUM(quantity) FROM stock_movements WHERE product_id = p.id AND (movement_type = 'IN' OR (movement_type = 'ADJUSTMENT' AND to_location_id IS NOT NULL))), 0) - 
              COALESCE((SELECT SUM(quantity) FROM stock_movements WHERE product_id = p.id AND (movement_type = 'OUT' OR (movement_type = 'ADJUSTMENT' AND from_location_id IS NOT NULL))), 0)
            )
          ) as total_value
        FROM products p
        GROUP BY p.category
      ''');

      final unsortedCategories = <MapEntry<String, double>>[];
      for (var row in valueQuery) {
        if (row['total_value'] != null) {
          final double val = (row['total_value'] as num).toDouble();
          if (val > 0) {
            final String category = (row['category'] as String?)?.trim() ?? '';
            unsortedCategories.add(
              MapEntry(category.isEmpty ? 'Uncategorized' : category, val),
            );
          }
        }
      }
      unsortedCategories.sort((a, b) => b.value.compareTo(a.value));
      _categoryStockValue = Map.fromEntries(unsortedCategories);

      // 2. Fastest moving products based on OUT movements
      _fastestMoving = await db.rawQuery('''
        SELECT p.name, SUM(s.quantity) as total_out
        FROM stock_movements s
        JOIN products p ON s.product_id = p.id
        WHERE s.movement_type = 'OUT'
        GROUP BY p.id, p.name
        ORDER BY total_out DESC
        LIMIT 5
      ''');

      // 3. Last 7 days IN vs OUT flow for bar chart
      await _loadDailyStockFlow(db);

      // 4. Movement history with safe LEFT JOIN on users
      await _loadMovementHistory();
    } catch (e) {
      _errorMessage = e.toString();
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> _loadDailyStockFlow(dynamic db) async {
    final now = DateTime.now();
    final start = DateTime(now.year, now.month, now.day).subtract(const Duration(days: 6));
    final startPrefix = start.toIso8601String().substring(0, 10);

    final rows = await db.rawQuery('''
      SELECT substr(timestamp, 1, 10) as day,
        COALESCE(SUM(CASE WHEN movement_type = 'IN' OR (movement_type = 'ADJUSTMENT' AND to_location_id IS NOT NULL) THEN quantity ELSE 0 END), 0) as in_qty,
        COALESCE(SUM(CASE WHEN movement_type = 'OUT' OR (movement_type = 'ADJUSTMENT' AND from_location_id IS NOT NULL) THEN quantity ELSE 0 END), 0) as out_qty
      FROM stock_movements
      WHERE substr(timestamp, 1, 10) >= ?
      GROUP BY day
      ORDER BY day ASC
    ''', [startPrefix]);

    final byDay = <String, Map<String, int>>{};
    for (final row in rows) {
      final day = row['day']?.toString();
      if (day != null) {
        byDay[day] = {
          'in': (row['in_qty'] as num?)?.toInt() ?? 0,
          'out': (row['out_qty'] as num?)?.toInt() ?? 0,
        };
      }
    }

    final dayFmt = DateFormat('E');
    _dailyStockFlow = List.generate(7, (i) {
      final d = start.add(Duration(days: i));
      final key = d.toIso8601String().substring(0, 10);
      final counts = byDay[key];
      return DailyStockFlow(
        dateKey: key,
        label: dayFmt.format(d),
        inQty: counts?['in'] ?? 0,
        outQty: counts?['out'] ?? 0,
      );
    });
  }

  Future<void> setDateRange(DateTime start, DateTime end) async {
    _startDate = start;
    _endDate = end;
    _isLoading = true;
    notifyListeners();

    await _loadMovementHistory();

    _isLoading = false;
    notifyListeners();
  }

  Future<void> clearDateRange() async {
    _startDate = null;
    _endDate = null;
    _isLoading = true;
    notifyListeners();

    await _loadMovementHistory();

    _isLoading = false;
    notifyListeners();
  }

  Future<void> _loadMovementHistory() async {
    final db = await _dbHelper.database;

    String query = '''
      SELECT s.timestamp, s.movement_type, s.quantity, p.name as product_name, COALESCE(u.name, 'Staff') as user_name
      FROM stock_movements s
      JOIN products p ON s.product_id = p.id
      LEFT JOIN users u ON s.user_id = u.id
    ''';

    List args = [];
    if (_startDate != null && _endDate != null) {
      query += ' WHERE s.timestamp >= ? AND s.timestamp <= ?';
      args.add(_startDate!.toIso8601String().substring(0, 10));
      args.add('${_endDate!.toIso8601String().substring(0, 10)}T23:59:59');
    }
    query += ' ORDER BY s.timestamp DESC';

    _movementHistory = await db.rawQuery(query, args);
  }

  Future<String?> exportToCSV() async {
    try {
      List<List<dynamic>> rows = [];
      rows.add(["Date", "Type", "Product", "Quantity", "User"]);

      for (var row in _movementHistory) {
        rows.add([
          row['timestamp'],
          row['movement_type'],
          row['product_name'],
          row['quantity'],
          row['user_name']
        ]);
      }

      String csvData = const ListToCsvConverter().convert(rows);

      Directory directory;
      if (Platform.isAndroid) {
        directory = Directory('/storage/emulated/0/Download');
        if (!await directory.exists()) {
          directory = await getDownloadsDirectory() ?? await getApplicationDocumentsDirectory();
        }
      } else {
        directory = await getApplicationDocumentsDirectory();
      }

      final file = File('${directory.path}/movement_report_${DateTime.now().millisecondsSinceEpoch}.csv');
      await file.writeAsString(csvData);

      return file.path;
    } catch (e) {
      _errorMessage = 'Export failed: $e';
      notifyListeners();
      return null;
    }
  }
}
