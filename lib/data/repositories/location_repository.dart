import 'dart:convert';
import 'package:sqflite_sqlcipher/sqflite.dart';
import 'package:uuid/uuid.dart';
import '../../core/database/db_helper.dart';
import '../models/location_model.dart';

class DuplicateLocationCodeException implements Exception {
  final String code;
  DuplicateLocationCodeException(this.code);

  @override
  String toString() => 'A location with code "$code" already exists.';
}

class LocationRepository {
  final DBHelper _dbHelper = DBHelper.instance;

  // Fixed ids so two devices that both seed while offline create the
  // same records instead of two "Main Store" rows with different ids.
  static const String defaultStoreId = 'loc-store-01';
  static const String defaultWarehouseId = 'loc-wh-01';

  Future<List<LocationModel>> getAllLocations() async {
    final db = await _dbHelper.database;
    final maps = await db.query('locations', orderBy: 'name ASC');
    return maps.map((map) => LocationModel.fromMap(map)).toList();
  }

  Future<void> seedDefaultLocations() async {
    final db = await _dbHelper.database;
    final count = Sqflite.firstIntValue(
        await db.rawQuery('SELECT COUNT(*) FROM locations'));
    if (count != 0) return;

    final defaults = [
      LocationModel(
          id: defaultStoreId, name: 'Main Store', code: 'STORE-01'),
      LocationModel(
          id: defaultWarehouseId,
          name: 'Main Warehouse',
          code: 'WH-01',
          isWarehouse: true),
    ];

    await db.transaction((txn) async {
      for (final loc in defaults) {
        await txn.insert('locations', loc.toMap(),
            conflictAlgorithm: ConflictAlgorithm.ignore);
        await _queueSync(txn, loc, 'CREATE');
      }
    });
  }

  Future<void> addLocation(LocationModel location) async {
    final db = await _dbHelper.database;
    await db.transaction((txn) async {
      await _ensureCodeIsFree(txn, location);
      await txn.insert('locations', location.toMap());
      await _queueSync(txn, location, 'CREATE');
    });
  }

  Future<void> updateLocation(LocationModel location) async {
    final db = await _dbHelper.database;
    await db.transaction((txn) async {
      await _ensureCodeIsFree(txn, location);
      await txn.update('locations', location.toMap(),
          where: 'id = ?', whereArgs: [location.id]);
      await _queueSync(txn, location, 'UPDATE');
    });
  }

  Future<void> _ensureCodeIsFree(Transaction txn, LocationModel location) async {
    final clash = await txn.query('locations',
        where: 'code = ? AND id != ?', whereArgs: [location.code, location.id]);
    if (clash.isNotEmpty) throw DuplicateLocationCodeException(location.code);
  }

  Future<void> _queueSync(
      Transaction txn, LocationModel loc, String action) async {
    await txn.insert('pending_changes', {
      'id': const Uuid().v4(),
      'table_name': 'locations',
      'record_id': loc.id,
      'action_type': action,
      'payload': jsonEncode(loc.toMap()),
      'created_at': DateTime.now().toIso8601String(),
      'retry_count': 0,
    });
  }
}
