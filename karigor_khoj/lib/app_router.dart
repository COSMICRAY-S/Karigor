import 'package:flutter/material.dart';
import 'models/service_request_model.dart';
import 'screens/splash_screen.dart';
import 'screens/role_select_screen.dart';
import 'screens/auth/login_screen.dart';
import 'screens/auth/register_screen.dart';
import 'screens/auth/forgot_password_screen.dart';
import 'screens/seeker/seeker_home_screen.dart';
import 'screens/seeker/search_screen.dart';
import 'screens/seeker/provider_detail_screen.dart';
import 'screens/seeker/all_karigors_screen.dart';
import 'screens/seeker/karigor_ai_chat_screen.dart';
import 'screens/chat/conversations_list_screen.dart';
import 'screens/karigor/karigor_home_screen.dart';
import 'screens/karigor/karigor_ai_search_screen.dart';
import 'screens/karigor/karigor_profile_screen.dart';
import 'screens/marketplace/booking_detail_screen.dart';
import 'screens/marketplace/request_history_screen.dart';
import 'screens/marketplace/service_request_detail_screen.dart';
import 'screens/marketplace/service_request_form_screen.dart';
import 'screens/profile/edit_profile_screen.dart';
import 'screens/profile/profile_screen.dart';
import 'screens/location/location_settings_screen.dart';
import 'screens/settings_screen.dart';

class AppRouter {
  static Route<dynamic> generateRoute(RouteSettings settings) {
    switch (settings.name) {
      case '/splash':
        return MaterialPageRoute(builder: (_) => const SplashScreen());
      case '/role-select':
        return MaterialPageRoute(builder: (_) => const RoleSelectScreen());
      case '/login':
        final role = settings.arguments as String? ?? 'seeker';
        return MaterialPageRoute(builder: (_) => LoginScreen(role: role));
      case '/forgot-password':
        final role = settings.arguments as String? ?? 'seeker';
        return MaterialPageRoute(
            builder: (_) => ForgotPasswordScreen(role: role));
      case '/register':
        final role = settings.arguments as String? ?? 'seeker';
        return MaterialPageRoute(builder: (_) => RegisterScreen(role: role));
      case '/settings':
        final role = settings.arguments as String?;
        return MaterialPageRoute(builder: (_) => SettingsScreen(role: role));
      case '/location-settings':
        return MaterialPageRoute(
            builder: (_) => const LocationSettingsScreen());
      case '/seeker-home':
        return MaterialPageRoute(builder: (_) => const SeekerHomeScreen());
      case '/search':
        return MaterialPageRoute(builder: (_) => const SearchScreen());
      case '/all-karigors':
      case '/marketplace':
        final cat = settings.arguments as String?;
        return MaterialPageRoute(
            builder: (_) => AllKarigorsScreen(initialCategory: cat));
      case '/ai-chat':
        final aiConvId = settings.arguments as int?;
        return MaterialPageRoute(
            builder: (_) =>
                KarigorAiChatScreen(initialConversationId: aiConvId));
      case '/conversations':
        return MaterialPageRoute(
            builder: (_) => const ConversationsListScreen());
      case '/provider-detail':
        final providerId = settings.arguments as int? ?? 0;
        return MaterialPageRoute(
            builder: (_) => ProviderDetailScreen(providerId: providerId));
      case '/service-request-create':
        return MaterialPageRoute(
            builder: (_) => const ServiceRequestFormScreen());
      case '/service-request-edit':
        final existing = settings.arguments as ServiceRequestModel?;
        return MaterialPageRoute(
            builder: (_) => ServiceRequestFormScreen(existing: existing));
      case '/service-request-detail':
        final srId = settings.arguments as int? ?? 0;
        return MaterialPageRoute(
            builder: (_) => ServiceRequestDetailScreen(requestId: srId));
      case '/booking-detail':
        final bkId = settings.arguments as int? ?? 0;
        return MaterialPageRoute(
            builder: (_) => BookingDetailScreen(bookingId: bkId));
      case '/request-history':
        return MaterialPageRoute(builder: (_) => const RequestHistoryScreen());
      case '/karigor-home':
        return MaterialPageRoute(builder: (_) => const KarigorHomeScreen());
      case '/karigor-ai':
        return MaterialPageRoute(builder: (_) => const KarigorAiSearchScreen());
      case '/karigor-profile':
        return MaterialPageRoute(builder: (_) => const KarigorProfileScreen());
      case '/profile':
        return MaterialPageRoute(builder: (_) => const ProfileScreen());
      case '/edit-profile':
        return MaterialPageRoute(builder: (_) => const EditProfileScreen());
      default:
        return MaterialPageRoute(
          builder: (_) => Scaffold(
            body: Center(
              child: Text('Route not found: ${settings.name}'),
            ),
          ),
        );
    }
  }
}
