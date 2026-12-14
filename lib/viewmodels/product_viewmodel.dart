import 'package:flutter/material.dart';
import '../data/models/location_model.dart';
import '../data/models/product_model.dart';
import '../data/repositories/location_repository.dart';
import '../data/repositories/movement_repository.dart';
import '../data/repositories/product_repository.dart';
import '../core/services/sync_service.dart';

enum ProductSort { name, price, stock }

class ProductViewModel extends ChangeNotifier {
  final ProductRepository _repository = ProductRepository();
  final MovementRepository _movementRepo = MovementRepository();
  final LocationRepository _locationRepo = LocationRepository();
  final SyncService _syncService = SyncService();

  List<ProductModel> _products = [];
  List<ProductModel> _filteredProducts = [];
  List<LocationModel> _locations = [];
  Map<String, int> _productStock = {};
  bool _isLoading = false;
  String? _errorMessage;

  String _searchQuery = '';
  String _rawSearchQuery = '';
  bool _onlyLowStock = false;
  String? _categoryFilter;
  String? _locationFilter;
  ProductSort _sortBy = ProductSort.name;
  bool _sortAscending = true;
  bool _isGridView = false;

  ProductModel? _selectedProduct;
  Map<String, int> _selectedStockByLocation = {};
  bool _isLoadingSelectedStock = false;

  List<ProductModel> get filteredProducts => _filteredProducts;
  List<ProductModel> get allProducts => _products;
  List<LocationModel> get locations => _locations;
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;
  String get searchQuery => _rawSearchQuery;
  bool get onlyLowStock => _onlyLowStock;
  String? get categoryFilter => _categoryFilter;
  String? get locationFilter => _locationFilter;
  ProductSort get sortBy => _sortBy;
  bool get sortAscending => _sortAscending;
  bool get isGridView => _isGridView;
  ProductModel? get selectedProduct => _selectedProduct;
  Map<String, int> get selectedStockByLocation => _selectedStockByLocation;
  bool get isLoadingSelectedStock => _isLoadingSelectedStock;

  List<String> get categories {
    final set = _products.map((p) => p.category).toSet().toList()..sort();
    return set;
  }

  /// Stock shown in the list: at the filtered location, or the total.
  int getProductStock(String productId) => _productStock[productId] ?? 0;

  Future<void> loadProducts() async {
    _isLoading = true;
    notifyListeners();

    await _locationRepo.seedDefaultLocations();
    _locations = await _locationRepo.getAllLocations();
    if (_locationFilter != null &&
        !_locations.any((l) => l.id == _locationFilter)) {
      _locationFilter = null;
    }
    _products = await _repository.getAllProducts();
    _productStock =
        await _movementRepo.stockByProduct(locationId: _locationFilter);

    final selected = _selectedProduct;
    if (selected != null) {
      _selectedProduct = _products.where((p) => p.id == selected.id).firstOrNull;
      await _loadSelectedStock();
    }

    _applyFilters();
    _isLoading = false;
    notifyListeners();
  }

  void searchProducts(String query) {
    _rawSearchQuery = query;
    _searchQuery = query.trim().toLowerCase();
    _applyFilters();
  }

  void setLowStockFilter(bool onlyLowStock) {
    _onlyLowStock = onlyLowStock;
    _applyFilters();
  }

  void setCategoryFilter(String? category) {
    _categoryFilter = category;
    _applyFilters();
  }

  Future<void> setLocationFilter(String? locationId) async {
    _locationFilter = locationId;
    _productStock = await _movementRepo.stockByProduct(locationId: locationId);
    _applyFilters();
  }

  void setSort(ProductSort sort) {
    if (_sortBy == sort) {
      _sortAscending = !_sortAscending;
    } else {
      _sortBy = sort;
      _sortAscending = true;
    }
    _applyFilters();
  }

  void toggleViewMode() {
    _isGridView = !_isGridView;
    notifyListeners();
  }

  void clearFilters() {
    _searchQuery = '';
    _rawSearchQuery = '';
    _onlyLowStock = false;
    _categoryFilter = null;
    setLocationFilter(null);
  }

