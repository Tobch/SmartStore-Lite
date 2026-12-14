import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../data/models/location_model.dart';
import '../data/repositories/location_repository.dart';
import '../core/services/sync_service.dart';

class SettingsViewModel extends ChangeNotifier {
  static const supportedLanguages = {'en': 'English', 'ar': 'العربية'};

  final LocationRepository _locationRepo = LocationRepository();

  bool _isDarkMode = false;
  int _globalLowStockThreshold = 5;
  String _languageCode = 'en';
  List<LocationModel> _locations = [];
  String? _errorMessage;

  bool get isDarkMode => _isDarkMode;

  /// Default low-stock threshold filled in for new products.
  int get globalLowStockThreshold => _globalLowStockThreshold;
  String get languageCode => _languageCode;
  Locale get locale => Locale(_languageCode);
  bool get isRtl => _languageCode == 'ar';
  List<LocationModel> get locations => _locations;
  String? get errorMessage => _errorMessage;

  Future<void> loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    _isDarkMode = prefs.getBool('is_dark_mode') ?? false;
    _globalLowStockThreshold = prefs.getInt('low_stock_threshold') ?? 5;
    _languageCode = prefs.getString('language_code') ?? 'en';
    notifyListeners();
  }

  Future<void> toggleTheme(bool value) async {
    _isDarkMode = value;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('is_dark_mode', value);
  }

  Future<bool> updateThreshold(int value) async {
    if (value < 0) {
      _errorMessage = 'Threshold must be zero or more.';
      notifyListeners();
      return false;
    }
    _globalLowStockThreshold = value;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('low_stock_threshold', value);
    return true;
  }

  Future<void> setLanguage(String code) async {
    if (!supportedLanguages.containsKey(code)) return;
    _languageCode = code;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('language_code', code);
  }

  Future<void> loadLocations() async {
    await _locationRepo.seedDefaultLocations();
    _locations = await _locationRepo.getAllLocations();
    notifyListeners();
  }

  Future<bool> saveLocation({
    LocationModel? existing,
    required String name,
    required String code,
    required bool isWarehouse,
  }) async {
    _errorMessage = null;
    final trimmedName = name.trim();
    final trimmedCode = code.trim().toUpperCase();
    if (trimmedName.isEmpty || trimmedCode.isEmpty) {
      _errorMessage = 'Name and code are required.';
      notifyListeners();
      return false;
    }

    try {
      if (existing == null) {
        await _locationRepo.addLocation(LocationModel(
            name: trimmedName, code: trimmedCode, isWarehouse: isWarehouse));
      } else {
        await _locationRepo.updateLocation(existing.copyWith(
            name: trimmedName, code: trimmedCode, isWarehouse: isWarehouse));
      }
    } catch (e) {
      _errorMessage = e.toString();
      notifyListeners();
      return false;
    }

    SyncService().syncPendingChanges();
    await loadLocations();
    return true;
  }
}
