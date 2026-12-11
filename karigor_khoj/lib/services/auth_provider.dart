import 'dart:io';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/user_model.dart';
import 'api_service.dart';
import 'language_provider.dart';

class AuthProvider extends ChangeNotifier {
  static const _storage = FlutterSecureStorage();
  static const _keyAccess = 'kk_access_token';
  static const _keyRefresh = 'kk_refresh_token';
  static const _keyDeviceId = 'kk_device_id';

  UserModel? _currentUser;
  bool _isLoading = false;
  String? _error;
  String? _pendingEmail;
  LanguageProvider? _languageProvider;
  bool _hasInitialized = false;

  UserModel? get currentUser => _currentUser;
  bool get isLoading => _isLoading;
  String? get error => _error;
  String? get pendingEmail => _pendingEmail;
  bool get isLoggedIn => _currentUser != null;

  AuthProvider() {
    ApiService.onTokensRefreshed = (access, refresh) async {
      await _storage.write(key: _keyAccess, value: access);
      await _storage.write(key: _keyRefresh, value: refresh);
      if (_currentUser != null) {
        _currentUser = _currentUser!.copyWith(token: access, refreshToken: refresh);
      }
    };
    ApiService.onSessionExpired = () {
      logout(notifyBackend: false);
    };
  }

  void attachLanguageProvider(LanguageProvider lang) {
    _languageProvider = lang;
    lang.setBackendSyncCallback((code) async {
      if (_currentUser == null) return;
      final updated = await ApiService.updateMe(preferredLanguage: code);
      _currentUser = _currentUser!.copyWith(preferredLanguage: updated.preferredLanguage);
    });
    if (_currentUser != null) {
      lang.onUserChanged(
        _currentUser!.id,
        backendLanguage: _currentUser!.preferredLanguage,
      );
    }
  }

  String get _platformName {
    if (kIsWeb) return 'web';
    try {
      if (Platform.isAndroid) return 'android';
      if (Platform.isIOS) return 'ios';
    } catch (_) {}
    return 'other';
  }

  Future<String> getOrCreateDeviceId() async {
    var deviceId = await _storage.read(key: _keyDeviceId);
    if (deviceId != null && deviceId.isNotEmpty) return deviceId;

    final prefs = await SharedPreferences.getInstance();
    deviceId = prefs.getString(_keyDeviceId);
    if (deviceId == null || deviceId.isEmpty) {
      final rand = Random.secure().nextInt(999999).toString().padLeft(6, '0');
      deviceId = 'kk_${_platformName}_${DateTime.now().millisecondsSinceEpoch}_$rand';
      await prefs.setString(_keyDeviceId, deviceId);
    }
    await _storage.write(key: _keyDeviceId, value: deviceId);
    return deviceId;
  }

  Future<void> _persistSession(AuthSessionResult session) async {
    _currentUser = session.user;
    ApiService.setTokens(access: session.accessToken, refresh: session.refreshToken);
    await _storage.write(key: _keyAccess, value: session.accessToken);
    await _storage.write(key: _keyRefresh, value: session.refreshToken);

    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('user_id', session.user.id);
    await prefs.setString('user_name', session.user.name);
    await prefs.setString('user_email', session.user.email ?? '');
    await prefs.setString('user_role', session.user.role);

    await _languageProvider?.onUserChanged(
      session.user.id,
      backendLanguage: session.user.preferredLanguage,
    );
  }

  /// Restores user session securely on app restart by validating with /api/auth/me.
  Future<void> loadSavedUser({bool force = false}) async {
    if (_hasInitialized && !force) return;
    _hasInitialized = true;

    String? access;
    String? refresh;
    try {
      access = await _storage.read(key: _keyAccess);
      refresh = await _storage.read(key: _keyRefresh);
    } catch (_) {
      return;
    }

    if (access == null || access.isEmpty) return;

    ApiService.setTokens(access: access, refresh: refresh);
    try {
      final user = await ApiService.getMe();
      _currentUser = user;
      await _languageProvider?.onUserChanged(
        user.id,
        backendLanguage: user.preferredLanguage,
      );
      notifyListeners();
    } catch (_) {
      // Session invalid or expired
      await logout(notifyBackend: false);
    }
  }