  Future<void> selectProduct(ProductModel? product) async {
    _selectedProduct = product;
    _selectedStockByLocation = {};
    notifyListeners();
    await _loadSelectedStock();
    notifyListeners();
  }

  Future<void> _loadSelectedStock() async {
    final product = _selectedProduct;
    if (product == null) return;
    _isLoadingSelectedStock = true;
    final stock = await _movementRepo.stockByLocation(product.id);
    if (_selectedProduct?.id == product.id) {
      _selectedStockByLocation = stock;
    }
    _isLoadingSelectedStock = false;
  }

  void _applyFilters() {
    _filteredProducts = _products.where((p) {
      final matchesSearch = _searchQuery.isEmpty ||
          p.name.toLowerCase().contains(_searchQuery) ||
          (p.brand?.toLowerCase().contains(_searchQuery) ?? false) ||
          p.barcode.contains(_searchQuery) ||
          p.category.toLowerCase().contains(_searchQuery);
      if (!matchesSearch) return false;

      if (_categoryFilter != null && p.category != _categoryFilter) {
        return false;
      }

      final stock = getProductStock(p.id);
      if (_locationFilter != null && stock <= 0) return false;
      if (_onlyLowStock && stock >= p.minStockThreshold) return false;
      return true;
    }).toList();

    int compare(ProductModel a, ProductModel b) {
      switch (_sortBy) {
        case ProductSort.name:
          return a.name.toLowerCase().compareTo(b.name.toLowerCase());
        case ProductSort.price:
          return a.price.compareTo(b.price);
        case ProductSort.stock:
          return getProductStock(a.id).compareTo(getProductStock(b.id));
      }
    }

    _filteredProducts.sort((a, b) => _sortAscending ? compare(a, b) : compare(b, a));
    notifyListeners();
  }

  /// Finds the product whose name best matches a spoken phrase.
  ProductModel? findProductByName(String phrase) {
    final words = phrase
        .toLowerCase()
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .toList();
    if (words.isEmpty) return null;

    ProductModel? best;
    int bestScore = 0;
    for (final p in _products) {
      final haystack = '${p.name} ${p.brand ?? ''}'.toLowerCase();
      final score = words.where(haystack.contains).length;
      if (score > bestScore) {
        best = p;
        bestScore = score;
      }
    }
    return best;
  }

  /// Finds a location mentioned in a spoken phrase ("warehouse", "store",
  /// or a location's own name).
  LocationModel? findLocationInPhrase(String phrase) {
    final lower = phrase.toLowerCase();
    for (final loc in _locations) {
      if (lower.contains(loc.name.toLowerCase())) return loc;
    }
    if (lower.contains('warehouse')) {
      return _locations.where((l) => l.isWarehouse).firstOrNull;
    }
    if (lower.contains('store') || lower.contains('shop')) {
      return _locations.where((l) => !l.isWarehouse).firstOrNull;
    }
    return null;
  }

  Future<int> stockAt(String productId, String locationId) =>
      _movementRepo.calculateStock(productId, locationId);

  Future<int> totalStock(String productId) async {
    final all = await _movementRepo.stockByProduct();
    return all[productId] ?? 0;
  }

  Future<Map<String, String>?> lookupBarcode(String barcode) =>
      _repository.lookupBarcodeAPI(barcode);

  Future<bool> addProduct(ProductModel product) =>
      _save(() => _repository.saveProduct(product));

  Future<bool> updateProduct(ProductModel product) =>
      _save(() => _repository.updateProduct(product));

  Future<bool> updateThreshold(String productId, int threshold) =>
      _save(() => _repository.updateThreshold(productId, threshold));

  Future<bool> _save(Future<void> Function() write) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      await write();
    } catch (e) {
      _errorMessage = e.toString().replaceFirst('Exception: ', '');
      _isLoading = false;
      notifyListeners();
      return false;
    }

    _syncService.syncPendingChanges();
    await loadProducts();
    return true;
  }
}
