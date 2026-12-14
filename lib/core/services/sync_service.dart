import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:sqflite_sqlcipher/sqflite.dart';
import '../database/db_helper.dart';
import 'notification_service.dart';

/// Offline-first sync between SQLite and Firestore.
///
/// * Upload: every local write adds a row to `pending_changes`. The queue is
///   uploaded oldest-first; when the same record was changed several times
///   only the newest payload is sent. Uploads use the device-generated id
///   with set(merge), so an upload retried after a lost connection
///   overwrites the same document instead of creating a duplicate.
/// * Download: Firestore listeners keep SQLite up to date. A record that
///   still has a pending local change is not overwritten; its conflict is
///   resolved when the change is uploaded.
/// * Conflicts: a product edited on two devices keeps the newer
///   `updated_at` and logs the other version to `sync_conflicts`; an
///   OUT/TRANSFER that would make the cloud ledger negative is flagged
///   CONFLICT for a manager to review.
class SyncService {
  static final SyncService _instance = SyncService._internal();
  factory SyncService() => _instance;
  SyncService._internal();

  static const List<String> syncedCollections = [
    'users',
    'locations',
    'products',
    'stock_movements',
  ];

  FirebaseFirestore get _firestore => FirebaseFirestore.instance;
  final DBHelper _dbHelper = DBHelper.instance;
  final List<StreamSubscription> _remoteSubscriptions = [];
  final Map<String, Set<String>> _tableColumns = {};
  final Map<String, Map<String, dynamic>> _deferredMovements = {};

  Future<int>? _runningSync;

  /// Incremented whenever local data changes because of a sync, so screens
  /// can reload.
  final ValueNotifier<int> dataVersion = ValueNotifier(0);

  bool get isListening => _remoteSubscriptions.isNotEmpty;

  Future<void> startRealtimeSync() async {
    await syncPendingChanges(pullAfterUpload: false);
    if (isListening) return;

    for (final collectionName in syncedCollections) {
      final subscription = _firestore
          .collection(collectionName)
          .snapshots()
          .listen((snapshot) async {
        try {
          await _applyRemoteSnapshot(collectionName, snapshot);
        } catch (e) {
          debugPrint('Remote sync listener error for $collectionName: $e');
        }
      }, onError: (e) {
        debugPrint('Remote sync listener failed for $collectionName: $e');
      });
      _remoteSubscriptions.add(subscription);
    }
  }

  Future<void> stopRealtimeSync() async {
    for (final subscription in _remoteSubscriptions) {
      await subscription.cancel();
    }
    _remoteSubscriptions.clear();
  }

  /// Uploads the pending queue, then (if the listeners are not running)
  /// downloads remote changes. Concurrent calls share one run.
  Future<int> syncPendingChanges({bool pullAfterUpload = true}) {
    final running = _runningSync;
    if (running != null) return running;

    final run = _sync(pullAfterUpload).whenComplete(() => _runningSync = null);
    _runningSync = run;
    return run;
  }

  Future<int> _sync(bool pullAfterUpload) async {
    final uploaded = await _uploadPendingChanges();
    if (pullAfterUpload && !isListening) {
      await pullRemoteChanges();
    }
    if (uploaded > 0) dataVersion.value++;
    return uploaded;
  }

  Future<void> pullRemoteChanges() async {
    final db = await _dbHelper.database;
    try {
      for (final collectionName in syncedCollections) {
        final snaps = await _firestore.collection(collectionName).get();
        final pending = await _pendingRecordIds(db, collectionName);
        for (final doc in snaps.docs) {
          await _upsertRemoteRow(db, collectionName, doc.id, doc.data(), pending);
        }
      }
      await _retryDeferredMovements(db);
      dataVersion.value++;
    } catch (e) {
      debugPrint('Error pulling remote changes: $e');
    }
  }

