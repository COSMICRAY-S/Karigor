import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../models/booking_model.dart';
import '../models/chat_model.dart';
import '../models/provider_model.dart';
import '../models/service_request_model.dart';
import '../models/user_model.dart';

class PagedResult<T> {
  final int count;
  final bool hasNext;
  final bool hasPrevious;
  final List<T> results;

  PagedResult({
    required this.count,
    required this.hasNext,
    required this.hasPrevious,
    required this.results,
  });
}

enum LoginStatus {
  authenticated,
  requiresEmailVerification,
  requiresDeviceVerification,
}

class AuthSessionResult {
  final UserModel user;
  final String accessToken;
  final String refreshToken;

  AuthSessionResult({
    required this.user,
    required this.accessToken,
    required this.refreshToken,
  });
}

class LoginOutcome {
  final LoginStatus status;
  final AuthSessionResult? session;
  final String? email;
  final String? message;

  LoginOutcome({
    required this.status,
    this.session,
    this.email,
    this.message,
  });
}

class ApiService {
  static const String _envBaseUrl = String.fromEnvironment('API_BASE_URL');
  static const String _envWsBaseUrl = String.fromEnvironment('WS_BASE_URL');

  @visibleForTesting
  static String? baseUrlOverride;

  static String _stripTrailingSlash(String url) {
    var trimmed = url.trim();
    while (trimmed.endsWith('/')) {
      trimmed = trimmed.substring(0, trimmed.length - 1);
    }
    return trimmed;
  }

  static bool get isReleaseBaseUrlConfigured =>
      !kReleaseMode || _envBaseUrl.trim().isNotEmpty;

  static String get baseUrl {
    if (baseUrlOverride != null && baseUrlOverride!.isNotEmpty) {
      return _stripTrailingSlash(baseUrlOverride!);
    }
    if (_envBaseUrl.trim().isNotEmpty) {
      return _stripTrailingSlash(_envBaseUrl);
    }
    if (kReleaseMode) {
      throw StateError(
        'API_BASE_URL must be configured for release builds (--dart-define=API_BASE_URL=https://api.yourdomain.com/api).',
      );
    }
    if (kIsWeb) {
      return 'http://localhost:8000/api';
    }
    try {
      if (Platform.isAndroid) {
        return 'http://10.0.2.2:8000/api';
      }
    } catch (_) {}
    return 'http://localhost:8000/api';
  }

  static const Duration _defaultTimeout = Duration(seconds: 20);
  static const Duration _aiTimeout = Duration(seconds: 40);
  static const Duration _refreshTimeout = Duration(seconds: 12);

  static String? _accessToken;
  static String? _refreshToken;
  static Future<bool>? _refreshInFlight;
  static Future<void> Function(String access, String refresh)? onTokensRefreshed;
  static VoidCallback? onSessionExpired;

  static Map<String, dynamic>? _tryDecodeJsonMap(String body) {
    try {
      final decoded = jsonDecode(body);
      return decoded is Map<String, dynamic> ? decoded : null;
    } catch (_) {
      return null;
    }
  }

  static Future<http.Response> _sendWithTimeout(
    Future<http.Response> Function() requestFn, {
    Duration timeout = _defaultTimeout,
  }) async {
    try {
      return await requestFn().timeout(timeout);
    } on TimeoutException {
      throw Exception('Request timed out. Please check your connection and try again.');
    }
  }

  static void setTokens({String? access, String? refresh}) {
    _accessToken = access;
    _refreshToken = refresh;
  }

  static void clearTokens() {
    _accessToken = null;
    _refreshToken = null;
  }

  static Map<String, String> _headers({bool auth = false, bool json = true}) {
    final headers = <String, String>{};
    if (json) headers['Content-Type'] = 'application/json';
    if (auth && _accessToken != null && _accessToken!.isNotEmpty) {
      headers['Authorization'] = 'Bearer $_accessToken';
    }
    return headers;
  }

  static String _extractErrorMessage(http.Response response, String fallback) {
    try {
      final data = jsonDecode(response.body);
      if (data is Map) {
        if (data['error'] != null) return data['error'].toString();
        if (data['detail'] != null) return data['detail'].toString();
        for (final entry in data.entries) {
          final val = entry.value;
          if (val is List && val.isNotEmpty) return val.first.toString();
          if (val is String && val.isNotEmpty) return val;
        }
      }
    } catch (_) {}
    return '$fallback (${response.statusCode})';
  }

