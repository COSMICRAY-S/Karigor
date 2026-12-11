import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:karigor_khoj/app_router.dart';
import 'package:karigor_khoj/models/user_model.dart';
import 'package:karigor_khoj/screens/auth/login_screen.dart';
import 'package:karigor_khoj/screens/auth/register_screen.dart';
import 'package:karigor_khoj/services/api_service.dart';
import 'package:karigor_khoj/services/auth_provider.dart';
import 'package:karigor_khoj/services/language_provider.dart';
import 'package:karigor_khoj/widgets/app_components.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _RealHttpOverrides extends HttpOverrides {}

class _DirectAuthProvider extends AuthProvider {
  final UserModel _user = UserModel(
    id: 42,
    name: 'Demo User',
    email: 'demo@example.com',
    role: 'seeker',
    isEmailVerified: true,
  );

  @override
  UserModel? get currentUser => _user;

  @override
  Future<LoginOutcome?> login(
    String identifier,
    String password, {
    String? role,
  }) async {
    return LoginOutcome(
      status: LoginStatus.authenticated,
      session: AuthSessionResult(
        user: _user,
        accessToken: 'demo-access',
        refreshToken: 'demo-refresh',
      ),
    );
  }

  @override
  Future<bool> register({
    required String name,
    required String email,
    required String password,
    required String confirmPassword,
    required String role,
  }) async {
    return true;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    ApiService.clearTokens();
    ApiService.onTokensRefreshed = null;
    ApiService.onSessionExpired = null;
    ApiService.baseUrlOverride = null;
  });

  test('ApiService single-flight 401 refresh deduplicates concurrent refreshes and avoids false logout',
      () async {
    await HttpOverrides.runWithHttpOverrides(() async {
      var refreshCalls = 0;
      var expiredCalls = 0;

      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(server.close);
      ApiService.baseUrlOverride = 'http://127.0.0.1:${server.port}/api';
      ApiService.setTokens(access: 'expired-acc', refresh: 'valid-ref-1');
      ApiService.onSessionExpired = () => expiredCalls++;

      server.listen((req) async {
        final path = req.uri.path;
        if (path == '/api/auth/refresh') {
          refreshCalls++;
          final body = await utf8.decoder.bind(req).join();
          final decoded = jsonDecode(body) as Map<String, dynamic>;
          if (decoded['refresh'] == 'valid-ref-1') {
            await Future<void>.delayed(const Duration(milliseconds: 30));
            req.response
              ..statusCode = 200
              ..headers.contentType = ContentType.json
              ..write(jsonEncode({'access': 'fresh-acc-2', 'refresh': 'fresh-ref-2'}));
          } else {
            req.response.statusCode = 401;
          }
          await req.response.close();
          return;
        }

        if (path == '/api/auth/me') {
          final authHeader = req.headers.value(HttpHeaders.authorizationHeader);
          if (authHeader == 'Bearer fresh-acc-2') {
            req.response
              ..statusCode = 200
              ..headers.contentType = ContentType.json
              ..write(jsonEncode({
                'id': 5,
                'name': 'Rafi Integration',
                'email': 'rafi@example.com',
                'role': 'seeker',
                'preferred_language': 'en',
              }));
          } else {
            req.response.statusCode = 401;
          }
          await req.response.close();
          return;
        }

        if (path == '/api/conversations/unread-count/') {
          final authHeader = req.headers.value(HttpHeaders.authorizationHeader);
          if (authHeader == 'Bearer fresh-acc-2') {
            req.response
              ..statusCode = 200
              ..headers.contentType = ContentType.json
              ..write(jsonEncode({'unread_count': 3}));
          } else {
            req.response.statusCode = 401;
          }
          await req.response.close();
          return;
        }

        req.response.statusCode = 404;
        await req.response.close();
      });

      final results = await Future.wait([
        ApiService.getMe(),
        ApiService.getUnreadMessagesCount(),
        ApiService.getMe(),
        ApiService.getUnreadMessagesCount(),
      ]);

      expect(refreshCalls, 1);
      expect(expiredCalls, 0);
      expect((results[0] as dynamic).name, 'Rafi Integration');
      expect(results[1], 3);
      expect(results[3], 3);
    }, _RealHttpOverrides());
  });

  test('ApiService login handles non-JSON gateway errors safely without FormatException', () async {
    await HttpOverrides.runWithHttpOverrides(() async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(server.close);
      ApiService.baseUrlOverride = 'http://127.0.0.1:${server.port}/api';

      server.listen((req) async {
        req.response
          ..statusCode = 502
          ..headers.contentType = ContentType.html
          ..write('<html><body>Bad Gateway</body></html>');
        await req.response.close();
      });

      await expectLater(
        () => ApiService.login(
          identifier: 'test@example.com',
          password: 'password123',
          deviceId: 'dev-1',
        ),
        throwsA(predicate<Exception>((e) => e.toString().contains('Login failed (502)'))),
      );
    }, _RealHttpOverrides());
  });

  test('direct registration, new-device login, and restored session need no OTP', () async {
    await HttpOverrides.runWithHttpOverrides(() async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(server.close);
      ApiService.baseUrlOverride = 'http://127.0.0.1:${server.port}/api';

      final user = {
        'id': 42,
        'name': 'Demo User',
        'email': 'demo@example.com',
        'role': 'seeker',
        'preferred_language': 'en',
        'is_email_verified': true,
        'has_seeker_profile': true,
      };

      server.listen((request) async {
        final path = request.uri.path;
        if (path == '/api/auth/register') {
          final body = jsonDecode(await utf8.decoder.bind(request).join())
              as Map<String, dynamic>;
          expect(body['email'], 'demo@example.com');
          expect(body['password'], 'secret123');
          request.response
            ..statusCode = 201
            ..headers.contentType = ContentType.json
            ..write(jsonEncode({
              'user': user,
              'access': 'demo-access',
              'refresh': 'demo-refresh',
              'requires_verification': false,
            }));
        } else if (path == '/api/auth/login') {
          final body = jsonDecode(await utf8.decoder.bind(request).join())
              as Map<String, dynamic>;
          expect(body['identifier'], 'demo@example.com');
          expect(body['password'], 'secret123');
          expect(body['device_id'], isNotEmpty);
          request.response
            ..statusCode = 200
            ..headers.contentType = ContentType.json
            ..write(jsonEncode({
              'user': user,
              'access': 'demo-access',
              'refresh': 'demo-refresh',
            }));
        } else if (path == '/api/auth/me') {
          expect(
            request.headers.value(HttpHeaders.authorizationHeader),
            'Bearer demo-access',
          );
          request.response
            ..statusCode = 200
            ..headers.contentType = ContentType.json
            ..write(jsonEncode(user));
        } else {
          request.response.statusCode = 404;
        }
        await request.response.close();
      });

      final auth = AuthProvider();
      expect(
        await auth.register(
          name: 'Demo User',
          email: 'demo@example.com',
          password: 'secret123',
          confirmPassword: 'secret123',
          role: 'seeker',
        ),
        isTrue,
      );
      expect(auth.currentUser?.email, 'demo@example.com');
      expect(auth.pendingEmail, isNull);

      final restoredAuth = AuthProvider();
      await restoredAuth.loadSavedUser();
      expect(restoredAuth.currentUser?.email, 'demo@example.com');

      final login = await restoredAuth.login(
        'demo@example.com',
        'secret123',
        role: 'seeker',
      );
      expect(login?.status, LoginStatus.authenticated);
      expect(restoredAuth.currentUser?.email, 'demo@example.com');
    }, _RealHttpOverrides());
  });

  testWidgets('direct login response navigates straight to home', (tester) async {
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => LanguageProvider()),
          ChangeNotifierProvider<AuthProvider>(
            create: (_) => _DirectAuthProvider(),
          ),
        ],
        child: MaterialApp(
          home: const LoginScreen(role: 'seeker'),
          onGenerateRoute: (settings) => MaterialPageRoute<void>(
            builder: (_) => const Scaffold(body: Text('Seeker Home')),
          ),
        ),
      ),
    );
    await tester.enterText(find.byType(TextField).at(0), 'demo@example.com');
    await tester.enterText(find.byType(TextField).at(1), 'secret123');
    await tester.tap(find.byType(ElevatedButton).first);
    await tester.pumpAndSettle();

    expect(find.text('Seeker Home'), findsOneWidget);
    expect(find.textContaining('Verify Your Email'), findsNothing);
    expect(find.textContaining('New Device Verification'), findsNothing);
  });

  testWidgets('direct registration response navigates straight to home', (tester) async {
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => LanguageProvider()),
          ChangeNotifierProvider<AuthProvider>(
            create: (_) => _DirectAuthProvider(),
          ),
        ],
        child: MaterialApp(
          home: const RegisterScreen(role: 'seeker'),
          onGenerateRoute: (settings) => MaterialPageRoute<void>(
            builder: (_) => const Scaffold(body: Text('Seeker Home')),
          ),
        ),
      ),
    );
    await tester.enterText(find.byType(TextField).at(0), 'Demo User');
    await tester.enterText(find.byType(TextField).at(1), 'demo@example.com');
    await tester.enterText(find.byType(TextField).at(2), 'secret123');
    await tester.enterText(find.byType(TextField).at(3), 'secret123');
    await tester.tap(find.byType(ElevatedButton).first);
    await tester.pumpAndSettle();

    expect(find.text('Seeker Home'), findsOneWidget);
    expect(find.textContaining('Verify Your Email'), findsNothing);
  });

  testWidgets('AppRouter handles unknown route safely without crashing', (tester) async {
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => LanguageProvider()),
          ChangeNotifierProvider(create: (_) => AuthProvider()),
        ],
        child: const MaterialApp(
          onGenerateRoute: AppRouter.generateRoute,
          initialRoute: '/non-existent-route',
        ),
      ),
    );
    await tester.pump();
    expect(find.textContaining('Route not found'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('showAppConfirmDialog returns true on confirm and false on cancel', (tester) async {
    bool? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (ctx) => Scaffold(
            body: ElevatedButton(
              onPressed: () async {
                result = await showAppConfirmDialog(
                  ctx,
                  title: 'Confirm Action',
                  message: 'Proceed?',
                  cancelLabel: 'Cancel',
                  confirmLabel: 'Confirm',
                  isDestructive: true,
                );
              },
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(result, isFalse);

    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Confirm'));
    await tester.pumpAndSettle();
    expect(result, isTrue);
  });

  test('ApiService normalizes trailing slashes and converts https to wss URIs', () {
    ApiService.baseUrlOverride = 'https://api.example.com/api/';
    ApiService.setTokens(access: 'jwt-prod-token');
    expect(ApiService.baseUrl, 'https://api.example.com/api');
    final ws = ApiService.buildWebSocketUri('/ws/inbox/');
    expect(ws, isNotNull);
    expect(ws!.scheme, 'wss');
    expect(ws.host, 'api.example.com');
    expect(ws.path, '/ws/inbox/');
    expect(ws.queryParameters['token'], 'jwt-prod-token');
  });
}
