import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:karigor_khoj/models/booking_model.dart';
import 'package:karigor_khoj/models/provider_model.dart';
import 'package:karigor_khoj/models/service_request_model.dart';
import 'package:karigor_khoj/screens/marketplace/service_request_form_screen.dart';
import 'package:karigor_khoj/services/app_translations.dart';
import 'package:karigor_khoj/services/auth_provider.dart';
import 'package:karigor_khoj/services/language_provider.dart';
import 'package:karigor_khoj/widgets/provider_card.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('ServiceRequestModel, ServiceApplicationModel, and BookingModel parse Phase 4 JSON', () {
    final sr = ServiceRequestModel.fromJson({
      'id': 42,
      'seeker': 10,
      'seeker_name': 'Rafi Seeker',
      'seeker_city': 'Dhaka',
      'seeker_area': 'Mirpur 10',
      'category': 3,
      'category_name_en': 'Plumber',
      'category_name_bn': 'প্লাম্বার',
      'required_skill': 5,
      'required_skill_name_en': 'Pipe Fitting',
      'required_skill_name_bn': 'পাইপ ফিটিং',
      'selected_karigor': 22,
      'selected_karigor_name': 'Master Jasim',
      'title': 'Kitchen sink leak',
      'description': 'Under-sink drain pipe leaking heavily.',
      'address': 'Road 4, Block C',
      'city': 'Dhaka',
      'area': 'Mirpur 10',
      'budget_amount': '1200.00',
      'status': 'booked',
      'is_archived': false,
      'applications_count': 3,
      'active_booking_id': 91,
    });

    expect(sr.id, 42);
    expect(sr.status, 'booked');
    expect(sr.selectedKarigorId, 22);
    expect(sr.budgetAmount, 1200.0);
    expect(sr.applicationsCount, 3);
    expect(sr.displayCategory(false), 'Plumber');
    expect(sr.displayCategory(true), 'প্লাম্বার');
    expect(sr.displayLocation, 'Road 4, Block C, Mirpur 10, Dhaka');

    final app = ServiceApplicationModel.fromJson({
      'id': 77,
      'service_request': 42,
      'karigor': 22,
      'karigor_name': 'Master Jasim',
      'karigor_title': 'Senior Pipe Engineer',
      'karigor_rating': 4.9,
      'karigor_is_verified': true,
      'proposed_amount': '1100.00',
      'message': 'Can fix within 2 hours',
      'estimated_duration': '2 hours',
      'status': 'accepted',
      'booking_id': 91,
    });

    expect(app.id, 77);
    expect(app.status, 'accepted');
    expect(app.proposedAmount, 1100.0);
    expect(app.karigorIsVerified, isTrue);

    final bk = BookingModel.fromJson({
      'id': 91,
      'application': 77,
      'service_request': 42,
      'service_request_title': 'Kitchen sink leak',
      'seeker': 10,
      'seeker_name': 'Rafi Seeker',
      'karigor': 22,
      'karigor_name': 'Master Jasim',
      'agreed_amount': '1100.00',
      'status': 'in_progress',
      'has_review': false,
    });

    expect(bk.id, 91);
    expect(bk.status, 'in_progress');
    expect(bk.agreedAmount, 1100.0);
    expect(bk.hasReview, isFalse);
  });

  test('AppTranslations translates Phase 4 statuses in English and Bangla', () {
    for (final s in ['open', 'pending', 'booked', 'in_progress', 'completed', 'cancelled', 'accepted', 'rejected']) {
      expect(AppTranslations.translateStatus(s, 'en').isNotEmpty, isTrue);
      expect(AppTranslations.translateStatus(s, 'bn').isNotEmpty, isTrue);
    }
    expect(AppTranslations.translateStatus('booked', 'en'), 'Booked');
    expect(AppTranslations.translateStatus('booked', 'bn'), 'বুকড');
    expect(AppTranslations.translateStatus('in_progress', 'en'), 'In Progress');
    expect(AppTranslations.get('karigor_id_label', 'en'), 'Karigor ID');
    expect(AppTranslations.get('karigor_id_label', 'bn'), 'কারিগর আইডি');
  });

  testWidgets('ProviderCard renders public Karigor info cleanly', (tester) async {
    final provider = ProviderModel.fromJson({
      'id': 5,
      'name': 'Kamal Painter',
      'display_name': 'Kamal',
      'professional_title': 'Interior & Exterior Specialist',
      'service_category': 'রং মিস্ত্রি',
      'rating': '4.70',
      'review_count': 15,
      'is_online': true,
      'is_verified': true,
      'hourly_rate': '450.00',
      'service_radius_km': '12.5',
      'city': 'Dhaka',
      'area': 'Dhanmondi',
    });

    expect(provider.displayName, 'Kamal');
    expect(provider.serviceRadiusKm, 12.5);

    var tapped = false;
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => LanguageProvider()),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: ProviderCard(
              provider: provider,
              onTap: () => tapped = true,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Kamal Painter'), findsOneWidget);
    expect(find.text('Interior & Exterior Specialist'), findsOneWidget);
    expect(find.text('Dhanmondi, Dhaka'), findsOneWidget);
    await tester.tap(find.byType(ProviderCard));
    expect(tapped, isTrue);
  });

  testWidgets('ServiceRequestFormScreen renders fields and validates empty submit', (tester) async {
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => LanguageProvider()),
          ChangeNotifierProvider(create: (_) => AuthProvider()),
        ],
        child: const MaterialApp(
          home: ServiceRequestFormScreen(),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('Post Service Request'), findsOneWidget);
    await tester.ensureVisible(find.text('Publish Request'));
    await tester.tap(find.text('Publish Request'));
    await tester.pump();

    expect(find.text('Please fill in title, description, and location.'), findsOneWidget);
  });
}