  Future<void> _applyRemoteSnapshot(
    String collectionName,
    QuerySnapshot<Map<String, dynamic>> snapshot,
  ) async {
    if (snapshot.docChanges.isEmpty) return;

    final db = await _dbHelper.database;
    final pending = await _pendingRecordIds(db, collectionName);

    for (final change in snapshot.docChanges) {
      if (change.type == DocumentChangeType.removed) {
        if (pending.contains(change.doc.id)) continue;
        try {
          await db.delete(collectionName,
              where: 'id = ?', whereArgs: [change.doc.id]);
        } catch (e) {
          debugPrint('Kept $collectionName/${change.doc.id}: still referenced ($e)');
        }
        continue;
      }

      final data = change.doc.data();
      if (data == null) continue;
      await _upsertRemoteRow(db, collectionName, change.doc.id, data, pending);
    }

    if (collectionName != 'stock_movements') {
      await _retryDeferredMovements(db);
    }
    dataVersion.value++;
  }

  Future<Set<String>> _pendingRecordIds(Database db, String table) async {
    final rows = await db.query('pending_changes',
        columns: ['record_id'], where: 'table_name = ?', whereArgs: [table]);
    return rows.map((r) => r['record_id'].toString()).toSet();
  }

  Future<void> _upsertRemoteRow(
    Database db,
    String table,
    String docId,
    Map<String, dynamic> data,
    Set<String> pendingIds,
  ) async {
    final row = await _normalizeForSqlite(db, table, data);
    row['id'] ??= docId;
    final id = row['id'].toString();

    // Local change not uploaded yet: keep it, the upload resolves the conflict.
    if (pendingIds.contains(id)) return;

    if (table == 'stock_movements' && !await _referencesExist(db, row)) {
      _deferredMovements[id] = row;
      return;
    }

    if (table == 'products') {
      final clash = await db.query('products',
          columns: ['id'],
          where: 'barcode = ? AND id != ?',
          whereArgs: [row['barcode'], id]);
      if (clash.isNotEmpty) {
        debugPrint('Skipped product $id: barcode ${row['barcode']} already used by ${clash.first['id']}');
        return;
      }
    }

    try {
      final updated =
          await db.update(table, row, where: 'id = ?', whereArgs: [id]);
      if (updated == 0) {
        await db.insert(table, row);
      }
    } catch (e) {
      debugPrint('Could not store $table/$id from Firestore: $e');
    }
  }

  Future<void> _retryDeferredMovements(Database db) async {
    if (_deferredMovements.isEmpty) return;
    final pending = await _pendingRecordIds(db, 'stock_movements');
    final waiting = Map.of(_deferredMovements);
    _deferredMovements.clear();
    for (final entry in waiting.entries) {
      await _upsertRemoteRow(db, 'stock_movements', entry.key, entry.value, pending);
    }
  }

  Future<bool> _referencesExist(Database db, Map<String, dynamic> row) async {
    Future<bool> exists(String table, Object? id) async {
      if (id == null || id.toString().isEmpty) return true;
      final r = await db.query(table,
          columns: ['id'], where: 'id = ?', whereArgs: [id], limit: 1);
      return r.isNotEmpty;
    }

    if (row['product_id'] == null) return false;
    return await exists('products', row['product_id']) &&
        await exists('locations', row['from_location_id']) &&
        await exists('locations', row['to_location_id']) &&
        await _ensureUser(db, row['user_id']);
  }

  Future<bool> _ensureUser(Database db, Object? userId) async {
    if (userId == null) return false;
    final local = await db.query('users',
        columns: ['id'], where: 'id = ?', whereArgs: [userId], limit: 1);
    return local.isNotEmpty;
  }

  Future<Set<String>> _columnsOf(Database db, String table) async {
    final cached = _tableColumns[table];
    if (cached != null) return cached;
    final info = await db.rawQuery('PRAGMA table_info($table)');
    final columns = info.map((c) => c['name'].toString()).toSet();
    _tableColumns[table] = columns;
    return columns;
  }

