import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:karigor_khoj/models/chat_model.dart';
import 'package:karigor_khoj/services/api_service.dart';
import 'package:karigor_khoj/services/app_translations.dart';
import 'package:karigor_khoj/services/auth_provider.dart';
import 'package:karigor_khoj/services/language_provider.dart';
import 'package:karigor_khoj/screens/chat/conversations_list_screen.dart';
import 'package:karigor_khoj/screens/karigor/karigor_ai_search_screen.dart';
import 'package:karigor_khoj/screens/seeker/karigor_ai_chat_screen.dart';
import 'package:karigor_khoj/theme/app_theme.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    ApiService.clearTokens();
  });

  test('ConversationModel, DirectMessageModel, AIConversationModel, and AIMessageModel parse JSON', () {
    final conv = ConversationModel.fromJson({
      'id': 11,
      'seeker': 1,
      'seeker_name': 'Rafi',
      'karigor': 2,
      'karigor_name': 'Jasim',
      'service_request': 45,
      'service_request_title': 'Pipe Leak',
      'last_message_text': 'Coming in 20 mins',
      'unread_count': 3,
    });

    expect(conv.id, 11);
    expect(conv.peerId(1), 2);
    expect(conv.peerName(1), 'Jasim');
    expect(conv.peerId(2), 1);
    expect(conv.peerName(2), 'Rafi');
    expect(conv.unreadCount, 3);
    expect(conv.serviceRequestTitle, 'Pipe Leak');

    final msg = DirectMessageModel.fromJson({
      'id': 99,
      'conversation': 11,
      'sender': 2,
      'sender_name': 'Jasim',
      'text': 'On the way',
      'client_message_id': 'cid-99',
      'is_read': true,
      'created_at': '2026-12-06T10:00:00Z',
    });

    expect(msg.id, 99);
    expect(msg.isRead, isTrue);
    expect(msg.clientMessageId, 'cid-99');

    final aiConv = AIConversationModel.fromJson({
      'id': 5,
      'title': 'Gas Line Check',
      'language': 'bn',
      'model_name': 'gemini-3.5-flash-lite',
      'is_archived': false,
      'last_message_preview': 'গ্যাসের গন্ধ পেলে...',
      'message_count': 2,
    });

    expect(aiConv.id, 5);
    expect(aiConv.language, 'bn');
    expect(aiConv.messageCount, 2);

    final aiMsg = AIMessageModel.fromJson({
      'id': 12,
      'conversation': 5,
      'sender_type': 'assistant',
      'content': 'Please turn off the stove valve immediately.',
      'detected_category_slug': 'gas',
      'safety_tip': 'Open all windows.',
      'model_used': 'gemini-3.5-flash-lite',
      'suggested_request_title': 'Gas Line Service Needed',
      'recommended_providers': [
        {
          'id': 2,
          'name': 'Jasim',
          'service_category': 'গ্যাস লাইন',
          'rating': '4.80',
          'review_count': 10,
          'is_online': true,
          'is_verified': true,
        }
      ],
      'matched_service_requests': [
        {
          'id': 72,
          'seeker': 1,
          'title': 'Gas line repair',
          'description': 'Repair a leaking gas line.',
          'status': 'open',
        }
      ],
    });

    expect(aiMsg.isUser, isFalse);
    expect(aiMsg.detectedCategorySlug, 'gas');
    expect(aiMsg.recommendedProviders.length, 1);
    expect(aiMsg.suggestedRequestTitle, 'Gas Line Service Needed');
    expect(aiMsg.matchedServiceRequests.single.id, 72);
  });

  test('ApiService.buildWebSocketUri converts base URL and attaches JWT token', () {
    ApiService.setTokens(access: 'jwt-abc-123');
    final uri = ApiService.buildWebSocketUri('/ws/conversations/7/');
    expect(uri, isNotNull);
    expect(uri!.scheme, 'ws');
    expect(uri.path, '/ws/conversations/7/');
    expect(uri.queryParameters['token'], 'jwt-abc-123');
  });

  test('AppTranslations includes Phase 5 English and Bangla messaging & AI keys', () {
    expect(AppTranslations.get('conversations_title', 'en'), 'Messages');
    expect(AppTranslations.get('conversations_title', 'bn'), 'মেসেজসমূহ');
    expect(AppTranslations.get('new_ai_chat', 'en'), 'New AI Chat');
    expect(AppTranslations.get('new_ai_chat', 'bn'), 'নতুন AI চ্যাট');
  });

  testWidgets('ConversationsListScreen and KarigorAiChatScreen render cleanly', (tester) async {
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => LanguageProvider()),
          ChangeNotifierProvider(create: (_) => AuthProvider()),
        ],
        child: const MaterialApp(
          home: ConversationsListScreen(),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Messages'), findsOneWidget);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => LanguageProvider()),
          ChangeNotifierProvider(create: (_) => AuthProvider()),
        ],
        child: const MaterialApp(
          home: KarigorAiChatScreen(),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Tell the AI Assistant your issue'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });

  testWidgets('Karigor AI search uses terracotta styling and request-search copy',
      (tester) async {
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => LanguageProvider()),
          ChangeNotifierProvider(create: (_) => AuthProvider()),
        ],
        child: const MaterialApp(
          home: KarigorAiSearchScreen(),
        ),
      ),
    );
    await tester.pump();

    final appBar = tester.widget<AppBar>(find.byType(AppBar));
    expect(appBar.backgroundColor, AppColors.terracotta);
    expect(find.text('AI Job Search'), findsOneWidget);
    expect(find.text('Show gas line requests near me'), findsOneWidget);
    expect(find.text('Gemini AI'), findsNothing);
    expect(find.byIcon(Icons.history_rounded), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });
}
