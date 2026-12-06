import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'app_translations.dart';

class LanguageProvider extends ChangeNotifier {
  static const String _defaultLanguage = 'en';
  static const String _prefCurrentLang = 'app_language';
  static const String _prefUserPrefix = 'user_language_';

  String _currentLanguage = _defaultLanguage;
  int? _activeUserId;
  bool _isInitialized = false;
  late final Future<void> _initFuture;
  Future<void> Function(String langCode)? _backendSyncCallback;

  String get currentLanguage => _currentLanguage;
  bool get isBengali => _currentLanguage == 'bn';
  bool get isEnglish => _currentLanguage == 'en';
  Locale get currentLocale => Locale(_currentLanguage);
  int? get activeUserId => _activeUserId;
  bool get isInitialized => _isInitialized;

  LanguageProvider() {
    _initFuture = _init();
  }

  void setBackendSyncCallback(Future<void> Function(String langCode)? callback) {
    _backendSyncCallback = callback;
  }

  Future<void> _init() async {
    final prefs = await SharedPreferences.getInstance();
    if (_activeUserId == null) {
      final savedLang = prefs.getString(_prefCurrentLang);
      if (savedLang == 'bn' || savedLang == 'en') {
        _currentLanguage = savedLang!;
      } else {
        _currentLanguage = _defaultLanguage;
        await prefs.setString(_prefCurrentLang, _defaultLanguage);
      }
    }
    _isInitialized = true;
    notifyListeners();
  }

  /// Called whenever user logs in, registers, restores from disk, or logs out.
  /// Restores backend preference first (supporting fresh installs / new devices),
  /// then per-user SharedPreferences, without ever overwriting user_language_<id> on logout.
  Future<void> onUserChanged(int? userId, {String? backendLanguage}) async {
    await _initFuture;
    _activeUserId = userId;
    final prefs = await SharedPreferences.getInstance();

    if (userId != null) {
      final userKey = '$_prefUserPrefix$userId';
      final savedUserLang = prefs.getString(userKey);
      final normalizedBackend = (backendLanguage == 'en' || backendLanguage == 'bn')
          ? backendLanguage
          : null;

      if (normalizedBackend != null) {
        _currentLanguage = normalizedBackend;
        await prefs.setString(userKey, normalizedBackend);
        await prefs.setString(_prefCurrentLang, normalizedBackend);
      } else if (savedUserLang == 'en' || savedUserLang == 'bn') {
        _currentLanguage = savedUserLang!;
        await prefs.setString(_prefCurrentLang, _currentLanguage);
      } else {
        await prefs.setString(userKey, _currentLanguage);
      }
    } else {
      // Guest / logged out: keep previous user's user_language_<id> untouched
      final savedGuestLang = prefs.getString('${_prefUserPrefix}guest') ?? _defaultLanguage;
      _currentLanguage = (savedGuestLang == 'bn' || savedGuestLang == 'en')
          ? savedGuestLang
          : _defaultLanguage;
      await prefs.setString(_prefCurrentLang, _currentLanguage);
    }

    notifyListeners();
  }

  /// Sets language ('en' or 'bn') immediately, stores persistently, and syncs to backend when signed in.
  Future<void> setLanguage(String langCode, {bool syncBackend = true}) async {
    if (langCode != 'en' && langCode != 'bn') return;
    final changed = _currentLanguage != langCode;
    _currentLanguage = langCode;
    if (changed) notifyListeners();

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefCurrentLang, langCode);

    if (_activeUserId != null) {
      await prefs.setString('$_prefUserPrefix$_activeUserId', langCode);
      if (syncBackend && _backendSyncCallback != null) {
        try {
          await _backendSyncCallback!(langCode);
        } catch (_) {}
      }
    } else {
      await prefs.setString('${_prefUserPrefix}guest', langCode);
    }
  }

  /// Toggles between English and Bangla
  Future<void> toggleLanguage() async {
    final nextLang = _currentLanguage == 'en' ? 'bn' : 'en';
    await setLanguage(nextLang);
  }

  /// Shorthand to translate a key
  String t(String key) {
    return AppTranslations.get(key, _currentLanguage);
  }

  /// Shorthand to translate a category name
  String trCategory(String category) {
    return AppTranslations.translateCategory(category, _currentLanguage);
  }

  /// Shorthand to translate a status
  String trStatus(String status) {
    return AppTranslations.translateStatus(status, _currentLanguage);
  }
}