  static const Map<String, String> _camelToSnake = {
    'defaultLocationId': 'default_location_id',
    'isWarehouse': 'is_warehouse',
    'imageUrl': 'image_url',
    'minStockThreshold': 'min_stock_threshold',
    'createdAt': 'created_at',
    'updatedAt': 'updated_at',
    'syncStatus': 'sync_status',
    'productId': 'product_id',
    'movementType': 'movement_type',
    'fromLocationId': 'from_location_id',
    'toLocationId': 'to_location_id',
    'userId': 'user_id',
  };

  Future<Map<String, dynamic>> _normalizeForSqlite(
    Database db,
    String table,
    Map<String, dynamic> data,
  ) async {
    final columns = await _columnsOf(db, table);
    final row = <String, dynamic>{};

    for (final entry in data.entries) {
      final key = _camelToSnake[entry.key] ?? entry.key;
      if (!columns.contains(key) || row.containsKey(key)) continue;

      var value = entry.value;
      if (value is Timestamp) value = value.toDate().toIso8601String();
      if (value is bool) value = value ? 1 : 0;
      row[key] = value;
    }

    if (table == 'users' && row['role'] is String) {
      final role = (row['role'] as String).toLowerCase();
      row['role'] = role == 'manager' ? 'Manager' : 'Staff';
    }
    return row;
  }

  Future<int> _uploadPendingChanges() async {
    final db = await _dbHelper.database;
    final queue = await db.query('pending_changes', orderBy: 'created_at ASC');
    if (queue.isEmpty) return 0;

    // Keep only the newest change per record; older ones are superseded.
    final newest = <String, Map<String, dynamic>>{};
    final superseded = <String>[];
    for (final change in queue) {
      final key = '${change['table_name']}|${change['record_id']}';
      final previous = newest[key];
      if (previous != null) superseded.add(previous['id'].toString());
      newest[key] = change;
    }

    int syncedCount = 0;
    int conflictCount = 0;

    for (final change in newest.values) {
      final id = change['id'].toString();
      final tableName = change['table_name'].toString();
      final recordId = change['record_id'].toString();

      Map<String, dynamic> payload;
      try {
        payload = Map<String, dynamic>.from(
            jsonDecode(change['payload'].toString()) as Map);
      } catch (e) {
        await db.delete('pending_changes', where: 'id = ?', whereArgs: [id]);
        continue;
      }

      try {
        bool hadConflict = false;
        if (tableName == 'stock_movements') {
          hadConflict = await _uploadStockMovement(db, recordId, payload);
        } else if (tableName == 'products') {
          hadConflict = await _uploadProduct(db, recordId, payload);
        } else {
          await _firestore
              .collection(tableName)
              .doc(recordId)
              .set(payload, SetOptions(merge: true));
        }

        if (hadConflict) conflictCount++;

        // Remove this entry and every older entry for the same record,
        // but not changes queued while the upload was running.
        await db.delete(
          'pending_changes',
          where: 'table_name = ? AND record_id = ? AND created_at <= ?',
          whereArgs: [tableName, recordId, change['created_at']],
        );
        syncedCount++;
      } catch (e) {
        debugPrint('Sync error on table $tableName (record $recordId): $e');
        await db.rawUpdate(
          'UPDATE pending_changes SET retry_count = retry_count + 1 WHERE id = ?',
          [id],
        );
      }
    }

    if (syncedCount > 0) {
      if (conflictCount > 0) {
        await NotificationService.showNotification(
          id: 101,
          title: 'Sync Completed with Conflicts',
          body:
              '$syncedCount changes synced. $conflictCount items flagged for manager review.',
        );
      } else {
        await NotificationService.showNotification(
          id: 100,
          title: 'Sync Complete',
          body: 'All $syncedCount pending changes uploaded to Firestore.',
        );
      }
    }

    debugPrint('Sync: $syncedCount uploaded, ${superseded.length} superseded, $conflictCount conflicts');
    return syncedCount;
  }

  static DateTime? parseTimestamp(dynamic value) {
    if (value is Timestamp) return value.toDate();
    if (value is DateTime) return value;
    if (value is String) return DateTime.tryParse(value);
    return null;
  }

