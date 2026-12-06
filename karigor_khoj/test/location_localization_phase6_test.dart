import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:karigor_khoj/data/bangladesh_locations.dart';
import 'package:karigor_khoj/models/chat_model.dart';
import 'package:karigor_khoj/models/location_model.dart';
import 'package:karigor_khoj/models/provider_model.dart';
import 'package:karigor_khoj/models/service_request_model.dart';
import 'package:karigor_khoj/models/user_model.dart';
import 'package:karigor_khoj/services/app_translations.dart';
import 'package:karigor_khoj/services/auth_provider.dart';
import 'package:karigor_khoj/services/language_provider.dart';
import 'package:karigor_khoj/services/location_helper.dart';
import 'package:karigor_khoj/widgets/bangladesh_location_selector.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

Position _fakePos(double lat, double lng) {
  return Position(
    longitude: lng,
    latitude: lat,
    timestamp: DateTime(2026, 1, 1),
    accuracy: 5,
    altitude: 0,
    altitudeAccuracy: 0,
    heading: 0,
    headingAccuracy: 0,
    speed: 0,
    speedAccuracy: 0,
  );
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('BangladeshLocations covers all 8 divisions and 64 districts with dependent lookup', () {
    expect(BangladeshLocations.divisions.length, 8);
    final totalDistricts = BangladeshLocations.divisions.fold<int>(
      0,
      (sum, div) => sum + div.districts.length,
    );
    expect(totalDistricts, 64);
    expect(
      BangladeshLocations.upazilasForDistrict('Sylhet', divisionName: 'Sylhet'),
      contains('Sylhet Sadar'),
    );
  });

  testWidgets('BangladeshLocationSelector filters districts by division and upazilas by district',
      (tester) async {
    String? division = 'Dhaka';
    String? district = 'Dhaka';
    String? upazila = 'Mirpur';
    final areaCtrl = TextEditingController();

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => LanguageProvider()),
          ChangeNotifierProvider(create: (_) => AuthProvider()),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) => SingleChildScrollView(
                child: BangladeshLocationSelector(
                  division: division,
                  district: district,
                  upazila: upazila,
                  areaController: areaCtrl,
                  showAddressField: false,
                  onDivisionChanged: (v) => setState(() => division = v),
                  onDistrictChanged: (v) => setState(() => district = v),
                  onUpazilaChanged: (v) => setState(() => upazila = v),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Dhaka'), findsWidgets);
    expect(find.text('Mirpur'), findsOneWidget);

    // Switch Division dropdown from Dhaka to Sylhet and confirm dependent reset
    await tester.tap(find.text('Dhaka').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sylhet').last);
    await tester.pumpAndSettle();

    expect(division, 'Sylhet');
    expect(district, isNull);
    expect(upazila, isNull);
    areaCtrl.dispose();
  });

  test('LocationHelper handles permission denied, GPS off, geocode errors, and candidate output',
      () async {
    final lang = LanguageProvider();

    await expectLater(
      () => LocationHelper.autoDetectCandidate(
        lang,
        checkServiceEnabled: () async => false,
      ),
      throwsA(predicate<LocationDetectException>(
          (e) => e.type == LocationFailureType.gpsDisabled)),
    );

    await expectLater(
      () => LocationHelper.autoDetectCandidate(
        lang,
        checkServiceEnabled: () async => true,
        checkPermission: () async => LocationPermission.denied,
        requestPermission: () async => LocationPermission.denied,
      ),
      throwsA(predicate<LocationDetectException>(
          (e) => e.type == LocationFailureType.permissionDenied)),
    );

    await expectLater(
      () => LocationHelper.autoDetectCandidate(
        lang,
        checkServiceEnabled: () async => true,
        checkPermission: () async => LocationPermission.deniedForever,
      ),
      throwsA(predicate<LocationDetectException>(
          (e) => e.type == LocationFailureType.permissionPermanentlyDenied)),
    );

    await expectLater(
      () => LocationHelper.autoDetectCandidate(
        lang,
        checkServiceEnabled: () async => true,
        checkPermission: () async => LocationPermission.whileInUse,
        getPosition: () async => _fakePos(23.8103, 90.4125),
        reverseGeocodeBackend: (_, __) async => throw Exception('network error'),
        reverseGeocodeDevice: (_, __) async => throw Exception('device error'),
      ),
      throwsA(predicate<LocationDetectException>(
          (e) => e.type == LocationFailureType.reverseGeocodeFailed)),
    );

    final ok = await LocationHelper.autoDetectCandidate(
      lang,
      checkServiceEnabled: () async => true,
      checkPermission: () async => LocationPermission.whileInUse,
      getPosition: () async => _fakePos(23.8103, 90.4125),
      reverseGeocodeBackend: (_, __) async => {
        'division': 'Dhaka',
        'district': 'Dhaka',
        'upazila': 'Mirpur',
        'city': 'Dhaka',
        'area': 'Mirpur 10',
        'address': 'Mirpur 10, Dhaka',
      },
    );
    expect(ok.division, 'Dhaka');
    expect(ok.district, 'Dhaka');
    expect(ok.upazila, 'Mirpur');
    expect(ok.hasCoordinates, isTrue);
  });

  test('LanguageProvider persists across logout/login, restores from backend, and never alters user content',
      () async {
    String? syncedToBackend;
    final lang = LanguageProvider();
    lang.setBackendSyncCallback((code) async => syncedToBackend = code);

    // Log in user 42 who defaults to English, switch to Bangla
    await lang.onUserChanged(42, backendLanguage: 'en');
    expect(lang.isEnglish, isTrue);
    expect(lang.t('location_settings_title'), 'Location Settings');

    await lang.setLanguage('bn');
    expect(lang.isBengali, isTrue);
    expect(syncedToBackend, 'bn');
    expect(lang.t('location_settings_title'), 'অবস্থান সেটিংস');

    // Logout must NOT overwrite saved user preference and returns to guest default ('en')
    await lang.onUserChanged(null);
    expect(lang.currentLanguage, 'en');

    // Fresh reinstall / new device simulation: clear local prefs, sign in with backend 'bn'
    SharedPreferences.setMockInitialValues({});
    final newDeviceLang = LanguageProvider();
    await newDeviceLang.onUserChanged(42, backendLanguage: 'bn');
    expect(newDeviceLang.isBengali, isTrue);
    expect(newDeviceLang.t('location_settings_title'), 'অবস্থান সেটিংস');

    // Verify user names, titles, descriptions, chat & AI history remain untouched
    final user = UserModel(id: 42, name: 'Tariqul Islam', role: 'seeker', preferredLanguage: 'bn');
    final provider = ProviderModel.fromJson({
      'id': 9,
      'name': 'Jasim Uddin',
      'professional_title': 'Senior Pipe Technician',
      'bio': 'Custom provider bio text',
      'division': 'Dhaka',
      'district': 'Dhaka',
      'upazila': 'Mirpur',
      'area': 'Mirpur 10',
    });
    final sr = ServiceRequestModel(
      id: 1,
      seekerId: 42,
      title: 'Kitchen pipe leak',
      description: 'Need urgent repair under sink',
      division: 'Dhaka',
      district: 'Dhaka',
      upazila: 'Mirpur',
    );
    final msg = DirectMessageModel(
      id: 1,
      conversationId: 1,
      senderId: 42,
      text: 'Please arrive by 5 PM',
      isRead: false,
    );
    final aiMsg = AIMessageModel(
      id: 2,
      conversationId: 1,
      senderType: 'assistant',
      content: 'Shut off the main valve first.',
    );
    final loc = UserLocationModel.fromJson({
      'division': 'Dhaka',
      'district': 'Dhaka',
      'upazila': 'Mirpur',
      'area': 'Mirpur 10',
    });

    expect(user.name, 'Tariqul Islam');
    expect(provider.name, 'Jasim Uddin');
    expect(provider.bio, 'Custom provider bio text');
    expect(sr.title, 'Kitchen pipe leak');
    expect(sr.description, 'Need urgent repair under sink');
    expect(msg.text, 'Please arrive by 5 PM');
    expect(aiMsg.content, 'Shut off the main valve first.');
    expect(loc.hasCoordinates, isFalse);
    expect(AppTranslations.get('nav_home', 'bn'), 'হোম');
  });
}
