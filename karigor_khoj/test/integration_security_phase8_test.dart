import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:karigor_khoj/app_router.dart';
import 'package:karigor_khoj/services/api_service.dart';
import 'package:karigor_khoj/services/auth_provider.dart';
import 'package:karigor_khoj/services/language_provider.dart';
import 'package:karigor_khoj/widgets/app_components.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _RealHttpOverrides extends HttpOverrides {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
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
