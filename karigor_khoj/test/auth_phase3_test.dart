import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:karigor_khoj/models/provider_model.dart';
import 'package:karigor_khoj/models/user_model.dart';
import 'package:karigor_khoj/screens/auth/otp_verification_screen.dart';
import 'package:karigor_khoj/screens/auth/register_screen.dart';
import 'package:karigor_khoj/services/auth_provider.dart';
import 'package:karigor_khoj/services/language_provider.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('UserModel and ProviderModel parse Phase 3 fields cleanly', () {
    final user = UserModel.fromJson({
      'id': 7,
      'name': 'Rafi Hasan',
      'email': 'rafi@example.com',
      'phone': '01712345678',
      'role': 'seeker',
      'is_email_verified': true,
      'has_seeker_profile': true,
      'has_karigor_profile': false,
      'primary_avatar_url': 'http://localhost:8000/media/avatar.png',
    }, token: 'acc-1', refreshToken: 'ref-1');

    expect(user.isEmailVerified, isTrue);
    expect(user.hasSeekerProfile, isTrue);
    expect(user.primaryAvatarUrl, 'http://localhost:8000/media/avatar.png');
    expect(user.token, 'acc-1');
    expect(user.refreshToken, 'ref-1');

    final provider = ProviderModel.fromJson({
      'id': 9,
      'name': 'Jasim',
      'professional_title': 'Master Plumber',
      'service_category': 'প্লাম্বার',
      'rating': '4.85',
      'review_count': 12,
      'is_online': true,
      'is_verified': true,
      'experience_years': 6,
      'hourly_rate': '500.00',
      'portfolio_images': [
        {'id': 1, 'image_url': 'http://localhost:8000/media/p1.png', 'caption': 'Sink'}
      ],
    });

    expect(provider.professionalTitle, 'Master Plumber');
    expect(provider.experienceYears, 6);
    expect(provider.hourlyRate, 500.0);
    expect(provider.portfolioImages.length, 1);
  });

  testWidgets('RegisterScreen validates mismatched passwords', (tester) async {
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => LanguageProvider()),
          ChangeNotifierProvider(create: (_) => AuthProvider()),
        ],
        child: const MaterialApp(
          home: RegisterScreen(role: 'seeker'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final fields = find.byType(TextField);
    expect(fields, findsNWidgets(4));

    await tester.enterText(fields.at(0), 'Test User');
    await tester.enterText(fields.at(1), 'test@example.com');
    await tester.enterText(fields.at(2), 'secret123');
    await tester.enterText(fields.at(3), 'different');

    await tester.tap(find.byType(ElevatedButton));
    await tester.pump();

    expect(find.text('Passwords do not match'), findsOneWidget);
  });

  testWidgets('OtpVerificationScreen renders email and resend countdown', (tester) async {
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => LanguageProvider()),
          ChangeNotifierProvider(create: (_) => AuthProvider()),
        ],
        child: const MaterialApp(
          home: OtpVerificationScreen(
            email: 'user@example.com',
            purpose: 'email_verification',
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.textContaining('user@example.com'), findsOneWidget);
    expect(find.textContaining('Resend available in'), findsOneWidget);
  });
}
