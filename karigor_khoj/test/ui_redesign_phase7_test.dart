import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:karigor_khoj/models/service_request_model.dart';
import 'package:karigor_khoj/screens/auth/login_screen.dart';
import 'package:karigor_khoj/screens/karigor/karigor_home_screen.dart';
import 'package:karigor_khoj/screens/role_select_screen.dart';
import 'package:karigor_khoj/screens/seeker/seeker_home_screen.dart';
import 'package:karigor_khoj/screens/settings_screen.dart';
import 'package:karigor_khoj/services/api_service.dart';
import 'package:karigor_khoj/services/auth_provider.dart';
import 'package:karigor_khoj/services/language_provider.dart';
import 'package:karigor_khoj/theme/app_theme.dart';
import 'package:karigor_khoj/widgets/app_components.dart';
import 'package:karigor_khoj/widgets/service_cards.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    ApiService.clearTokens();
  });

  test('Role themes apply the matching section color', () {
    final seekerTheme = AppTheme.themeForRole('seeker');
    final karigorTheme = AppTheme.themeForRole('karigor');

    expect(seekerTheme.colorScheme.primary, AppColors.slate);
    expect(seekerTheme.colorScheme.primaryContainer, AppColors.sageBg);
    expect(karigorTheme.colorScheme.primary, AppColors.terracotta);
    expect(karigorTheme.colorScheme.primaryContainer, AppColors.terracottaSoft);
  });

  Widget wrapWithProviders(Widget child, {LanguageProvider? langProvider}) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => langProvider ?? LanguageProvider()),
        ChangeNotifierProvider(create: (_) => AuthProvider()),
      ],
      child: MaterialApp(
        theme: AppTheme.lightTheme,
        home: child,
      ),
    );
  }

  testWidgets('Reusable components render cleanly in English and Bangla', (tester) async {
    final lang = LanguageProvider();
    var retried = false;

    final sr = ServiceRequestModel.fromJson({
      'id': 1,
      'seeker': 10,
      'title': 'Water pump leak',
      'description': 'Pump pipe is dripping',
      'city': 'Dhaka',
      'area': 'Mirpur',
      'budget_amount': '850.00',
      'status': 'open',
      'applications_count': 2,
    });

    await tester.pumpWidget(
      wrapWithProviders(
        Consumer<LanguageProvider>(
          builder: (_, watchedLang, __) => Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Column(
                children: [
                  AppStatusBadge.fromStatus('booked', watchedLang),
                  const SizedBox(height: AppSpacing.sm),
                  ServiceRequestSummaryCard(
                    request: sr,
                    lang: watchedLang,
                    onTap: () {},
                  ),
                  const AppEmptyState(
                    icon: Icons.inbox_outlined,
                    title: 'Nothing here',
                    subtitle: 'Create your first item',
                  ),
                  AppErrorState(
                    message: 'Network error',
                    retryLabel: 'Retry',
                    onRetry: () => retried = true,
                  ),
                ],
              ),
            ),
          ),
        ),
        langProvider: lang,
      ),
    );
    await tester.pump();

    expect(find.text('BOOKED'), findsOneWidget);
    expect(find.text('Water pump leak'), findsOneWidget);
    expect(find.text('Nothing here'), findsOneWidget);

    await tester.ensureVisible(find.text('Retry'));
    await tester.tap(find.text('Retry'));
    expect(retried, isTrue);

    await lang.setLanguage('bn');
    await tester.pump();
    expect(find.text('বুকড'), findsOneWidget);
  });

  testWidgets('RoleSelectScreen and LoginScreen fit 320dp phone and 900dp tablet without overflow',
      (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(wrapWithProviders(const RoleSelectScreen()));
    await tester.pump();
    expect(find.byType(RoleSelectScreen), findsOneWidget);
    expect(tester.takeException(), isNull);

    tester.view.physicalSize = const Size(900, 800);
    await tester.pumpWidget(wrapWithProviders(const LoginScreen(role: 'karigor')));
    await tester.pump();
    expect(find.byType(LoginScreen), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('SeekerHomeScreen adapts NavigationBar vs NavigationRail and switches language',
      (tester) async {
    final lang = LanguageProvider();
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(wrapWithProviders(const SeekerHomeScreen(), langProvider: lang));
    await tester.pump();
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.byType(NavigationRail), findsNothing);
    expect(find.text('Home'), findsOneWidget);
    expect(find.text('Explore'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // Switch to Bangla
    await lang.setLanguage('bn');
    await tester.pump();
    expect(find.text('হোম'), findsOneWidget);
    expect(find.text('খুঁজুন'), findsOneWidget);

    // Switch to tablet width -> NavigationRail
    tester.view.physicalSize = const Size(900, 800);
    await tester.pumpWidget(wrapWithProviders(const SeekerHomeScreen(), langProvider: lang));
    await tester.pump();
    expect(find.byType(NavigationRail), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('KarigorHomeScreen adapts NavigationBar vs NavigationRail cleanly', (tester) async {
    final lang = LanguageProvider();
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(wrapWithProviders(const KarigorHomeScreen(), langProvider: lang));
    await tester.pump();
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.text('Dashboard'), findsOneWidget);
    expect(find.text('Find Jobs'), findsOneWidget);
    expect(find.text('Bookings'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await lang.setLanguage('bn');
    await tester.pump();
    expect(find.text('ড্যাশবোর্ড'), findsOneWidget);
    expect(find.text('কাজ খুঁজুন'), findsOneWidget);
    expect(find.text('বুকিং'), findsOneWidget);

    tester.view.physicalSize = const Size(900, 800);
    await tester.pumpWidget(wrapWithProviders(const KarigorHomeScreen(), langProvider: lang));
    await tester.pump();
    expect(find.byType(NavigationRail), findsOneWidget);
    expect(find.text('আমার সেবা'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('SettingsScreen renders sections in EN and BN without overflow', (tester) async {
    final lang = LanguageProvider();
    tester.view.physicalSize = const Size(360, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(wrapWithProviders(const SettingsScreen(), langProvider: lang));
    await tester.pump();
    expect(find.text('App Settings'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await lang.setLanguage('bn');
    await tester.pump();
    expect(find.text('অ্যাপ সেটিংস'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