  /// Last-writer-wins on `updated_at`. Returns true when the remote copy is
  /// newer, i.e. the local edit lost and was logged for review.
  static bool remoteWins(
      Map<String, dynamic> local, Map<String, dynamic> remote) {
    final remoteUpdatedAt =
        parseTimestamp(remote['updated_at'] ?? remote['updatedAt']);
    final localUpdatedAt =
        parseTimestamp(local['updated_at'] ?? local['updatedAt']);
    return remoteUpdatedAt != null &&
        localUpdatedAt != null &&
        remoteUpdatedAt.isAfter(localUpdatedAt);
  }

  Future<bool> _uploadProduct(
    Database db,
    String recordId,
    Map<String, dynamic> payload,
  ) async {
    final docRef = _firestore.collection('products').doc(recordId);
    final remoteDoc = await docRef.get();
    final remoteData = remoteDoc.data();

    if (remoteData != null && remoteWins(payload, remoteData)) {
      await _firestore.collection('sync_conflicts').add({
        'recordType': 'products',
        'recordId': recordId,
        'localPayload': payload,
        'remotePayload': remoteData,
        'reason':
            'Another user edited the same product after this device queued its change',
        'status': 'PENDING_MANAGER_REVIEW',
        'createdAt': DateTime.now().toIso8601String(),
      });

      // The newer remote version replaces the local edit.
      final row = await _normalizeForSqlite(db, 'products', remoteData);
      row['id'] = recordId;
      row['sync_status'] = 'SYNCED';
      await db.update('products', row, where: 'id = ?', whereArgs: [recordId]);
      return true;
    }

    payload['sync_status'] = 'SYNCED';
    await docRef.set(payload, SetOptions(merge: true));
    await db.update('products', {'sync_status': 'SYNCED'},
        where: 'id = ?', whereArgs: [recordId]);
    return false;
  }

  /// Stock in the cloud ledger at [locationId] for [productId], ignoring the
  /// movement being uploaded.
  static int cloudStockAt(
    Iterable<Map<String, dynamic>> movements,
    String locationId, {
    String? excludeId,
  }) {
    int stock = 0;
    for (final m in movements) {
      if (excludeId != null && m['id'] == excludeId) continue;
      final qty = (m['quantity'] as num? ?? 0).toInt();
      if (m['to_location_id'] == locationId) stock += qty;
      if (m['from_location_id'] == locationId) stock -= qty;
    }
    return stock;
  }

  Future<bool> _uploadStockMovement(
    Database db,
    String recordId,
    Map<String, dynamic> payload,
  ) async {
    bool isConflict = false;
    final fromLoc = payload['from_location_id']?.toString();

    if (fromLoc != null && fromLoc.isNotEmpty) {
      final prodId = payload['product_id'].toString();
      final qty = (payload['quantity'] as num).toInt();

      // If this read fails the exception propagates and the change stays
      // queued, so an unchecked movement is never marked SYNCED.
      final cloudDocs = await _firestore
          .collection('stock_movements')
          .where('product_id', isEqualTo: prodId)
          .get();

      final cloudStock = cloudStockAt(
        cloudDocs.docs.map((d) => {...d.data(), 'id': d.id}),
        fromLoc,
        excludeId: recordId,
      );

      if (cloudStock - qty < 0) {
        isConflict = true;
        await _firestore.collection('sync_conflicts').add({
          'movementId': recordId,
          'productId': prodId,
          'fromLocationId': fromLoc,
          'requestedQty': qty,
          'availableInCloud': cloudStock,
          'reason': 'Negative stock would be generated in cloud ledger',
          'status': 'PENDING_MANAGER_REVIEW',
          'createdAt': DateTime.now().toIso8601String(),
        });
      }
    }

    payload['sync_status'] = isConflict ? 'CONFLICT' : 'SYNCED';

    await _firestore
        .collection('stock_movements')
        .doc(recordId)
        .set(payload, SetOptions(merge: true));

    await db.update(
      'stock_movements',
      {'sync_status': payload['sync_status']},
      where: 'id = ?',
      whereArgs: [recordId],
    );

    return isConflict;
  }
}
