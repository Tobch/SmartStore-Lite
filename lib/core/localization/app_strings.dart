import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';
import '../../viewmodels/settings_viewmodel.dart';

/// Small string table for the English / Arabic option in Settings.
class AppStrings {
  static const Map<String, Map<String, String>> _values = {
    'en': {
      'dashboard': 'Dashboard',
      'products': 'Products',
      'movements': 'Movements',
      'reports': 'Reports',
      'settings': 'Settings',
      'settings_title': 'Settings & Profile',
      'profile': 'Profile',
      'edit_profile': 'Edit profile',
      'name': 'Name',
      'default_location': 'My location',
      'none': 'None',
      'preferences': 'Preferences',
      'dark_theme': 'Dark theme',
      'language': 'Language',
      'default_threshold': 'Default low-stock threshold',
      'default_threshold_hint': 'Used for new products',
      'product_thresholds': 'Low-stock threshold per product',
      'locations': 'Locations',
      'add_location': 'Add location',
      'edit_location': 'Edit location',
      'location_name': 'Location name',
      'location_code': 'Code',
      'is_warehouse': 'Warehouse',
      'save': 'Save',
      'cancel': 'Cancel',
      'logout': 'Logout',
      'units': 'units',
    },
    'ar': {
      'dashboard': 'لوحة التحكم',
      'products': 'المنتجات',
      'movements': 'الحركات',
      'reports': 'التقارير',
      'settings': 'الإعدادات',
      'settings_title': 'الإعدادات والملف الشخصي',
      'profile': 'الملف الشخصي',
      'edit_profile': 'تعديل الملف الشخصي',
      'name': 'الاسم',
      'default_location': 'موقعي',
      'none': 'لا يوجد',
      'preferences': 'التفضيلات',
      'dark_theme': 'الوضع الداكن',
      'language': 'اللغة',
      'default_threshold': 'حد المخزون المنخفض الافتراضي',
      'default_threshold_hint': 'يُستخدم للمنتجات الجديدة',
      'product_thresholds': 'حد المخزون المنخفض لكل منتج',
      'locations': 'المواقع',
      'add_location': 'إضافة موقع',
      'edit_location': 'تعديل الموقع',
      'location_name': 'اسم الموقع',
      'location_code': 'الرمز',
      'is_warehouse': 'مستودع',
      'save': 'حفظ',
      'cancel': 'إلغاء',
      'logout': 'تسجيل الخروج',
      'units': 'وحدة',
    },
  };

  static String get(String languageCode, String key) =>
      _values[languageCode]?[key] ?? _values['en']![key] ?? key;
}

extension AppStringsContext on BuildContext {
  /// Translated string for [key] in the language chosen in Settings.
  String tr(String key) =>
      AppStrings.get(watch<SettingsViewModel>().languageCode, key);
}
