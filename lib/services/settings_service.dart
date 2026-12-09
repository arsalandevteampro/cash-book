import 'package:flutter/foundation.dart';
import 'database_service.dart';
import 'package:intl/intl.dart';
import '../utils/follow_up_launcher.dart';

class SettingsService with ChangeNotifier {
  String _currencySymbol = 'Rs';
  String _theme = 'system';
  String _defaultTransactionType = 'expense';
  bool _isLoading = false;
  String? _error;
  List<String> _customCategories = [];
  List<String> _customPaymentMethods = [];
  List<Map<String, String>> _customCurrencies = [];
  int _lastBackupTimestamp = 0;
  String _backupFrequency = 'Never';
  String? _reminderTemplateToReceive;
  String? _reminderTemplateToPay;

  String get currencySymbol => _currencySymbol;
  String get theme => _theme;
  String get defaultTransactionType => _defaultTransactionType;
  bool get isLoading => _isLoading;
  String? get error => _error;
  List<String> get customCategories => _customCategories;
  List<String> get customPaymentMethods => _customPaymentMethods;
  List<Map<String, String>> get customCurrencies => _customCurrencies;
  int get lastBackupTimestamp => _lastBackupTimestamp;
  String get backupFrequency => _backupFrequency;
  String get reminderTemplateToReceive =>
      _reminderTemplateToReceive ?? FollowUpLauncher.defaultToReceiveTemplate;
  String get reminderTemplateToPay =>
      _reminderTemplateToPay ?? FollowUpLauncher.defaultToPayTemplate;
  bool get hasCustomReminderTemplate =>
      _reminderTemplateToReceive != null || _reminderTemplateToPay != null;

  // Initialize with Hive database
  Future<void> initialize() async {
    _setLoading(true);
    try {
      // Load settings from Hive
      _currencySymbol = DatabaseService.getSetting<String>('currency') ?? 'Rs';
      _theme = DatabaseService.getSetting<String>('theme') ?? 'system';
      _defaultTransactionType = DatabaseService.getSetting<String>('defaultTransactionType') ?? 'expense';
      _customCategories = DatabaseService.getCustomCategories();
      _customPaymentMethods = DatabaseService.getCustomPaymentMethods();
      _customCurrencies = DatabaseService.getCustomCurrencies();
      _lastBackupTimestamp = DatabaseService.getSetting<int>('lastBackupTimestamp') ?? 0;
      _backupFrequency = DatabaseService.getSetting<String>('backupFrequency') ?? 'Never';
      _reminderTemplateToReceive = DatabaseService.getSetting<String>('reminderTemplateToReceive');
      _reminderTemplateToPay = DatabaseService.getSetting<String>('reminderTemplateToPay');

      _setError(null);
      if (kDebugMode) {
        print('✅ Loaded settings from Hive');
      }
    } catch (e) {
      _setError('Failed to initialize settings: $e');
      if (kDebugMode) {
        print('Error initializing settings: $e');
      }
    } finally {
      _setLoading(false);
    }
  }

  Future<void> setCurrency(String newSymbol) async {
    try {
      // Save to Hive database
      await DatabaseService.updateSetting('currency', newSymbol);

      // Update local state
      _currencySymbol = newSymbol;
      _setError(null);
      notifyListeners();

      if (kDebugMode) {
        print('✅ Currency updated: $newSymbol');
      }
    } catch (e) {
      _setError('Failed to update currency: $e');
      if (kDebugMode) {
        print('Error updating currency: $e');
      }
    }
  }

  Future<void> setTheme(String newTheme) async {
    try {
      // Save to Hive database
      await DatabaseService.updateSetting('theme', newTheme);

      // Update local state
      _theme = newTheme;
      _setError(null);
      notifyListeners();

      if (kDebugMode) {
        print('✅ Theme updated: $newTheme');
      }
    } catch (e) {
      _setError('Failed to update theme: $e');
      if (kDebugMode) {
        print('Error updating theme: $e');
      }
    }
  }

  Future<void> setDefaultTransactionType(String newType) async {
    try {
      await DatabaseService.updateSetting('defaultTransactionType', newType);
      _defaultTransactionType = newType;
      _setError(null);
      notifyListeners();

      if (kDebugMode) {
        print('✅ Default transaction type updated: $newType');
      }
    } catch (e) {
      _setError('Failed to update default transaction type: $e');
      if (kDebugMode) {
        print('Error updating default transaction type: $e');
      }
    }
  }

  Future<void> setLastBackupTimestamp(int timestamp) async {
    try {
      await DatabaseService.updateSetting('lastBackupTimestamp', timestamp);
      _lastBackupTimestamp = timestamp;
      _setError(null);
      notifyListeners();
      if (kDebugMode) {
        print('✅ Last backup timestamp updated: $timestamp');
      }
    } catch (e) {
      _setError('Failed to update backup timestamp: $e');
      if (kDebugMode) {
        print('Error updating backup timestamp: $e');
      }
    }
  }

  Future<void> setBackupFrequency(String frequency) async {
    try {
      await DatabaseService.updateSetting('backupFrequency', frequency);
      _backupFrequency = frequency;
      _setError(null);
      notifyListeners();
      if (kDebugMode) {
        print('✅ Backup frequency updated: $frequency');
      }
    } catch (e) {
      _setError('Failed to update backup frequency: $e');
      if (kDebugMode) {
        print('Error updating backup frequency: $e');
      }
    }
  }

