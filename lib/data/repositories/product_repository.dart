import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:sqflite_sqlcipher/sqflite.dart';
import 'package:uuid/uuid.dart';
import '../../core/database/db_helper.dart';
import '../../core/network/api_client.dart';
import '../../core/network/app_exceptions.dart';
import '../models/product_model.dart';

class DuplicateBarcodeException implements Exception {
  final String barcode;
  DuplicateBarcodeException(this.barcode);

  @override
  String toString() => 'A product with barcode $barcode already exists.';
}

class ProductRepository {
  final ApiClient _apiClient;
  final DBHelper _dbHelper = DBHelper.instance;

  ProductRepository({ApiClient? apiClient})
      : _apiClient = apiClient ?? ApiClient();

  /// Turns an Open Food Facts response into the fields the edit form needs.
  /// Returns null when the response has no product.
  static Map<String, String>? parseOpenFoodFacts(dynamic json) {
    if (json is! Map || json['status'] != 1 || json['product'] is! Map) {
      return null;
    }
    final product = json['product'] as Map;
    final categories = (product['categories'] as String?) ?? '';
    final firstCategory = categories.split(',').first.trim();

    return {
      'name': (product['product_name'] as String?)?.trim() ?? '',
      'brand': (product['brands'] as String?)?.split(',').first.trim() ?? '',
      'category': firstCategory.isEmpty ? 'Uncategorized' : firstCategory,
      'imageUrl': (product['image_url'] as String?) ?? '',
    };
  }

  /// Looks the barcode up in Open Food Facts and caches the response.
  /// When the request fails, a cached response is used if there is one;
  /// otherwise the mapped [AppException] is thrown.
  Future<Map<String, String>?> lookupBarcodeAPI(String barcode) async {
    try {
      final response = await _apiClient.client.get('product/$barcode.json');
      final parsed = parseOpenFoodFacts(response.data);
      if (parsed != null) {
        await _cacheResponse(barcode, response.data);
      }
      return parsed;
    } on DioException catch (e) {
      final cached = await getCachedLookup(barcode);
      if (cached != null) return cached;

      final error = e.error;
      if (error is AppException) throw error;
      throw const UnknownApiException();
    }
  }

  Future<Map<String, String>?> getCachedLookup(String barcode) async {
    final db = await _dbHelper.database;
    final cached = await db
        .query('api_cache', where: 'barcode = ?', whereArgs: [barcode]);
    if (cached.isEmpty) return null;
    return parseOpenFoodFacts(jsonDecode(cached.first['json_data'] as String));
  }

  Future<void> _cacheResponse(String barcode, dynamic data) async {
    final db = await _dbHelper.database;
    await db.insert(
      'api_cache',
      {
        'barcode': barcode,
        'json_data': jsonEncode(data),
        'cached_at': DateTime.now().toIso8601String(),
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> saveProduct(ProductModel product) async {
    final db = await _dbHelper.database;
    await db.transaction((txn) async {
      final existing = await txn.query('products',
          columns: ['id'], where: 'barcode = ?', whereArgs: [product.barcode]);
      if (existing.isNotEmpty) {
        throw DuplicateBarcodeException(product.barcode);
      }

      final row = {...product.toMap(), 'sync_status': 'PENDING'};
      await txn.insert('products', row);
      await _queue(txn, product.id, 'CREATE', row);
    });
  }

  Future<void> updateProduct(ProductModel product) async {
    final db = await _dbHelper.database;
    await db.transaction((txn) async {
      final clash = await txn.query('products',
          columns: ['id'],
          where: 'barcode = ? AND id != ?',
          whereArgs: [product.barcode, product.id]);
      if (clash.isNotEmpty) {
        throw DuplicateBarcodeException(product.barcode);
      }

      final row = {...product.toMap(), 'sync_status': 'PENDING'};
      await txn.update('products', row,
          where: 'id = ?', whereArgs: [product.id]);
      await _queue(txn, product.id, 'UPDATE', row);
    });
  }

  Future<void> updateThreshold(String productId, int threshold) async {
    final db = await _dbHelper.database;
    await db.transaction((txn) async {
      final rows = await txn
          .query('products', where: 'id = ?', whereArgs: [productId]);
      if (rows.isEmpty) return;

      final row = {
        ...rows.first,
        'min_stock_threshold': threshold,
        'updated_at': DateTime.now().toIso8601String(),
        'sync_status': 'PENDING',
      };
      await txn.update('products', row,
          where: 'id = ?', whereArgs: [productId]);
      await _queue(txn, productId, 'UPDATE', row);
    });
  }

  Future<void> _queue(Transaction txn, String recordId, String action,
      Map<String, dynamic> payload) async {
    await txn.insert('pending_changes', {
      'id': const Uuid().v4(),
      'table_name': 'products',
      'record_id': recordId,
      'action_type': action,
      'payload': jsonEncode(payload),
      'created_at': DateTime.now().toIso8601String(),
      'retry_count': 0,
    });
  }

  Future<List<ProductModel>> getAllProducts() async {
    final db = await _dbHelper.database;
    final maps = await db.query('products', orderBy: 'name ASC');
    return maps.map((map) => ProductModel.fromMap(map)).toList();
  }

  Future<List<String>> getCategories() async {
    final db = await _dbHelper.database;
    final rows = await db.rawQuery(
        'SELECT DISTINCT category FROM products ORDER BY category ASC');
    return rows.map((r) => r['category'] as String).toList();
  }
}