  static Future<bool> _tryRefreshToken({String? failedAccessToken}) async {
    // If another concurrent call already rotated tokens while this request was in flight, retry directly.
    if (failedAccessToken != null &&
        _accessToken != null &&
        _accessToken!.isNotEmpty &&
        _accessToken != failedAccessToken) {
      return true;
    }
    if (_refreshInFlight != null) {
      return _refreshInFlight!;
    }
    if (_refreshToken == null || _refreshToken!.isEmpty) return false;

    final completer = Completer<bool>();
    _refreshInFlight = completer.future;
    var ok = false;
    try {
      final resp = await http
          .post(
            Uri.parse('$baseUrl/auth/refresh'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'refresh': _refreshToken}),
          )
          .timeout(_refreshTimeout);
      if (resp.statusCode == 200) {
        final data = _tryDecodeJsonMap(resp.body);
        final newAccess = data?['access']?.toString();
        final newRefresh = data?['refresh']?.toString() ?? _refreshToken!;
        if (newAccess != null && newAccess.isNotEmpty) {
          _accessToken = newAccess;
          _refreshToken = newRefresh;
          await onTokensRefreshed?.call(newAccess, newRefresh);
          ok = true;
        }
      }
    } catch (_) {}
    completer.complete(ok);
    _refreshInFlight = null;
    return ok;
  }

  static Future<http.Response> _authorizedSend(
    Future<http.Response> Function() requestFn, {
    Duration timeout = _defaultTimeout,
  }) async {
    final tokenUsed = _accessToken;
    var response = await _sendWithTimeout(requestFn, timeout: timeout);
    if (response.statusCode == 401 &&
        await _tryRefreshToken(failedAccessToken: tokenUsed)) {
      response = await _sendWithTimeout(requestFn, timeout: timeout);
    }
    if (response.statusCode == 401) {
      onSessionExpired?.call();
    }
    return response;
  }

  // ─── AUTH & OTP ─────────────────────────────────────────────────────────────

  static Future<Map<String, dynamic>> register({
    required String name,
    required String email,
    required String password,
    required String confirmPassword,
    required String role,
    String? deviceId,
    String? deviceName,
    String platform = 'android',
    String preferredLanguage = 'en',
  }) async {
    final response = await _sendWithTimeout(
      () => http.post(
        Uri.parse('$baseUrl/auth/register'),
        headers: _headers(),
        body: jsonEncode({
          'name': name.trim(),
          'email': email.trim(),
          'password': password,
          'confirm_password': confirmPassword,
          'role': role,
          'preferred_language': preferredLanguage,
          if (deviceId != null && deviceId.isNotEmpty) 'device_id': deviceId,
          if (deviceName != null && deviceName.isNotEmpty) 'device_name': deviceName,
          'platform': platform,
        }),
      ),
    );

    if (response.statusCode == 201) {
      return jsonDecode(response.body) as Map<String, dynamic>;
    }
    throw Exception(_extractErrorMessage(response, 'Registration failed'));
  }

  static Future<AuthSessionResult> verifyEmail({
    required String email,
    required String otp,
    String? deviceId,
    String? deviceName,
    String platform = 'android',
  }) async {
    final response = await _sendWithTimeout(
      () => http.post(
        Uri.parse('$baseUrl/auth/verify-email'),
        headers: _headers(),
        body: jsonEncode({
          'email': email.trim(),
          'otp': otp.trim(),
          if (deviceId != null && deviceId.isNotEmpty) 'device_id': deviceId,
          if (deviceName != null && deviceName.isNotEmpty) 'device_name': deviceName,
          'platform': platform,
        }),
      ),
    );

    if (response.statusCode == 200) {
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final access = data['access']?.toString() ?? data['token']?.toString() ?? '';
      final refresh = data['refresh']?.toString() ?? '';
      final user = UserModel.fromJson(
        data['user'] as Map<String, dynamic>,
        token: access,
        refreshToken: refresh,
      );
      return AuthSessionResult(user: user, accessToken: access, refreshToken: refresh);
    }
    throw Exception(_extractErrorMessage(response, 'Email verification failed'));
  }

  static Future<Map<String, dynamic>> resendOtp({
    required String email,
    required String purpose,
  }) async {
    final response = await _sendWithTimeout(
      () => http.post(
        Uri.parse('$baseUrl/auth/resend-otp'),
        headers: _headers(),
        body: jsonEncode({'email': email.trim(), 'purpose': purpose}),
      ),
    );

    if (response.statusCode == 200) {
      return jsonDecode(response.body) as Map<String, dynamic>;
    }
    throw Exception(_extractErrorMessage(response, 'Failed to resend OTP'));
  }

  static Future<LoginOutcome> login({
    required String identifier,
    required String password,
    String? role,
    required String deviceId,
    String? deviceName,
    String platform = 'android',
  }) async {
    final response = await _sendWithTimeout(
      () => http.post(
        Uri.parse('$baseUrl/auth/login'),
        headers: _headers(),
        body: jsonEncode({
          'identifier': identifier.trim(),
          'password': password,
          if (role != null) 'role': role,
          'device_id': deviceId,
          if (deviceName != null && deviceName.isNotEmpty) 'device_name': deviceName,
          'platform': platform,
        }),
      ),
    );

    final data = _tryDecodeJsonMap(response.body);
    if (data == null) {
      throw Exception(_extractErrorMessage(response, 'Login failed'));
    }

    if (response.statusCode == 200) {
      final access = data['access']?.toString() ?? data['token']?.toString() ?? '';
      final refresh = data['refresh']?.toString() ?? '';
      final user = UserModel.fromJson(
        data['user'] as Map<String, dynamic>,
        token: access,
        refreshToken: refresh,
      );
      return LoginOutcome(
        status: LoginStatus.authenticated,
        session: AuthSessionResult(user: user, accessToken: access, refreshToken: refresh),
      );
    }
    if (response.statusCode == 202 && data['requires_device_verification'] == true) {
      return LoginOutcome(
        status: LoginStatus.requiresDeviceVerification,
        email: data['email']?.toString(),
        message: data['message']?.toString(),
      );
    }
    if (response.statusCode == 403 && data['requires_email_verification'] == true) {
      return LoginOutcome(
        status: LoginStatus.requiresEmailVerification,
        email: data['email']?.toString(),
        message: data['message']?.toString(),
      );
    }
    throw Exception(_extractErrorMessage(response, 'Login failed'));
  }

  static Future<AuthSessionResult> verifyDevice({
    required String email,
    required String otp,
    required String deviceId,
    String? deviceName,
    String platform = 'android',
  }) async {
    final response = await _sendWithTimeout(
      () => http.post(
        Uri.parse('$baseUrl/auth/verify-device'),
        headers: _headers(),
        body: jsonEncode({
          'email': email.trim(),
          'otp': otp.trim(),
          'device_id': deviceId,
          if (deviceName != null && deviceName.isNotEmpty) 'device_name': deviceName,
          'platform': platform,
        }),
      ),
    );

    if (response.statusCode == 200) {
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final access = data['access']?.toString() ?? data['token']?.toString() ?? '';
      final refresh = data['refresh']?.toString() ?? '';
      final user = UserModel.fromJson(
        data['user'] as Map<String, dynamic>,
        token: access,
        refreshToken: refresh,
      );
      return AuthSessionResult(user: user, accessToken: access, refreshToken: refresh);
    }
    throw Exception(_extractErrorMessage(response, 'Device verification failed'));
  }

  static Future<void> logout(String? refreshToken) async {
    try {
      await _authorizedSend(
        () => http.post(
          Uri.parse('$baseUrl/auth/logout'),
          headers: _headers(auth: true),
          body: jsonEncode({if (refreshToken != null) 'refresh': refreshToken}),
        ),
      );
    } catch (_) {}
  }

  static Future<UserModel> getMe() async {
    final response = await _authorizedSend(
      () => http.get(Uri.parse('$baseUrl/auth/me'), headers: _headers(auth: true)),
    );
    if (response.statusCode == 200) {
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      return UserModel.fromJson(data, token: _accessToken, refreshToken: _refreshToken);
    }
    throw Exception(_extractErrorMessage(response, 'Failed to load profile'));
  }

  static Future<UserModel> updateMe({String? name, String? preferredLanguage}) async {
    final response = await _authorizedSend(
      () => http.patch(
        Uri.parse('$baseUrl/auth/me'),
        headers: _headers(auth: true),
        body: jsonEncode({
          if (name != null) 'name': name,
          if (preferredLanguage != null) 'preferred_language': preferredLanguage,
        }),
      ),
    );
    if (response.statusCode == 200) {
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      return UserModel.fromJson(data, token: _accessToken, refreshToken: _refreshToken);
    }
    throw Exception(_extractErrorMessage(response, 'Failed to update account'));
  }

  static Future<AuthSessionResult> switchRole(String role) async {
    final response = await _authorizedSend(
      () => http.post(
        Uri.parse('$baseUrl/auth/switch-role'),
        headers: _headers(auth: true),
        body: jsonEncode({'role': role}),
      ),
    );
    if (response.statusCode == 200) {
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final access = data['access']?.toString() ?? data['token']?.toString() ?? '';
      final refresh = data['refresh']?.toString() ?? '';
      final user = UserModel.fromJson(
        data['user'] as Map<String, dynamic>,
        token: access,
        refreshToken: refresh,
      );
      return AuthSessionResult(user: user, accessToken: access, refreshToken: refresh);
    }
    throw Exception(_extractErrorMessage(response, 'Role switch failed'));
  }

  static Future<Map<String, dynamic>> requestPasswordResetOtp(String email) async {
    final response = await _sendWithTimeout(
      () => http.post(
        Uri.parse('$baseUrl/auth/password-reset/request'),
        headers: _headers(),
        body: jsonEncode({'email': email.trim()}),
      ),
    );
    if (response.statusCode == 200) {
      return jsonDecode(response.body) as Map<String, dynamic>;
    }
    throw Exception(_extractErrorMessage(response, 'Failed to send reset OTP'));
  }

  static Future<bool> confirmPasswordReset({
    required String email,
    required String otp,
    required String password,
    required String confirmPassword,
  }) async {
    final response = await _sendWithTimeout(
      () => http.post(
        Uri.parse('$baseUrl/auth/password-reset/confirm'),
        headers: _headers(),
        body: jsonEncode({
          'email': email.trim(),
          'otp': otp.trim(),
          'password': password,
          'confirm_password': confirmPassword,
        }),
      ),
    );
    if (response.statusCode == 200) {
      return true;
    }
    throw Exception(_extractErrorMessage(response, 'Password reset failed'));
  }

  // ─── SEEKER & KARIGOR PROFILES + IMAGES ─────────────────────────────────────

  static Future<Map<String, dynamic>> getSeekerProfile() async {
    final response = await _authorizedSend(
      () => http.get(Uri.parse('$baseUrl/profiles/seeker/me'), headers: _headers(auth: true)),
    );
    if (response.statusCode == 200) {
      return jsonDecode(response.body) as Map<String, dynamic>;
    }
    throw Exception(_extractErrorMessage(response, 'Failed to fetch seeker profile'));
  }

  static Future<Map<String, dynamic>> updateSeekerProfile(Map<String, dynamic> payload) async {
    final response = await _authorizedSend(
      () => http.patch(
        Uri.parse('$baseUrl/profiles/seeker/me'),
        headers: _headers(auth: true),
        body: jsonEncode(payload),
      ),
    );
    if (response.statusCode == 200) {
      return jsonDecode(response.body) as Map<String, dynamic>;
    }
    throw Exception(_extractErrorMessage(response, 'Failed to update seeker profile'));
  }

  static Future<Map<String, dynamic>> getKarigorProfile() async {
    final response = await _authorizedSend(
      () => http.get(Uri.parse('$baseUrl/profiles/karigor/me'), headers: _headers(auth: true)),
    );
    if (response.statusCode == 200) {
      return jsonDecode(response.body) as Map<String, dynamic>;
    }
    throw Exception(_extractErrorMessage(response, 'Failed to fetch karigor profile'));
  }

  static Future<Map<String, dynamic>> updateKarigorProfile(Map<String, dynamic> payload) async {
    final response = await _authorizedSend(
      () => http.patch(
        Uri.parse('$baseUrl/profiles/karigor/me'),
        headers: _headers(auth: true),
        body: jsonEncode(payload),
      ),
    );
    if (response.statusCode == 200) {
      return jsonDecode(response.body) as Map<String, dynamic>;
    }
    throw Exception(_extractErrorMessage(response, 'Failed to update karigor profile'));
  }

  static Future<List<Map<String, dynamic>>> getCategories() async {
    final response = await _sendWithTimeout(
      () => http.get(Uri.parse('$baseUrl/categories/?page_size=50')),
    );
    if (response.statusCode == 200) {
      final decoded = jsonDecode(response.body);
      final list = decoded is Map ? (decoded['results'] as List? ?? []) : (decoded as List);
      return List<Map<String, dynamic>>.from(list.whereType<Map<String, dynamic>>());
    }
    return [];
  }

  static Future<List<Map<String, dynamic>>> getSkills({int? categoryId}) async {
    final url = categoryId != null
        ? '$baseUrl/skills/?category=$categoryId&page_size=100'
        : '$baseUrl/skills/?page_size=100';
    final response = await _sendWithTimeout(() => http.get(Uri.parse(url)));
    if (response.statusCode == 200) {
      final decoded = jsonDecode(response.body);
      final list = decoded is Map ? (decoded['results'] as List? ?? []) : (decoded as List);
      return List<Map<String, dynamic>>.from(list.whereType<Map<String, dynamic>>());
    }
    return [];
  }

  static Future<Map<String, dynamic>> getAdministrativeLocations({
    String? division,
    String? district,
  }) async {
    final params = <String, String>{};
    if (division != null && division.trim().isNotEmpty) params['division'] = division.trim();
    if (district != null && district.trim().isNotEmpty) params['district'] = district.trim();
    final uri = Uri.parse('$baseUrl/locations/administrative/')
        .replace(queryParameters: params.isEmpty ? null : params);
    final response = await _sendWithTimeout(() => http.get(uri));
    if (response.statusCode == 200) {
      return jsonDecode(response.body) as Map<String, dynamic>;
    }
    throw Exception(_extractErrorMessage(response, 'Failed to load administrative locations'));
  }

  static Future<Map<String, dynamic>?> getCurrentLocation() async {
    final response = await _authorizedSend(
      () => http.get(Uri.parse('$baseUrl/locations/current/'), headers: _headers(auth: true)),
    );
    if (response.statusCode == 200) {
      final decoded = jsonDecode(response.body) as Map<String, dynamic>;
      return decoded['location'] is Map<String, dynamic>
          ? decoded['location'] as Map<String, dynamic>
          : null;
    }
    throw Exception(_extractErrorMessage(response, 'Failed to load saved location'));
  }

  static Future<Map<String, dynamic>> reverseGeocodeLocation({
    required double latitude,
    required double longitude,
  }) async {
    final response = await _authorizedSend(
      () => http.post(
        Uri.parse('$baseUrl/locations/reverse-geocode/'),
        headers: _headers(auth: true),
        body: jsonEncode({'latitude': latitude, 'longitude': longitude}),
      ),
    );
    if (response.statusCode == 200) {
      return jsonDecode(response.body) as Map<String, dynamic>;
    }
    throw Exception(_extractErrorMessage(response, 'Reverse geocoding failed'));
  }

  static Future<Map<String, dynamic>> clearGpsCoordinates() async {
    final response = await _authorizedSend(
      () => http.post(
        Uri.parse('$baseUrl/locations/clear-gps/'),
        headers: _headers(auth: true),
      ),
    );
    if (response.statusCode == 200) {
      return jsonDecode(response.body) as Map<String, dynamic>;
    }
    throw Exception(_extractErrorMessage(response, 'Failed to clear GPS coordinates'));
  }

  static Future<Map<String, dynamic>> updateUserLocation({
    double? latitude,
    double? longitude,
    String roleContext = 'shared',
    String division = '',
    String district = '',
    String upazila = '',
    String address = '',
    String city = '',
    String area = '',
    String locationSource = 'manual',
    bool? isGpsEnabled,
  }) async {
    final payload = <String, dynamic>{
      'role_context': roleContext,
      'division': division,
      'district': district,
      'upazila': upazila,
      'address': address,
      'city': city,
      'area': area,
      'location_source': locationSource,
    };
    if (latitude != null && longitude != null) {
      payload['latitude'] = latitude;
      payload['longitude'] = longitude;
      payload['is_gps_enabled'] = isGpsEnabled ?? true;
    } else {
      payload['is_gps_enabled'] = isGpsEnabled ?? false;
    }
    final response = await _authorizedSend(
      () => http.post(
        Uri.parse('$baseUrl/locations/'),
        headers: _headers(auth: true),
        body: jsonEncode(payload),
      ),
    );
    if (response.statusCode == 201) {
      return jsonDecode(response.body) as Map<String, dynamic>;
    }
    throw Exception(_extractErrorMessage(response, 'Failed to update location'));
  }

  static Future<Map<String, dynamic>> uploadProfileImage({
    required String filePath,
    String profileType = 'shared',
    String caption = '',
    bool isPrimary = true,
  }) async {
    Future<http.Response> sendMultipart() async {
      final req = http.MultipartRequest('POST', Uri.parse('$baseUrl/profile-images/'));
      if (_accessToken != null && _accessToken!.isNotEmpty) {
        req.headers['Authorization'] = 'Bearer $_accessToken';
      }
      req.fields['profile_type'] = profileType;
      req.fields['caption'] = caption;
      req.fields['is_primary'] = isPrimary.toString();
      req.files.add(await http.MultipartFile.fromPath('image', filePath));
      final streamed = await req.send();
      return http.Response.fromStream(streamed);
    }

    final response = await _authorizedSend(sendMultipart);
    if (response.statusCode == 201) {
      return jsonDecode(response.body) as Map<String, dynamic>;
    }
    throw Exception(_extractErrorMessage(response, 'Image upload failed'));
  }

  static Future<void> removePrimaryProfileImage({String? profileType}) async {
    final query = profileType != null ? '?profile_type=$profileType' : '';
    final response = await _authorizedSend(
      () => http.delete(
        Uri.parse('$baseUrl/profile-images/remove-primary/$query'),
        headers: _headers(auth: true),
      ),
    );
    if (response.statusCode != 200 && response.statusCode != 204) {
      throw Exception(_extractErrorMessage(response, 'Failed to remove profile image'));
    }
  }

  static Future<void> deleteProfileImage(int imageId) async {
    final response = await _authorizedSend(
      () => http.delete(
        Uri.parse('$baseUrl/profile-images/$imageId/'),
        headers: _headers(auth: true),
      ),
    );
    if (response.statusCode != 200 && response.statusCode != 204) {
      throw Exception(_extractErrorMessage(response, 'Failed to delete image'));
    }
  }

  // ─── PROVIDERS / MARKETPLACE ───────────────────────────────────────────────

  static Future<PagedResult<ProviderModel>> getProvidersPaged({
    String? search,
    String? category,
    String? skill,
    String? location,
    String? division,
    String? district,
    String? upazila,
    String? area,
    bool? isOnline,
    bool? isVerified,
    double? minRating,
    double? maxRate,
    int? minExperience,
    double? lat,
    double? lng,
    double radius = 25.0,
    String? sort,
    int page = 1,
    int pageSize = 15,
  }) async {
    final queryParams = <String, String>{
      'page': page.toString(),
      'page_size': pageSize.toString(),
    };
    if (search != null && search.trim().isNotEmpty) {
      queryParams['search'] = search.trim();
    }
    if (category != null && category.trim().isNotEmpty && category != 'সব') {
      queryParams['category'] = category.trim();
    }
    if (skill != null && skill.trim().isNotEmpty) {
      queryParams['skill'] = skill.trim();
    }
    if (location != null && location.trim().isNotEmpty) {
      queryParams['location'] = location.trim();
    }
    if (division != null && division.trim().isNotEmpty) {
      queryParams['division'] = division.trim();
    }
    if (district != null && district.trim().isNotEmpty) {
      queryParams['district'] = district.trim();
    }
    if (upazila != null && upazila.trim().isNotEmpty) {
      queryParams['upazila'] = upazila.trim();
    }
    if (area != null && area.trim().isNotEmpty) {
      queryParams['area'] = area.trim();
    }
    if (isOnline != null) queryParams['is_online'] = isOnline.toString();
    if (isVerified != null) queryParams['is_verified'] = isVerified.toString();
    if (minRating != null) queryParams['min_rating'] = minRating.toString();
    if (maxRate != null) queryParams['max_rate'] = maxRate.toString();
    if (minExperience != null) queryParams['min_experience'] = minExperience.toString();
    if (lat != null) queryParams['lat'] = lat.toString();
    if (lng != null) queryParams['lng'] = lng.toString();
    if (lat != null && lng != null) queryParams['radius'] = radius.toString();
    if (sort != null && sort.isNotEmpty) queryParams['sort'] = sort;

    final uri = Uri.parse('$baseUrl/providers').replace(queryParameters: queryParams);
    final response = await _sendWithTimeout(() => http.get(uri));

    if (response.statusCode == 200) {
      final decoded = jsonDecode(response.body);
      if (decoded is Map<String, dynamic>) {
        final rawList = (decoded['results'] as List? ?? []);
        final items = rawList.map((e) => ProviderModel.fromJson(e as Map<String, dynamic>)).toList();
        return PagedResult<ProviderModel>(
          count: decoded['count'] is int ? decoded['count'] : items.length,
          hasNext: decoded['next'] != null,
          hasPrevious: decoded['previous'] != null,
          results: items,
        );
      }
      final items = (decoded as List)
          .map((e) => ProviderModel.fromJson(e as Map<String, dynamic>))
          .toList();
      return PagedResult<ProviderModel>(
        count: items.length,
        hasNext: false,
        hasPrevious: false,
        results: items,
      );
    }
    throw Exception(_extractErrorMessage(response, 'Failed to load marketplace'));
  }

  static Future<List<ProviderModel>> getProviders({
    String? category,
    String? search,
    String? division,
    String? district,
    String? upazila,
    String? location,
    double? lat,
    double? lng,
    double radius = 15.0,
    String? sort,
  }) async {
    final paged = await getProvidersPaged(
      category: category,
      search: search,
      division: division,
      district: district,
      upazila: upazila,
      location: location,
      lat: lat,
      lng: lng,
      radius: radius,
      sort: sort,
      page: 1,
      pageSize: 50,
    );
    return paged.results;
  }

  static Future<ProviderModel?> getProviderById(int id) async {
    final response = await _sendWithTimeout(() => http.get(Uri.parse('$baseUrl/providers/$id')));
    if (response.statusCode == 200) {
      final decoded = jsonDecode(response.body);
      if (decoded is Map<String, dynamic>) {
        return ProviderModel.fromJson(decoded);
      }
    }
    return null;
  }

  static Future<List<dynamic>> getProviderReviews(int karigorId) async {
    final response = await _sendWithTimeout(
      () => http.get(Uri.parse('$baseUrl/providers/$karigorId/reviews')),
    );
    if (response.statusCode == 200) {
      final decoded = jsonDecode(response.body);
      if (decoded is List) return decoded;
      if (decoded is Map && decoded['results'] is List) return decoded['results'] as List;
    }
    return [];
  }

  static Future<bool> updateOnlineStatus(int providerId, bool isOnline) async {
    final response = await _authorizedSend(
      () => http.put(
        Uri.parse('$baseUrl/providers/status'),
        headers: _headers(auth: true),
        body: jsonEncode({'provider_id': providerId, 'is_online': isOnline}),
      ),
    );
    return response.statusCode == 200;
  }

  static Future<bool> updateLocation(int providerId, double lat, double lng) async {
    final response = await _authorizedSend(
      () => http.put(
        Uri.parse('$baseUrl/providers/location'),
        headers: _headers(auth: true),
        body: jsonEncode({'provider_id': providerId, 'latitude': lat, 'longitude': lng}),
      ),
    );
    return response.statusCode == 200;
  }

  static Future<bool> updateProfile(int providerId, {String? category, String? bio}) async {
    final response = await _authorizedSend(
      () => http.put(
        Uri.parse('$baseUrl/providers/profile'),
        headers: _headers(auth: true),
        body: jsonEncode({
          'provider_id': providerId,
          if (category != null) 'service_category': category,
          if (bio != null) 'bio': bio,
        }),
      ),
    );
    return response.statusCode == 200;
  }

  static Future<bool> addReview(int providerId, int seekerId, int rating, String comment) async {
    final response = await _authorizedSend(
      () => http.post(
        Uri.parse('$baseUrl/providers/$providerId/reviews'),
        headers: _headers(auth: true),
        body: jsonEncode({'seeker_id': seekerId, 'rating': rating, 'comment': comment}),
      ),
    );
    return response.statusCode == 201;
  }

  // ─── SERVICE REQUESTS, APPLICATIONS & BOOKINGS ──────────────────────────────

  static Future<PagedResult<ServiceRequestModel>> getServiceRequests({
    bool mine = false,
    String? statusFilter,
    String? category,
    String? skill,
    String? location,
    String? division,
    String? district,
    String? upazila,
    String? area,
    String? search,
    double? lat,
    double? lng,
    double? radius,
    String? sort,
    bool? isArchived,
    String? ordering,
    int page = 1,
    int pageSize = 20,
  }) async {
    final params = <String, String>{
      'page': page.toString(),
      'page_size': pageSize.toString(),
    };
    if (mine) params['mine'] = 'true';
    if (statusFilter != null && statusFilter.isNotEmpty) params['status'] = statusFilter;
    if (category != null && category.isNotEmpty) params['category'] = category;
    if (skill != null && skill.isNotEmpty) params['skill'] = skill;
    if (location != null && location.isNotEmpty) params['location'] = location;
    if (division != null && division.trim().isNotEmpty) params['division'] = division.trim();
    if (district != null && district.trim().isNotEmpty) params['district'] = district.trim();
    if (upazila != null && upazila.trim().isNotEmpty) params['upazila'] = upazila.trim();
    if (area != null && area.trim().isNotEmpty) params['area'] = area.trim();
    if (search != null && search.isNotEmpty) params['search'] = search;
    if (lat != null && lng != null) {
      params['lat'] = lat.toString();
      params['lng'] = lng.toString();
      if (radius != null) params['radius'] = radius.toString();
    }
    if (sort != null && sort.isNotEmpty) params['sort'] = sort;
    if (isArchived != null) params['is_archived'] = isArchived.toString();
    if (ordering != null && ordering.isNotEmpty) params['ordering'] = ordering;

    final uri = Uri.parse('$baseUrl/service-requests/').replace(queryParameters: params);
    final response = await _authorizedSend(() => http.get(uri, headers: _headers(auth: true)));

    if (response.statusCode == 200) {
      final decoded = jsonDecode(response.body);
      if (decoded is Map<String, dynamic>) {
        final raw = (decoded['results'] as List? ?? []);
        final items = raw
            .whereType<Map<String, dynamic>>()
            .map(ServiceRequestModel.fromJson)
            .toList();
        return PagedResult<ServiceRequestModel>(
          count: decoded['count'] is int ? decoded['count'] : items.length,
          hasNext: decoded['next'] != null,
          hasPrevious: decoded['previous'] != null,
          results: items,
        );
      }
      final items = (decoded as List)
          .whereType<Map<String, dynamic>>()
          .map(ServiceRequestModel.fromJson)
          .toList();
      return PagedResult<ServiceRequestModel>(
        count: items.length,
        hasNext: false,
        hasPrevious: false,
        results: items,
      );
    }
    throw Exception(_extractErrorMessage(response, 'Failed to load service requests'));
  }

  static Future<ServiceRequestModel> getServiceRequestById(int id) async {
    final response = await _authorizedSend(
      () => http.get(Uri.parse('$baseUrl/service-requests/$id/'), headers: _headers(auth: true)),
    );
    if (response.statusCode == 200) {
      return ServiceRequestModel.fromJson(jsonDecode(response.body) as Map<String, dynamic>);
    }
    throw Exception(_extractErrorMessage(response, 'Failed to load service request'));
  }

  static Future<ServiceRequestModel> createServiceRequest({
    required String title,
    required String description,
    int? categoryId,
    int? requiredSkillId,
    String requiredSkillName = '',
    String address = '',
    String division = '',
    String district = '',
    String upazila = '',
    String city = '',
    String area = '',
    double? latitude,
    double? longitude,
    double budgetAmount = 0.0,
  }) async {
    final response = await _authorizedSend(
      () => http.post(
        Uri.parse('$baseUrl/service-requests/'),
        headers: _headers(auth: true),
        body: jsonEncode({
          'title': title.trim(),
          'description': description.trim(),
          if (categoryId != null) 'category': categoryId,
          if (requiredSkillId != null) 'required_skill': requiredSkillId,
          'required_skill_name': requiredSkillName.trim(),
          'address': address.trim(),
          'division': division.trim(),
          'district': district.trim(),
          'upazila': upazila.trim(),
          'city': city.trim(),
          'area': area.trim(),
          if (latitude != null) 'latitude': latitude,
          if (longitude != null) 'longitude': longitude,
          'budget_amount': budgetAmount,
        }),
      ),
    );
    if (response.statusCode == 201) {
      return ServiceRequestModel.fromJson(jsonDecode(response.body) as Map<String, dynamic>);
    }
    throw Exception(_extractErrorMessage(response, 'Failed to create service request'));
  }

  static Future<ServiceRequestModel> updateServiceRequest(
    int id, {
    String? title,
    String? description,
    int? categoryId,
    int? requiredSkillId,
    String? requiredSkillName,
    String? address,
    String? division,
    String? district,
    String? upazila,
    String? city,
    String? area,
    double? latitude,
    double? longitude,
    double? budgetAmount,
  }) async {
    final body = <String, dynamic>{};
    if (title != null) body['title'] = title.trim();
    if (description != null) body['description'] = description.trim();
    if (categoryId != null) body['category'] = categoryId;
    if (requiredSkillId != null) body['required_skill'] = requiredSkillId;
    if (requiredSkillName != null) body['required_skill_name'] = requiredSkillName.trim();
    if (address != null) body['address'] = address.trim();
    if (division != null) body['division'] = division.trim();
    if (district != null) body['district'] = district.trim();
    if (upazila != null) body['upazila'] = upazila.trim();
    if (city != null) body['city'] = city.trim();
    if (area != null) body['area'] = area.trim();
    if (latitude != null) body['latitude'] = latitude;
    if (longitude != null) body['longitude'] = longitude;
    if (budgetAmount != null) body['budget_amount'] = budgetAmount;

    final response = await _authorizedSend(
      () => http.patch(
        Uri.parse('$baseUrl/service-requests/$id/'),
        headers: _headers(auth: true),
        body: jsonEncode(body),
      ),
    );
    if (response.statusCode == 200) {
      return ServiceRequestModel.fromJson(jsonDecode(response.body) as Map<String, dynamic>);
    }
    throw Exception(_extractErrorMessage(response, 'Failed to update service request'));
  }

  static Future<ServiceRequestImageModel> uploadServiceRequestImage(
    int serviceRequestId,
    String filePath, {
    String caption = '',
  }) async {
    Future<http.Response> sendMultipart() async {
      final req = http.MultipartRequest(
        'POST',
        Uri.parse('$baseUrl/service-requests/$serviceRequestId/images/'),
      );
      if (_accessToken != null && _accessToken!.isNotEmpty) {
        req.headers['Authorization'] = 'Bearer $_accessToken';
      }
      req.fields['caption'] = caption;
      req.files.add(await http.MultipartFile.fromPath('image', filePath));
      final streamed = await req.send();
      return http.Response.fromStream(streamed);
    }

    final response = await _authorizedSend(sendMultipart);
    if (response.statusCode == 201) {
      return ServiceRequestImageModel.fromJson(jsonDecode(response.body) as Map<String, dynamic>);
    }
    throw Exception(_extractErrorMessage(response, 'Failed to upload image'));
  }

  static Future<void> deleteServiceRequestImage(int serviceRequestId, int imageId) async {
    final response = await _authorizedSend(
      () => http.delete(
        Uri.parse('$baseUrl/service-requests/$serviceRequestId/images/$imageId/'),
        headers: _headers(auth: true),
      ),
    );
    if (response.statusCode != 204 && response.statusCode != 200) {
      throw Exception(_extractErrorMessage(response, 'Failed to delete image'));
    }
  }

  static Future<ServiceRequestModel> _postServiceRequestAction(int id, String action) async {
    final response = await _authorizedSend(
      () => http.post(
        Uri.parse('$baseUrl/service-requests/$id/$action/'),
        headers: _headers(auth: true),
        body: jsonEncode({}),
      ),
    );
    if (response.statusCode == 200) {
      return ServiceRequestModel.fromJson(jsonDecode(response.body) as Map<String, dynamic>);
    }
    throw Exception(_extractErrorMessage(response, 'Failed to $action service request'));
  }

  static Future<ServiceRequestModel> startServiceRequest(int id) =>
      _postServiceRequestAction(id, 'start');

  static Future<ServiceRequestModel> completeServiceRequest(int id) =>
      _postServiceRequestAction(id, 'complete');

  static Future<ServiceRequestModel> cancelServiceRequest(int id) =>
      _postServiceRequestAction(id, 'cancel');

  static Future<ServiceRequestModel> archiveServiceRequest(int id, {bool archived = true}) =>
      _postServiceRequestAction(id, archived ? 'archive' : 'unarchive');

  static Future<void> deleteServiceRequest(int id) async {
    final response = await _authorizedSend(
      () => http.delete(Uri.parse('$baseUrl/service-requests/$id/'), headers: _headers(auth: true)),
    );
    if (response.statusCode != 204 && response.statusCode != 200) {
      throw Exception(_extractErrorMessage(response, 'Failed to delete service request'));
    }
  }

  static Future<List<ServiceApplicationModel>> getServiceRequestApplications(int serviceRequestId) async {
    final response = await _authorizedSend(
      () => http.get(
        Uri.parse('$baseUrl/service-requests/$serviceRequestId/applications/'),
        headers: _headers(auth: true),
      ),
    );
    if (response.statusCode == 200) {
      final decoded = jsonDecode(response.body);
      final list = decoded is Map ? (decoded['results'] as List? ?? []) : (decoded as List);
      return list
          .whereType<Map<String, dynamic>>()
          .map(ServiceApplicationModel.fromJson)
          .toList();
    }
    throw Exception(_extractErrorMessage(response, 'Failed to load applicants'));
  }

  static Future<ServiceApplicationModel> applyToServiceRequest(
    int serviceRequestId, {
    double? proposedAmount,
    String message = '',
    String estimatedDuration = '',
  }) async {
    final response = await _authorizedSend(
      () => http.post(
        Uri.parse('$baseUrl/service-requests/$serviceRequestId/apply/'),
        headers: _headers(auth: true),
        body: jsonEncode({
          if (proposedAmount != null) 'proposed_amount': proposedAmount,
          'message': message.trim(),
          'estimated_duration': estimatedDuration.trim(),
        }),
      ),
    );
    if (response.statusCode == 201) {
      return ServiceApplicationModel.fromJson(jsonDecode(response.body) as Map<String, dynamic>);
    }
    throw Exception(_extractErrorMessage(response, 'Failed to submit application'));
  }

  static Future<List<ServiceApplicationModel>> getMyApplications({String? statusFilter}) async {
    final params = <String, String>{'page_size': '50'};
    if (statusFilter != null && statusFilter.isNotEmpty) params['status'] = statusFilter;
    final uri = Uri.parse('$baseUrl/service-applications/').replace(queryParameters: params);
    final response = await _authorizedSend(() => http.get(uri, headers: _headers(auth: true)));
    if (response.statusCode == 200) {
      final decoded = jsonDecode(response.body);
      final list = decoded is Map ? (decoded['results'] as List? ?? []) : (decoded as List);
      return list
          .whereType<Map<String, dynamic>>()
          .map(ServiceApplicationModel.fromJson)
          .toList();
    }
    throw Exception(_extractErrorMessage(response, 'Failed to load applications'));
  }

  static Future<Map<String, dynamic>> acceptServiceApplication(int applicationId) async {
    final response = await _authorizedSend(
      () => http.post(
        Uri.parse('$baseUrl/service-applications/$applicationId/accept/'),
        headers: _headers(auth: true),
        body: jsonEncode({}),
      ),
    );
    if (response.statusCode == 200) {
      return jsonDecode(response.body) as Map<String, dynamic>;
    }
    throw Exception(_extractErrorMessage(response, 'Failed to accept applicant'));
  }

  static Future<ServiceApplicationModel> rejectServiceApplication(int applicationId) async {
    final response = await _authorizedSend(
      () => http.post(
        Uri.parse('$baseUrl/service-applications/$applicationId/reject/'),
        headers: _headers(auth: true),
        body: jsonEncode({}),
      ),
    );
    if (response.statusCode == 200) {
      return ServiceApplicationModel.fromJson(jsonDecode(response.body) as Map<String, dynamic>);
    }
    throw Exception(_extractErrorMessage(response, 'Failed to reject applicant'));
  }

  static Future<ServiceApplicationModel> cancelServiceApplication(int applicationId) async {
    final response = await _authorizedSend(
      () => http.post(
        Uri.parse('$baseUrl/service-applications/$applicationId/cancel/'),
        headers: _headers(auth: true),
        body: jsonEncode({}),
      ),
    );
    if (response.statusCode == 200) {
      return ServiceApplicationModel.fromJson(jsonDecode(response.body) as Map<String, dynamic>);
    }
    throw Exception(_extractErrorMessage(response, 'Failed to withdraw application'));
  }

  static Future<List<BookingModel>> getBookings({String? statusFilter}) async {
    final params = <String, String>{'page_size': '50'};
    if (statusFilter != null && statusFilter.isNotEmpty) params['status'] = statusFilter;
    final uri = Uri.parse('$baseUrl/bookings/').replace(queryParameters: params);
    final response = await _authorizedSend(() => http.get(uri, headers: _headers(auth: true)));
    if (response.statusCode == 200) {
      final decoded = jsonDecode(response.body);
      final list = decoded is Map ? (decoded['results'] as List? ?? []) : (decoded as List);
      return list.whereType<Map<String, dynamic>>().map(BookingModel.fromJson).toList();
    }
    throw Exception(_extractErrorMessage(response, 'Failed to load bookings'));
  }

  static Future<BookingModel> getBookingById(int id) async {
    final response = await _authorizedSend(
      () => http.get(Uri.parse('$baseUrl/bookings/$id/'), headers: _headers(auth: true)),
    );
    if (response.statusCode == 200) {
      return BookingModel.fromJson(jsonDecode(response.body) as Map<String, dynamic>);
    }
    throw Exception(_extractErrorMessage(response, 'Failed to load booking'));
  }

  static Future<BookingModel> _postBookingAction(int bookingId, String action) async {
    final response = await _authorizedSend(
      () => http.post(
        Uri.parse('$baseUrl/bookings/$bookingId/$action/'),
        headers: _headers(auth: true),
        body: jsonEncode({}),
      ),
    );
    if (response.statusCode == 200) {
      return BookingModel.fromJson(jsonDecode(response.body) as Map<String, dynamic>);
    }
    throw Exception(_extractErrorMessage(response, 'Failed to $action booking'));
  }

  static Future<BookingModel> startBooking(int id) => _postBookingAction(id, 'start');
  static Future<BookingModel> completeBooking(int id) => _postBookingAction(id, 'complete');
  static Future<BookingModel> cancelBooking(int id) => _postBookingAction(id, 'cancel');

  static Future<void> submitBookingReview(int bookingId, int rating, String comment) async {
    final response = await _authorizedSend(
      () => http.post(
        Uri.parse('$baseUrl/bookings/$bookingId/review/'),
        headers: _headers(auth: true),
        body: jsonEncode({'rating': rating, 'comment': comment.trim()}),
      ),
    );
    if (response.statusCode != 201) {
      throw Exception(_extractErrorMessage(response, 'Failed to submit review'));
    }
  }

  static Future<List<DirectBookingRequestModel>> getBookingRequests() async {
    final response = await _authorizedSend(
      () => http.get(Uri.parse('$baseUrl/booking-requests/?page_size=50'), headers: _headers(auth: true)),
    );
    if (response.statusCode == 200) {
      final decoded = jsonDecode(response.body);
      final list = decoded is Map ? (decoded['results'] as List? ?? []) : (decoded as List);
      return list
          .whereType<Map<String, dynamic>>()
          .map(DirectBookingRequestModel.fromJson)
          .toList();
    }
    throw Exception(_extractErrorMessage(response, 'Failed to load booking requests'));
  }

  static Future<DirectBookingRequestModel> sendDirectBookingRequest({
    required int karigorId,
    required String description,
    required String location,
    required double amount,
  }) async {
    final response = await _authorizedSend(
      () => http.post(
        Uri.parse('$baseUrl/booking-requests/'),
        headers: _headers(auth: true),
        body: jsonEncode({
          'karigor_id': karigorId,
          'description': description.trim(),
          'location': location.trim(),
          'proposed_amount': amount,
        }),
      ),
    );
    if (response.statusCode == 201) {
      return DirectBookingRequestModel.fromJson(jsonDecode(response.body) as Map<String, dynamic>);
    }
    throw Exception(_extractErrorMessage(response, 'Failed to send booking request'));
  }

  static Future<DirectBookingRequestModel> transitionDirectBookingRequest(
    int id,
    String action,
  ) async {
    final response = await _authorizedSend(
      () => http.post(
        Uri.parse('$baseUrl/booking-requests/$id/$action/'),
        headers: _headers(auth: true),
        body: jsonEncode({}),
      ),
    );
    if (response.statusCode == 200) {
      return DirectBookingRequestModel.fromJson(jsonDecode(response.body) as Map<String, dynamic>);
    }
    throw Exception(_extractErrorMessage(response, 'Failed to $action booking request'));
  }

  // ─── CONVERSATIONS (PARTICIPANT CHAT + WEBSOCKET + POLLING) ───────────────

  static Uri? buildWebSocketUri(String wsPath) {
    if (_accessToken == null || _accessToken!.isEmpty) return null;
    if (kReleaseMode &&
        _envWsBaseUrl.trim().isEmpty &&
        _envBaseUrl.trim().isEmpty &&
        (baseUrlOverride == null || baseUrlOverride!.isEmpty)) {
      return null;
    }
    final cleanPath = wsPath.startsWith('/') ? wsPath : '/$wsPath';
    if (_envWsBaseUrl.trim().isNotEmpty) {
      final wsUri = Uri.parse(_stripTrailingSlash(_envWsBaseUrl));
      return Uri(
        scheme: wsUri.scheme,
        host: wsUri.host,
        port: wsUri.hasPort ? wsUri.port : null,
        path: cleanPath,
        queryParameters: {'token': _accessToken!},
      );
    }
    final apiUri = Uri.parse(baseUrl);
    final wsScheme = apiUri.scheme == 'https' ? 'wss' : 'ws';
    return Uri(
      scheme: wsScheme,
      host: apiUri.host,
      port: apiUri.hasPort ? apiUri.port : null,
      path: cleanPath,
      queryParameters: {'token': _accessToken!},
    );
  }

  static Future<PagedResult<ConversationModel>> getConversations({
    int page = 1,
    int pageSize = 30,
  }) async {
    final uri = Uri.parse('$baseUrl/conversations/?page=$page&page_size=$pageSize');
    final response = await _authorizedSend(() => http.get(uri, headers: _headers(auth: true)));
    if (response.statusCode == 200) {
      final decoded = jsonDecode(response.body);
      if (decoded is Map<String, dynamic>) {
        final raw = decoded['results'] as List? ?? [];
        final items = raw
            .whereType<Map<String, dynamic>>()
            .map(ConversationModel.fromJson)
            .toList();
        return PagedResult<ConversationModel>(
          count: decoded['count'] is int ? decoded['count'] : items.length,
          hasNext: decoded['next'] != null,
          hasPrevious: decoded['previous'] != null,
          results: items,
        );
      }
      final items = (decoded as List)
          .whereType<Map<String, dynamic>>()
          .map(ConversationModel.fromJson)
          .toList();
      return PagedResult<ConversationModel>(
        count: items.length,
        hasNext: false,
        hasPrevious: false,
        results: items,
      );
    }
    throw Exception(_extractErrorMessage(response, 'Failed to load conversations'));
  }

  static Future<int> getUnreadMessagesCount() async {
    final response = await _authorizedSend(
      () => http.get(Uri.parse('$baseUrl/conversations/unread-count/'), headers: _headers(auth: true)),
    );
    if (response.statusCode == 200) {
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      return data['unread_count'] is int
          ? data['unread_count']
          : int.tryParse('${data['unread_count']}') ?? 0;
    }
    return 0;
  }

  static Future<void> markConversationRead(int conversationId) async {
    await _authorizedSend(
      () => http.post(
        Uri.parse('$baseUrl/conversations/$conversationId/mark-read/'),
        headers: _headers(auth: true),
        body: jsonEncode({}),
      ),
    );
  }

  static Future<Map<String, dynamic>> startConversation({
    int? karigorId,
    int? seekerId,
    int? participantId,
    int? bookingRequestId,
    int? serviceRequestId,
    int? bookingId,
  }) async {
    final response = await _authorizedSend(
      () => http.post(
        Uri.parse('$baseUrl/conversations/start/'),
        headers: _headers(auth: true),
        body: jsonEncode({
          if (karigorId != null) 'karigor_id': karigorId,
          if (seekerId != null) 'seeker_id': seekerId,
          if (participantId != null) 'participant_id': participantId,
          if (bookingRequestId != null) 'booking_request': bookingRequestId,
          if (serviceRequestId != null) 'service_request': serviceRequestId,
          if (bookingId != null) 'booking': bookingId,
        }),
      ),
    );
    if (response.statusCode == 201 || response.statusCode == 200) {
      return jsonDecode(response.body) as Map<String, dynamic>;
    }
    throw Exception(_extractErrorMessage(response, 'Failed to start conversation'));
  }

  static Future<PagedResult<DirectMessageModel>> getConversationMessagesPaged(
    int conversationId, {
    int page = 1,
    int pageSize = 25,
  }) async {
    final uri = Uri.parse(
      '$baseUrl/conversations/$conversationId/messages/?ordering=-created_at&page=$page&page_size=$pageSize',
    );
    final response = await _authorizedSend(() => http.get(uri, headers: _headers(auth: true)));
    if (response.statusCode == 200) {
      final decoded = jsonDecode(response.body);
      if (decoded is Map<String, dynamic>) {
        final raw = decoded['results'] as List? ?? [];
        final items = raw
            .whereType<Map<String, dynamic>>()
            .map(DirectMessageModel.fromJson)
            .toList()
            .reversed
            .toList();
        return PagedResult<DirectMessageModel>(
          count: decoded['count'] is int ? decoded['count'] : items.length,
          hasNext: decoded['next'] != null,
          hasPrevious: decoded['previous'] != null,
          results: items,
        );
      }
      final items = (decoded as List)
          .whereType<Map<String, dynamic>>()
          .map(DirectMessageModel.fromJson)
          .toList();
      return PagedResult<DirectMessageModel>(
        count: items.length,
        hasNext: false,
        hasPrevious: false,
        results: items,
      );
    }
    throw Exception(_extractErrorMessage(response, 'Failed to load messages'));
  }

  static Future<List<DirectMessageModel>> getNewConversationMessages(
    int conversationId,
    int afterId,
  ) async {
    final uri = Uri.parse('$baseUrl/conversations/$conversationId/messages/?after_id=$afterId');
    final response = await _authorizedSend(() => http.get(uri, headers: _headers(auth: true)));
    if (response.statusCode == 200) {
      final decoded = jsonDecode(response.body);
      final list = decoded is List ? decoded : (decoded['results'] as List? ?? []);
      return list
          .whereType<Map<String, dynamic>>()
          .map(DirectMessageModel.fromJson)
          .toList();
    }
    throw Exception(_extractErrorMessage(response, 'Failed to poll messages'));
  }

  static Future<List<Map<String, dynamic>>> getConversationMessages(int conversationId) async {
    final response = await _authorizedSend(
      () => http.get(
        Uri.parse('$baseUrl/conversations/$conversationId/messages/?page_size=100'),
        headers: _headers(auth: true),
      ),
    );
    if (response.statusCode == 200) {
      final decoded = jsonDecode(response.body);
      final list = decoded is Map ? (decoded['results'] as List? ?? []) : (decoded as List);
      return List<Map<String, dynamic>>.from(list.whereType<Map<String, dynamic>>());
    }
    throw Exception(_extractErrorMessage(response, 'Failed to load messages'));
  }

  static Future<Map<String, dynamic>> sendConversationMessage(
    int conversationId,
    String text, {
    String? clientMessageId,
  }) async {
    final response = await _authorizedSend(
      () => http.post(
        Uri.parse('$baseUrl/conversations/$conversationId/messages/'),
        headers: _headers(auth: true),
        body: jsonEncode({
          'text': text.trim(),
          if (clientMessageId != null && clientMessageId.isNotEmpty)
            'client_message_id': clientMessageId,
        }),
      ),
    );
    if (response.statusCode == 201) {
      return jsonDecode(response.body) as Map<String, dynamic>;
    }
    throw Exception(_extractErrorMessage(response, 'Failed to send message'));
  }

  // ─── GEMINI AI ASSISTANT (PERSISTENT BACKEND HISTORY) ────────────────────

  static Future<Map<String, dynamic>> getAiStatus() async {
    final response = await _authorizedSend(
      () => http.get(Uri.parse('$baseUrl/ai/status/'), headers: _headers(auth: true)),
    );
    if (response.statusCode == 200) {
      return jsonDecode(response.body) as Map<String, dynamic>;
    }
    throw Exception(_extractErrorMessage(response, 'Failed to check AI status'));
  }

  static Future<PagedResult<AIConversationModel>> getAiConversations({
    bool isArchived = false,
    int page = 1,
    int pageSize = 30,
  }) async {
    final uri = Uri.parse(
      '$baseUrl/ai/conversations/?is_archived=$isArchived&page=$page&page_size=$pageSize',
    );
    final response = await _authorizedSend(() => http.get(uri, headers: _headers(auth: true)));
    if (response.statusCode == 200) {
      final decoded = jsonDecode(response.body);
      if (decoded is Map<String, dynamic>) {
        final raw = decoded['results'] as List? ?? [];
        final items = raw
            .whereType<Map<String, dynamic>>()
            .map(AIConversationModel.fromJson)
            .toList();
        return PagedResult<AIConversationModel>(
          count: decoded['count'] is int ? decoded['count'] : items.length,
          hasNext: decoded['next'] != null,
          hasPrevious: decoded['previous'] != null,
          results: items,
        );
      }
      final items = (decoded as List)
          .whereType<Map<String, dynamic>>()
          .map(AIConversationModel.fromJson)
          .toList();
      return PagedResult<AIConversationModel>(
        count: items.length,
        hasNext: false,
        hasPrevious: false,
        results: items,
      );
    }
    throw Exception(_extractErrorMessage(response, 'Failed to load AI conversations'));
  }

  static Future<AIConversationModel> createAiConversation({
    String title = 'Karigor AI Chat',
    String language = 'en',
  }) async {
    final response = await _authorizedSend(
      () => http.post(
        Uri.parse('$baseUrl/ai/conversations/'),
        headers: _headers(auth: true),
        body: jsonEncode({'title': title, 'language': language}),
      ),
    );
    if (response.statusCode == 201) {
      return AIConversationModel.fromJson(jsonDecode(response.body) as Map<String, dynamic>);
    }
    throw Exception(_extractErrorMessage(response, 'Failed to create AI conversation'));
  }

  static Future<AIConversationModel> archiveAiConversation(int id, {bool archived = true}) async {
    final action = archived ? 'archive' : 'unarchive';
    final response = await _authorizedSend(
      () => http.post(
        Uri.parse('$baseUrl/ai/conversations/$id/$action/'),
        headers: _headers(auth: true),
        body: jsonEncode({}),
      ),
    );
    if (response.statusCode == 200) {
      return AIConversationModel.fromJson(jsonDecode(response.body) as Map<String, dynamic>);
    }
    throw Exception(_extractErrorMessage(response, 'Failed to update AI conversation'));
  }

  static Future<void> deleteAiConversation(int id) async {
    final response = await _authorizedSend(
      () => http.delete(
        Uri.parse('$baseUrl/ai/conversations/$id/'),
        headers: _headers(auth: true),
      ),
    );
    if (response.statusCode != 204 && response.statusCode != 200) {
      throw Exception(_extractErrorMessage(response, 'Failed to delete AI conversation'));
    }
  }

  static Future<PagedResult<AIMessageModel>> getAiMessages(
    int conversationId, {
    int page = 1,
    int pageSize = 50,
  }) async {
    final uri = Uri.parse(
      '$baseUrl/ai/conversations/$conversationId/messages/?page=$page&page_size=$pageSize',
    );
    final response = await _authorizedSend(() => http.get(uri, headers: _headers(auth: true)));
    if (response.statusCode == 200) {
      final decoded = jsonDecode(response.body);
      if (decoded is Map<String, dynamic>) {
        final raw = decoded['results'] as List? ?? [];
        final items = raw
            .whereType<Map<String, dynamic>>()
            .map((e) => AIMessageModel.fromJson(e))
            .toList();
        return PagedResult<AIMessageModel>(
          count: decoded['count'] is int ? decoded['count'] : items.length,
          hasNext: decoded['next'] != null,
          hasPrevious: decoded['previous'] != null,
          results: items,
        );
      }
      final items = (decoded as List)
          .whereType<Map<String, dynamic>>()
          .map((e) => AIMessageModel.fromJson(e))
          .toList();
      return PagedResult<AIMessageModel>(
        count: items.length,
        hasNext: false,
        hasPrevious: false,
        results: items,
      );
    }
    throw Exception(_extractErrorMessage(response, 'Failed to load AI history'));
  }

  static Future<Map<String, dynamic>> sendAiPrompt({
    int? conversationId,
    required String content,
    String? language,
    double? lat,
    double? lng,
  }) async {
    final uri = conversationId != null
        ? Uri.parse('$baseUrl/ai/conversations/$conversationId/messages/')
        : Uri.parse('$baseUrl/ai/assist');

    final response = await _authorizedSend(
      () => http.post(
        uri,
        headers: _headers(auth: true),
        body: jsonEncode({
          'content': content.trim(),
          if (conversationId != null) 'conversation_id': conversationId,
          if (language != null) 'language': language,
          if (lat != null) 'lat': lat,
          if (lng != null) 'lng': lng,
        }),
      ),
      timeout: _aiTimeout,
    );
    if (response.statusCode == 201 || response.statusCode == 200) {
      return jsonDecode(response.body) as Map<String, dynamic>;
    }
    throw Exception(_extractErrorMessage(response, 'AI assistant request failed'));
  }

  static Future<Map<String, dynamic>> sendKarigorAiPrompt({
    int? conversationId,
    required String content,
    String? language,
  }) async {
    final response = await _authorizedSend(
      () => http.post(
        Uri.parse('$baseUrl/ai/karigor-assist/'),
        headers: _headers(auth: true),
        body: jsonEncode({
          'content': content.trim(),
          if (conversationId != null) 'conversation_id': conversationId,
          if (language != null) 'language': language,
        }),
      ),
      timeout: _aiTimeout,
    );
    if (response.statusCode == 201 || response.statusCode == 200) {
      return jsonDecode(response.body) as Map<String, dynamic>;
    }
    throw Exception(
      _extractErrorMessage(response, 'AI service request search failed'),
    );
  }

  // ─── JOBS (LEGACY WRAPPERS) ────────────────────────────────────────────────

  static Future<bool> sendJobRequest({
    required int seekerId,
    required int karigorId,
    required String description,
    required String location,
    required double amount,
  }) async {
    await sendDirectBookingRequest(
      karigorId: karigorId,
      description: description,
      location: location,
      amount: amount,
    );
    return true;
  }

  static Future<List<dynamic>> getJobsForKarigor(int karigorId) async {
    final response = await _authorizedSend(
      () => http.get(Uri.parse('$baseUrl/jobs/karigor/$karigorId'), headers: _headers(auth: true)),
    );
    if (response.statusCode == 200) {
      final decoded = jsonDecode(response.body);
      if (decoded is List) return decoded;
      if (decoded is Map && decoded['results'] is List) return decoded['results'] as List;
    }
    return [];
  }

  static Future<List<dynamic>> getJobsForSeeker(int seekerId) async {
    final response = await _authorizedSend(
      () => http.get(Uri.parse('$baseUrl/jobs/seeker/$seekerId'), headers: _headers(auth: true)),
    );
    if (response.statusCode == 200) {
      final decoded = jsonDecode(response.body);
      if (decoded is List) return decoded;
      if (decoded is Map && decoded['results'] is List) return decoded['results'] as List;
    }
    return [];
  }

  static Future<bool> updateJobStatus(int jobId, String status) async {
    final response = await _authorizedSend(
      () => http.put(
        Uri.parse('$baseUrl/jobs/$jobId/status'),
        headers: _headers(auth: true),
        body: jsonEncode({'status': status}),
      ),
    );
    return response.statusCode == 200;
  }
}
