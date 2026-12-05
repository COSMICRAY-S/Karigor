import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../models/provider_model.dart';
import '../models/user_model.dart';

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
  final String? debugOtp;

  LoginOutcome({
    required this.status,
    this.session,
    this.email,
    this.message,
    this.debugOtp,
  });
}

class ApiService {
  static const String _envBaseUrl = String.fromEnvironment('API_BASE_URL');

  static String get baseUrl {
    if (_envBaseUrl.isNotEmpty) {
      return _envBaseUrl;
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

  static String? _accessToken;
  static String? _refreshToken;
  static Future<void> Function(String access, String refresh)? onTokensRefreshed;
  static VoidCallback? onSessionExpired;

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

  static Future<bool> _tryRefreshToken() async {
    if (_refreshToken == null || _refreshToken!.isEmpty) return false;
    try {
      final resp = await http.post(
        Uri.parse('$baseUrl/auth/refresh'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'refresh': _refreshToken}),
      );
      if (resp.statusCode == 200) {
        final data = jsonDecode(resp.body) as Map<String, dynamic>;
        final newAccess = data['access']?.toString();
        final newRefresh = data['refresh']?.toString() ?? _refreshToken!;
        if (newAccess != null && newAccess.isNotEmpty) {
          _accessToken = newAccess;
          _refreshToken = newRefresh;
          await onTokensRefreshed?.call(newAccess, newRefresh);
          return true;
        }
      }
    } catch (_) {}
    return false;
  }

  static Future<http.Response> _authorizedSend(
    Future<http.Response> Function() requestFn,
  ) async {
    var response = await requestFn();
    if (response.statusCode == 401 && await _tryRefreshToken()) {
      response = await requestFn();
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
    final response = await http.post(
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
    final response = await http.post(
      Uri.parse('$baseUrl/auth/verify-email'),
      headers: _headers(),
      body: jsonEncode({
        'email': email.trim(),
        'otp': otp.trim(),
        if (deviceId != null && deviceId.isNotEmpty) 'device_id': deviceId,
        if (deviceName != null && deviceName.isNotEmpty) 'device_name': deviceName,
        'platform': platform,
      }),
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
    final response = await http.post(
      Uri.parse('$baseUrl/auth/resend-otp'),
      headers: _headers(),
      body: jsonEncode({'email': email.trim(), 'purpose': purpose}),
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
    final response = await http.post(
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
    );

    final data = jsonDecode(response.body) as Map<String, dynamic>;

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
        debugOtp: data['debug_otp']?.toString(),
      );
    }
    if (response.statusCode == 403 && data['requires_email_verification'] == true) {
      return LoginOutcome(
        status: LoginStatus.requiresEmailVerification,
        email: data['email']?.toString(),
        message: data['message']?.toString(),
        debugOtp: data['debug_otp']?.toString(),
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
    final response = await http.post(
      Uri.parse('$baseUrl/auth/verify-device'),
      headers: _headers(),
      body: jsonEncode({
        'email': email.trim(),
        'otp': otp.trim(),
        'device_id': deviceId,
        if (deviceName != null && deviceName.isNotEmpty) 'device_name': deviceName,
        'platform': platform,
      }),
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
    final response = await http.post(
      Uri.parse('$baseUrl/auth/password-reset/request'),
      headers: _headers(),
      body: jsonEncode({'email': email.trim()}),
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
    final response = await http.post(
      Uri.parse('$baseUrl/auth/password-reset/confirm'),
      headers: _headers(),
      body: jsonEncode({
        'email': email.trim(),
        'otp': otp.trim(),
        'password': password,
        'confirm_password': confirmPassword,
      }),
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
    final response = await http.get(Uri.parse('$baseUrl/categories/?page_size=50'));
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
    final response = await http.get(Uri.parse(url));
    if (response.statusCode == 200) {
      final decoded = jsonDecode(response.body);
      final list = decoded is Map ? (decoded['results'] as List? ?? []) : (decoded as List);
      return List<Map<String, dynamic>>.from(list.whereType<Map<String, dynamic>>());
    }
    return [];
  }

  static Future<Map<String, dynamic>> updateUserLocation({
    required double latitude,
    required double longitude,
    String roleContext = 'shared',
    String address = '',
    String city = '',
    String area = '',
  }) async {
    final response = await _authorizedSend(
      () => http.post(
        Uri.parse('$baseUrl/locations/'),
        headers: _headers(auth: true),
        body: jsonEncode({
          'latitude': latitude,
          'longitude': longitude,
          'role_context': roleContext,
          'address': address,
          'city': city,
          'area': area,
        }),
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

  // ─── PROVIDERS ──────────────────────────────────────────────────────────────

  static Future<List<ProviderModel>> getProviders({
    String? category,
    double? lat,
    double? lng,
    double radius = 15.0,
  }) async {
    final queryParams = <String, String>{};
    if (category != null && category.trim().isNotEmpty && category != 'সব') {
      queryParams['category'] = category.trim();
    }
    if (lat != null) queryParams['lat'] = lat.toString();
    if (lng != null) queryParams['lng'] = lng.toString();
    if (lat != null && lng != null) queryParams['radius'] = radius.toString();

    final uri = Uri.parse('$baseUrl/providers').replace(queryParameters: queryParams);
    final response = await http.get(uri);

    if (response.statusCode == 200) {
      final decoded = jsonDecode(response.body);
      final list = decoded is Map ? (decoded['results'] as List? ?? []) : (decoded as List);
      return list.map((e) => ProviderModel.fromJson(e as Map<String, dynamic>)).toList();
    }
    throw Exception(_extractErrorMessage(response, 'Failed to load providers'));
  }

  static Future<ProviderModel?> getProviderById(int id) async {
    final response = await http.get(Uri.parse('$baseUrl/providers/$id'));
    if (response.statusCode == 200) {
      final decoded = jsonDecode(response.body);
      if (decoded is Map<String, dynamic>) {
        return ProviderModel.fromJson(decoded);
      }
    }
    return null;
  }

  static Future<List<dynamic>> getProviderReviews(int karigorId) async {
    final response = await http.get(Uri.parse('$baseUrl/providers/$karigorId/reviews'));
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

  // ─── JOBS ───────────────────────────────────────────────────────────────────

  static Future<bool> sendJobRequest({
    required int seekerId,
    required int karigorId,
    required String description,
    required String location,
    required double amount,
  }) async {
    final response = await _authorizedSend(
      () => http.post(
        Uri.parse('$baseUrl/jobs'),
        headers: _headers(auth: true),
        body: jsonEncode({
          'seeker_id': seekerId,
          'karigor_id': karigorId,
          'description': description,
          'location': location,
          'amount': amount,
        }),
      ),
    );
    return response.statusCode == 201;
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