  Future<bool> register({
    required String name,
    required String email,
    required String password,
    required String confirmPassword,
    required String role,
  }) async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final deviceId = await getOrCreateDeviceId();
      final res = await ApiService.register(
        name: name,
        email: email,
        password: password,
        confirmPassword: confirmPassword,
        role: role,
        deviceId: deviceId,
        platform: _platformName,
        preferredLanguage: _languageProvider?.currentLanguage ?? 'en',
      );
      if (res['requires_verification'] == false) {
        final responseUser = res['user'];
        final access = res['access']?.toString() ?? res['token']?.toString() ?? '';
        final refresh = res['refresh']?.toString() ?? '';
        if (responseUser is! Map<String, dynamic> ||
            access.isEmpty ||
            refresh.isEmpty) {
          throw const FormatException(
            'Registration response did not contain a complete session.',
          );
        }
        final user = UserModel.fromJson(
          responseUser,
          token: access,
          refreshToken: refresh,
        );
        await _persistSession(
          AuthSessionResult(
            user: user,
            accessToken: access,
            refreshToken: refresh,
          ),
        );
        _pendingEmail = null;
      } else {
        _pendingEmail =
            res['email']?.toString() ?? email.trim().toLowerCase();
      }
      _isLoading = false;
      notifyListeners();
      return true;
    } catch (e) {
      _error = e.toString().replaceAll('Exception: ', '');
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  Future<bool> verifyEmail({required String email, required String otp}) async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final deviceId = await getOrCreateDeviceId();
      final session = await ApiService.verifyEmail(
        email: email,
        otp: otp,
        deviceId: deviceId,
        platform: _platformName,
      );
      await _persistSession(session);
      _pendingEmail = null;
      _isLoading = false;
      notifyListeners();
      return true;
    } catch (e) {
      _error = e.toString().replaceAll('Exception: ', '');
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  Future<bool> resendOtp({required String email, required String purpose}) async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      await ApiService.resendOtp(email: email, purpose: purpose);
      _isLoading = false;
      notifyListeners();
      return true;
    } catch (e) {
      _error = e.toString().replaceAll('Exception: ', '');
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  Future<LoginOutcome?> login(String identifier, String password, {String? role}) async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final deviceId = await getOrCreateDeviceId();
      final outcome = await ApiService.login(
        identifier: identifier,
        password: password,
        role: role,
        deviceId: deviceId,
        platform: _platformName,
      );

      if (outcome.status == LoginStatus.authenticated && outcome.session != null) {
        await _persistSession(outcome.session!);
      } else {
        _pendingEmail = outcome.email ?? identifier.trim();
      }

      _isLoading = false;
      notifyListeners();
      return outcome;
    } catch (e) {
      _error = e.toString().replaceAll('Exception: ', '');
      _isLoading = false;
      notifyListeners();
      return null;
    }
  }

  Future<bool> verifyDevice({required String email, required String otp}) async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final deviceId = await getOrCreateDeviceId();
      final session = await ApiService.verifyDevice(
        email: email,
        otp: otp,
        deviceId: deviceId,
        platform: _platformName,
      );
      await _persistSession(session);
      _pendingEmail = null;
      _isLoading = false;
      notifyListeners();
      return true;
    } catch (e) {
      _error = e.toString().replaceAll('Exception: ', '');
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  Future<void> refreshUser() async {
    try {
      final user = await ApiService.getMe();
      _currentUser = user;
      notifyListeners();
    } catch (_) {}
  }

  Future<bool> switchRole(String role) async {
    _isLoading = true;
    _error = null;
    notifyListeners();
    try {
      final session = await ApiService.switchRole(role);
      await _persistSession(session);
      _isLoading = false;
      notifyListeners();
      return true;
    } catch (e) {
      _error = e.toString().replaceAll('Exception: ', '');
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  Future<void> logout({bool notifyBackend = true}) async {
    final refresh = _currentUser?.refreshToken ?? await _storage.read(key: _keyRefresh);
    if (notifyBackend && refresh != null && refresh.isNotEmpty) {
      await ApiService.logout(refresh);
    }

    _currentUser = null;
    ApiService.clearTokens();
    try {
      await _storage.delete(key: _keyAccess);
      await _storage.delete(key: _keyRefresh);
    } catch (_) {}

    final prefs = await SharedPreferences.getInstance();
    // Preserve language preferences and device_id! Only clear session metadata.
    await prefs.remove('user_id');
    await prefs.remove('user_name');
    await prefs.remove('user_email');
    await prefs.remove('user_role');

    await _languageProvider?.onUserChanged(null);
    notifyListeners();
  }
}