  // Get all settings
  Map<String, dynamic> getAllSettings() {
    return DatabaseService.getAllSettings();
  }

  // Update multiple settings at once
  Future<void> updateSettings(Map<String, dynamic> settings) async {
    try {
      for (final entry in settings.entries) {
        await DatabaseService.updateSetting(entry.key, entry.value);
      }

      // Update local state
      if (settings.containsKey('currency')) {
        _currencySymbol = settings['currency'] as String;
      }
      if (settings.containsKey('theme')) {
        _theme = settings['theme'] as String;
      }

      _setError(null);
      notifyListeners();

      if (kDebugMode) {
        print('✅ Settings updated: $settings');
      }
    } catch (e) {
      _setError('Failed to update settings: $e');
      if (kDebugMode) {
        print('Error updating settings: $e');
      }
    }
  }

  // Methods to add custom items
  Future<void> addCustomCategory(String category) async {
    await DatabaseService.addCustomCategory(category);
    _customCategories = DatabaseService.getCustomCategories();
    notifyListeners();
  }

  Future<void> updateCustomCategory(String oldCategory, String newCategory) async {
    await DatabaseService.updateCustomCategory(oldCategory, newCategory);
    _customCategories = DatabaseService.getCustomCategories();
    notifyListeners();
  }

  Future<void> deleteCustomCategory(String category) async {
    await DatabaseService.deleteCustomCategory(category);
    _customCategories = DatabaseService.getCustomCategories();
    notifyListeners();
  }

  Future<void> addCustomPaymentMethod(String paymentMethod) async {
    await DatabaseService.addCustomPaymentMethod(paymentMethod);
    _customPaymentMethods = DatabaseService.getCustomPaymentMethods();
    notifyListeners();
  }

  Future<void> updateCustomPaymentMethod(String oldMethod, String newMethod) async {
    await DatabaseService.updateCustomPaymentMethod(oldMethod, newMethod);
    _customPaymentMethods = DatabaseService.getCustomPaymentMethods();
    notifyListeners();
  }

  Future<void> deleteCustomPaymentMethod(String paymentMethod) async {
    await DatabaseService.deleteCustomPaymentMethod(paymentMethod);
    _customPaymentMethods = DatabaseService.getCustomPaymentMethods();
    notifyListeners();
  }

  Future<void> addCustomCurrency(String name, String symbol) async {
    await DatabaseService.addCustomCurrency({'name': name, 'symbol': symbol});
    _customCurrencies = DatabaseService.getCustomCurrencies();
    notifyListeners();
  }

  // Reset to default settings
  Future<void> resetToDefaults() async {
    try {
      await updateSettings({
        'currency': 'Rs',
        'theme': 'system',
        'customCategories': [],
        'customPaymentMethods': [],
      });

      // Update local state
      _currencySymbol = 'Rs';
      _theme = 'system';
      _customCategories = [];
      _customPaymentMethods = [];
      _setError(null);
      notifyListeners();

      if (kDebugMode) {
        print('✅ Settings reset to defaults');
      }
    } catch (e) {
      _setError('Failed to reset settings: $e');
      if (kDebugMode) {
        print('Error resetting settings: $e');
      }
    }
  }

  void _setLoading(bool loading) {
    _isLoading = loading;
    notifyListeners();
  }

  void _setError(String? error) {
    _error = error;
    notifyListeners();
  }

  void clearError() {
    _setError(null);
  }

  Future<void> setReminderTemplateToReceive(String? template) async {
    try {
      final clean = template?.trim();
      if (clean == null || clean.isEmpty || clean == FollowUpLauncher.defaultToReceiveTemplate) {
        await DatabaseService.updateSetting('reminderTemplateToReceive', null);
        _reminderTemplateToReceive = null;
      } else {
        await DatabaseService.updateSetting('reminderTemplateToReceive', clean);
        _reminderTemplateToReceive = clean;
      }
      notifyListeners();
    } catch (e) {
      _setError('Failed to update reminder template: $e');
    }
  }

  Future<void> setReminderTemplateToPay(String? template) async {
    try {
      final clean = template?.trim();
      if (clean == null || clean.isEmpty || clean == FollowUpLauncher.defaultToPayTemplate) {
        await DatabaseService.updateSetting('reminderTemplateToPay', null);
        _reminderTemplateToPay = null;
      } else {
        await DatabaseService.updateSetting('reminderTemplateToPay', clean);
        _reminderTemplateToPay = clean;
      }
      notifyListeners();
    } catch (e) {
      _setError('Failed to update reminder template: $e');
    }
  }

  Future<void> resetReminderTemplates() async {
    try {
      await DatabaseService.updateSetting('reminderTemplateToReceive', null);
      await DatabaseService.updateSetting('reminderTemplateToPay', null);
      _reminderTemplateToReceive = null;
      _reminderTemplateToPay = null;
      notifyListeners();
    } catch (e) {
      _setError('Failed to reset reminder templates: $e');
    }
  }

  // Refresh settings from database
  Future<void> refresh() async {
    await initialize();
  }

  // Formatting utilities
  static final NumberFormat _numberFormat = NumberFormat('#,##0.00', 'en_US');

  String formatAmount(double amount) {
    return _numberFormat.format(amount);
  }

  String formatCurrency(double amount) {
    return '$_currencySymbol ${formatAmount(amount)}';
  }
}
