import 'dart:convert';
import 'package:sqflite_sqlcipher/sqflite.dart';
import '../../core/database/db_helper.dart';
import '../models/stock_movement_model.dart';
import 'package:uuid/uuid.dart';

class InsufficientStockException implements Exception {
  final int available;
  InsufficientStockException(this.available);

  @override
  String toString() =>
      'Stock out cannot exceed available quantity. (Available: $available)';
}

/// All stock figures in the app come from this ledger:
/// stock at L = sum(qty where to = L) - sum(qty where from = L).
/// Summing that over every location gives the product's total stock.
class MovementRepository {
  final DBHelper _dbHelper = DBHelper.instance;

  Future<int> calculateStock(String productId, String locationId,
      {DatabaseExecutor? executor}) async {
    final db = executor ?? await _dbHelper.database;

    final result = await db.rawQuery('''
      SELECT
        COALESCE(SUM(CASE WHEN to_location_id = ? THEN quantity ELSE 0 END), 0) -
        COALESCE(SUM(CASE WHEN from_location_id = ? THEN quantity ELSE 0 END), 0) AS current_stock
      FROM stock_movements
      WHERE product_id = ? AND (to_location_id = ? OR from_location_id = ?)
    ''', [locationId, locationId, productId, locationId, locationId]);

    return (result.first['current_stock'] as num?)?.toInt() ?? 0;
  }

  /// Stock per product. With [locationId] it is the stock at that location,
  /// otherwise the total across all locations.
  Future<Map<String, int>> stockByProduct({String? locationId}) async {
    final db = await _dbHelper.database;

    final List<Map<String, Object?>> rows;
    if (locationId == null) {
      rows = await db.rawQuery('''
        SELECT product_id,
          COALESCE(SUM(CASE WHEN to_location_id IS NOT NULL THEN quantity ELSE 0 END), 0) -
          COALESCE(SUM(CASE WHEN from_location_id IS NOT NULL THEN quantity ELSE 0 END), 0) AS stock
        FROM stock_movements
        GROUP BY product_id
      ''');
    } else {
      rows = await db.rawQuery('''
        SELECT product_id,
          COALESCE(SUM(CASE WHEN to_location_id = ? THEN quantity ELSE 0 END), 0) -
          COALESCE(SUM(CASE WHEN from_location_id = ? THEN quantity ELSE 0 END), 0) AS stock
        FROM stock_movements
        WHERE to_location_id = ? OR from_location_id = ?
        GROUP BY product_id
      ''', [locationId, locationId, locationId, locationId]);
    }

    return {
      for (final row in rows)
        row['product_id'] as String: (row['stock'] as num? ?? 0).toInt(),
    };
  }

  /// Stock of one product at every location, keyed by location id.
  Future<Map<String, int>> stockByLocation(String productId) async {
    final db = await _dbHelper.database;
    final rows = await db.rawQuery('''
      SELECT l.id AS location_id,
        COALESCE((SELECT SUM(quantity) FROM stock_movements
                  WHERE product_id = ? AND to_location_id = l.id), 0) -
        COALESCE((SELECT SUM(quantity) FROM stock_movements
                  WHERE product_id = ? AND from_location_id = l.id), 0) AS stock
      FROM locations l
    ''', [productId, productId]);

    return {
      for (final row in rows)
        row['location_id'] as String: (row['stock'] as num? ?? 0).toInt(),
    };
  }

  /// Local-date prefix used by every "today" query (timestamps are stored
  /// as local ISO-8601 strings).
  static String todayPrefix([DateTime? now]) =>
      (now ?? DateTime.now()).toIso8601String().substring(0, 10);

  /// Saves a movement and its queue entry in ONE transaction. The available
  /// stock is checked inside the same transaction, so no other write can
  /// slip in between the check and the insert.
  Future<void> recordTransfer(StockMovementModel movement) async {
    final db = await _dbHelper.database;

    await db.transaction((txn) async {
      if (movement.fromLocationId != null) {
        final available = await calculateStock(
          movement.productId,
          movement.fromLocationId!,
          executor: txn,
        );
        if (movement.quantity > available) {
          throw InsufficientStockException(available);
        }
      }

      final userCheck = await txn
          .query('users', where: 'id = ?', whereArgs: [movement.userId]);
      if (userCheck.isEmpty) {
        throw Exception('Your profile is not cached on this device. Please sign in again.');
      }

      await txn.insert('stock_movements', movement.toMap());

      await txn.insert('pending_changes', {
        'id': const Uuid().v4(),
        'table_name': 'stock_movements',
        'record_id': movement.id,
        'action_type': 'CREATE',
        'payload': jsonEncode(movement.toMap()),
        'created_at': DateTime.now().toIso8601String(),
        'retry_count': 0,
      });
    });
  }
}
