import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../models/booking_model.dart';
import '../../models/location_model.dart';
import '../../models/provider_model.dart';
import '../../models/service_request_model.dart';
import '../../services/api_service.dart';
import '../../services/auth_provider.dart';
import '../../services/karigor_repository.dart';
import '../../services/language_provider.dart';
import '../../services/location_helper.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_components.dart';
import '../../widgets/language_switch_button.dart';
import '../../widgets/profile_avatar.dart';
import '../../widgets/provider_card.dart';
import '../../widgets/service_cards.dart';
import '../chat/conversations_list_screen.dart';
import 'all_karigors_screen.dart';
import 'karigor_ai_chat_screen.dart';

class SeekerHomeScreen extends StatefulWidget {
  const SeekerHomeScreen({super.key});

  @override
  State<SeekerHomeScreen> createState() => _SeekerHomeScreenState();
}

class _SeekerHomeScreenState extends State<SeekerHomeScreen> {
  // 0: Home, 1: Explore, 2: Service Requests, 3: Bookings, 4: Messages, 5: Profile
  int _currentIndex = 0;
  final KarigorRepository _repo = KarigorRepository();

  double? _seekerLat;
  double? _seekerLng;
  String? _savedDivision;
  String? _savedDistrict;
  String? _savedUpazila;
  bool _isGettingLocation = false;
  String _locationDisplay = '';
  String _locationSub = '';

  List<ServiceRequestModel> _serviceRequests = [];
  List<DirectBookingRequestModel> _directRequests = [];
  List<BookingModel> _bookings = [];
  int _unreadMessages = 0;
  bool _isLoadingRequests = false;
  String? _requestsError;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _syncSavedLocationFromUser();
      _loadBackendData();
    });
  }

  void _syncSavedLocationFromUser() {
    final locMap = context.read<AuthProvider>().currentUser?.currentLocation;
    if (locMap == null) return;
    final loc = UserLocationModel.fromJson(locMap);
    if (!mounted) return;
    setState(() {
      _savedDivision = loc.division.isNotEmpty ? loc.division : null;
      _savedDistrict = loc.district.isNotEmpty ? loc.district : null;
      _savedUpazila = loc.upazila.isNotEmpty ? loc.upazila : null;
      _seekerLat = loc.latitude;
      _seekerLng = loc.longitude;
      _locationDisplay =
          loc.shortDisplay.isNotEmpty ? loc.shortDisplay : loc.fullDisplay;
      _locationSub = loc.hasCoordinates ? 'GPS' : '';
    });
  }

  Future<void> _loadBackendData() async {
    final auth = context.read<AuthProvider>();
    _syncSavedLocationFromUser();
    await _repo.fetchFromBackend(
      lat: _seekerLat,
      lng: _seekerLng,
      division: _savedDivision,
      district: _savedDistrict,
      upazila: _savedUpazila,
    );
    if (!auth.isLoggedIn || auth.currentUser == null) return;

    if (mounted) {
      setState(() {
        _isLoadingRequests = true;
        _requestsError = null;
      });
    }
    try {
      final srFuture = ApiService.getServiceRequests(
        mine: true,
        isArchived: false,
        pageSize: 30,
      );
      final brFuture = ApiService.getBookingRequests();
      final bkFuture = ApiService.getBookings();
      final unreadFuture = ApiService.getUnreadMessagesCount();

      final srRes = await srFuture;
      final brRes = await brFuture;
      final bkRes = await bkFuture;
      final unread = await unreadFuture;

      if (!mounted) return;
      setState(() {
        _serviceRequests = srRes.results;
        _directRequests =
            brRes.where((b) => b.seekerId == auth.currentUser!.id).toList();
        _bookings = bkRes;
        _unreadMessages = unread;
        _isLoadingRequests = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _requestsError = e.toString().replaceAll('Exception: ', '');
        _isLoadingRequests = false;
      });
    }
  }

  Future<void> _detectLocation() async {
    final auth = context.read<AuthProvider>();
    final lang = context.read<LanguageProvider>();
    final user = auth.currentUser;
    if (user == null) return;

    setState(() => _isGettingLocation = true);
    try {
      final candidate = await LocationHelper.autoDetectCandidate(lang);
      if (!mounted) return;
      setState(() => _isGettingLocation = false);

      final decision =
          await LocationHelper.showConfirmLocationDialog(context, lang, candidate);
      if (!mounted) return;

      if (decision == DetectedLocationDecision.confirm) {
        await ApiService.updateUserLocation(
          division: candidate.division,
          district: candidate.district,
          upazila: candidate.upazila,
          city: candidate.district,
          area: candidate.area,
          address: candidate.address,
          latitude: candidate.latitude,
          longitude: candidate.longitude,
          roleContext: user.role,
          locationSource: 'gps',
        );
        await auth.refreshUser();
        _syncSavedLocationFromUser();
        await _repo.fetchFromBackend(
          lat: candidate.latitude,
          lng: candidate.longitude,
          division: candidate.division.isNotEmpty ? candidate.division : null,
          district: candidate.district.isNotEmpty ? candidate.district : null,
          upazila: candidate.upazila.isNotEmpty ? candidate.upazila : null,
        );
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(lang.t('location_saved_msg')),
              backgroundColor: AppColors.success,
            ),
          );
        }
      } else if (decision == DetectedLocationDecision.editManually) {
        await Navigator.pushNamed(context, '/location-settings');
        await _loadBackendData();
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _isGettingLocation = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.toString().replaceAll('Exception: ', '')),
          backgroundColor: AppColors.danger,
        ),
      );
    }
  }

  Future<void> _confirmLogout(AuthProvider auth, LanguageProvider lang) async {
    final confirmed = await showAppConfirmDialog(
      context,
      title: lang.t('logout'),
      message: lang.t('logout_confirm_msg'),
      cancelLabel: lang.t('cancel'),
      confirmLabel: lang.t('logout'),
      isDestructive: true,
    );
    if (confirmed) {
      await auth.logout();
      if (mounted) {
        Navigator.pushNamedAndRemoveUntil(context, '/role-select', (r) => false);
      }
    }
  }

  Widget _buildHomeTab(AuthProvider auth) {
    final lang = context.watch<LanguageProvider>();
    final user = auth.currentUser;
    final userName = user?.name.isNotEmpty == true ? user!.name : 'Guest';
    final nearby = _repo.allProviders.take(4).toList();
    final recentBookings = _bookings.take(2).toList();

    return RefreshIndicator(
      color: AppColors.slate,
      onRefresh: _loadBackendData,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: ResponsiveContentFrame(
          maxWidth: 900,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Location selector strip
              AppSurfaceCard(
                onTap: () async {
                  await Navigator.pushNamed(context, '/location-settings');
                  await _loadBackendData();
                },
                backgroundColor: _locationDisplay.isEmpty
                    ? AppColors.warningSoft
                    : AppColors.sageBg,
                borderColor: _locationDisplay.isEmpty
                    ? AppColors.warning.withValues(alpha: 0.35)
                    : AppColors.slateLight.withValues(alpha: 0.25),
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.md + 2,
                  vertical: AppSpacing.md,
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.location_on_rounded,
                      size: 20,
                      color: _locationDisplay.isEmpty
                          ? AppColors.warning
                          : AppColors.slate,
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _locationDisplay.isNotEmpty
                                ? _locationDisplay
                                : lang.t('no_location_warning'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTextStyles.body.copyWith(
                              fontWeight: FontWeight.w600,
                              fontSize: 13.5,
                            ),
                          ),
                          if (_locationDisplay.isEmpty)
                            Text(
                              lang.t('no_location_warning_sub'),
                              style: AppTextStyles.caption,
                            ),
                        ],
                      ),
                    ),
                    if (_locationSub.isNotEmpty) ...[
                      AppStatusBadge(
                        label: _locationSub,
                        color: AppColors.slate,
                        backgroundColor: AppColors.panel,
                      ),
                      const SizedBox(width: AppSpacing.sm),
                    ],
                    const Icon(
                      Icons.edit_location_alt_outlined,
                      size: 18,
                      color: AppColors.slate,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.md),

              // Search bar
              AppSurfaceCard(
                onTap: () => Navigator.pushNamed(context, '/search'),
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.md + 2,
                  vertical: AppSpacing.md + 1,
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.search_rounded,
                      color: AppColors.slate,
                      size: 20,
                    ),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(
                      child: Text(
                        lang.t('search_karigor_hint'),
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.bodyMuted.copyWith(fontSize: 13.5),
                      ),
                    ),
                    const Icon(
                      Icons.tune_rounded,
                      color: AppColors.inkMuted,
                      size: 18,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.lg),

              // Primary CTA + AI Assistant cards
              LayoutBuilder(
                builder: (context, constraints) {
                  final wide = constraints.maxWidth >= 620;
                  final postCard = _buildPostRequestBanner(lang);
                  final aiCard = _buildAiAssistantBanner(lang);
                  if (wide) {
                    return Row(
                      children: [
                        Expanded(child: postCard),
                        const SizedBox(width: AppSpacing.md),
                        Expanded(child: aiCard),
                      ],
                    );
                  }
                  return Column(
                    children: [
                      postCard,
                      const SizedBox(height: AppSpacing.md),
                      aiCard,
                    ],
                  );
                },
              ),
              const SizedBox(height: AppSpacing.xl),

              // Quick Status Strip (Requests / Bookings / Messages)
              AppSectionHeader(
                title: lang.t('quick_actions_title'),
                icon: Icons.bolt_rounded,
              ),
              const SizedBox(height: AppSpacing.sm),
              Row(
                children: [
                  Expanded(
                    child: _buildStatShortcut(
                      icon: Icons.assignment_outlined,
                      count: '${_serviceRequests.length}',
                      label: lang.t('nav_requests'),
                      color: AppColors.slate,
                      onTap: () => setState(() => _currentIndex = 2),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: _buildStatShortcut(
                      icon: Icons.event_available_outlined,
                      count: '${_bookings.length}',
                      label: lang.t('nav_bookings'),
                      color: AppColors.slate,
                      onTap: () => setState(() => _currentIndex = 3),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: _buildStatShortcut(
                      icon: Icons.chat_bubble_outline_rounded,
                      count: '$_unreadMessages',
                      label: lang.t('nav_chat'),
                      color: AppColors.info,
                      onTap: () => setState(() => _currentIndex = 4),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.xl),

              // Popular Categories
              AppSectionHeader(
                title: lang.t('popular_services'),
                actionLabel: lang.t('view_all'),
                onAction: () => setState(() => _currentIndex = 1),
              ),
              const SizedBox(height: AppSpacing.md),
              Row(
                children: [
                  Expanded(
                    child: _buildCategoryTile(
                      Icons.electrical_services_rounded,
                      lang.t('cat_electrician'),
                      'electrician',
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: _buildCategoryTile(
                      Icons.local_fire_department_rounded,
                      lang.t('cat_gas'),
                      'gas',
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: _buildCategoryTile(
                      Icons.plumbing_rounded,
                      lang.t('cat_plumber'),
                      'plumber',
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: _buildCategoryTile(
                      Icons.carpenter_rounded,
                      lang.t('cat_carpenter'),
                      'carpenter',
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.xxl),

              // Recent Bookings Preview (real backend data)
              if (recentBookings.isNotEmpty) ...[
                AppSectionHeader(
                  title: lang.t('recent_bookings_title'),
                  actionLabel: lang.t('view_all'),
                  onAction: () => setState(() => _currentIndex = 3),
                ),
                const SizedBox(height: AppSpacing.sm),
                ...recentBookings.map(
                  (bk) => Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                    child: BookingSummaryCard(
                      booking: bk,
                      isSeeker: true,
                      lang: lang,
                      onTap: () async {
                        await Navigator.pushNamed(
                          context,
                          '/booking-detail',
                          arguments: bk.id,
                        );
                        _loadBackendData();
                      },
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),
              ],

              // Nearby Karigors
              AppSectionHeader(
                title: lang.t('nearby_karigors'),
                actionLabel: lang.t('view_all'),
                onAction: () => setState(() => _currentIndex = 1),
              ),
              const SizedBox(height: AppSpacing.sm),
              if (_repo.isLoading)
                const AppLoadingState()
              else if (_repo.lastError != null && nearby.isEmpty)
                AppErrorState(
                  message: _repo.lastError!,
                  retryLabel: lang.t('retry'),
                  onRetry: _loadBackendData,
                )
              else if (nearby.isEmpty)
                AppEmptyState(
                  icon: Icons.person_search_outlined,
                  title: lang.t('no_karigors_found'),
                  actionLabel: lang.t('browse_marketplace'),
                  onAction: () => setState(() => _currentIndex = 1),
                )
              else
                ...nearby.map(
                  (ProviderModel k) => Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.md),
                    child: ProviderCard(
                      provider: k,
                      onTap: () => Navigator.pushNamed(
                        context,
                        '/provider-detail',
                        arguments: k.id,
                      ),
                    ),
                  ),
                ),
              if (_repo.allProviders.isNotEmpty)
                Align(
                  alignment: Alignment.centerRight,
                  child: Text(
                    userName,
                    style: AppTextStyles.caption.copyWith(color: Colors.transparent),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPostRequestBanner(LanguageProvider lang) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: AppColors.slate,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        boxShadow: AppTheme.softShadow,
      ),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.2),
              borderRadius: BorderRadius.circular(AppRadius.md),
            ),
            child: const Icon(Icons.add_task_rounded, color: Colors.white),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  lang.t('post_request_title'),
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  lang.t('post_request_sub'),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white70, fontSize: 12),
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.white,
              foregroundColor: AppColors.slate,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            ),
            onPressed: () async {
              final created =
                  await Navigator.pushNamed(context, '/service-request-create');
              if (created == true) {
                await _loadBackendData();
                if (mounted) setState(() => _currentIndex = 2);
              }
            },
            child: Text(lang.t('post_btn')),
          ),
        ],
      ),
    );
  }

  Widget _buildAiAssistantBanner(LanguageProvider lang) {
    return InkWell(
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const KarigorAiChatScreen()),
        );
      },
      borderRadius: BorderRadius.circular(AppRadius.lg),
      child: Container(
        padding: const EdgeInsets.all(AppSpacing.lg),
        decoration: BoxDecoration(
          gradient: AppColors.terracottaGradient,
          borderRadius: BorderRadius.circular(AppRadius.lg),
          boxShadow: AppTheme.softShadow,
        ),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(AppRadius.md),
              ),
              alignment: Alignment.center,
              child: const Icon(
                Icons.auto_awesome_rounded,
                color: Colors.white,
                size: 22,
              ),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    lang.t('ai_banner_title'),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    lang.t('ai_banner_subtitle'),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white70, fontSize: 12),
                  ),
                ],
              ),
            ),
            const Icon(
              Icons.chevron_right_rounded,
              color: Colors.white70,
              size: 20,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatShortcut({
    required IconData icon,
    required String count,
    required String label,
    required Color color,
    required VoidCallback onTap,
  }) {
    return AppSurfaceCard(
      onTap: onTap,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.md,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 17, color: color),
              const Spacer(),
              Text(
                count,
                style: AppTextStyles.h2.copyWith(color: color),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyles.caption.copyWith(fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }

  Widget _buildCategoryTile(IconData icon, String label, String catSlug) {
    return AppSurfaceCard(
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => AllKarigorsScreen(
              initialCategory: catSlug,
              title: label,
            ),
          ),
        );
      },
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.xs,
        vertical: AppSpacing.md,
      ),
      child: Column(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: AppColors.terracottaSoft,
              borderRadius: BorderRadius.circular(AppRadius.md),
            ),
            child: Icon(icon, color: AppColors.terracotta, size: 22),
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: AppTextStyles.caption.copyWith(
              color: AppColors.ink,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRequestsTab() {
    final lang = context.watch<LanguageProvider>();

    if (_isLoadingRequests) {
      return const AppLoadingState();
    }
    if (_requestsError != null) {
      return AppErrorState(
        message: _requestsError!,
        retryLabel: lang.t('retry'),
        onRetry: _loadBackendData,
      );
    }

    return RefreshIndicator(
      color: AppColors.slate,
      onRefresh: _loadBackendData,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: ResponsiveContentFrame(
          maxWidth: 820,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.sm,
                children: [
                  ElevatedButton.icon(
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: Text(lang.t('post_request_title')),
                    onPressed: () async {
                      final created = await Navigator.pushNamed(
                        context,
                        '/service-request-create',
                      );
                      if (created == true) _loadBackendData();
                    },
                  ),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.event_available_outlined, size: 18),
                    label: Text('${lang.t('nav_bookings')} (${_bookings.length})'),
                    onPressed: () => setState(() => _currentIndex = 3),
                  ),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.history_rounded, size: 18),
                    label: Text(lang.t('nav_history')),
                    onPressed: () async {
                      await Navigator.pushNamed(context, '/request-history');
                      _loadBackendData();
                    },
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.xl),
              AppSectionHeader(
                title: '${lang.t('my_requests_title')} (${_serviceRequests.length})',
                icon: Icons.assignment_outlined,
              ),
              const SizedBox(height: AppSpacing.sm),
              if (_serviceRequests.isEmpty)
                AppEmptyState(
                  icon: Icons.assignment_outlined,
                  title: lang.t('no_requests_found'),
                  subtitle: lang.t('no_requests_sub'),
                  actionLabel: lang.t('post_request_title'),
                  onAction: () async {
                    final created = await Navigator.pushNamed(
                      context,
                      '/service-request-create',
                    );
                    if (created == true) _loadBackendData();
                  },
                )
              else
                ..._serviceRequests.map(
                  (sr) => Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.md),
                    child: ServiceRequestSummaryCard(
                      request: sr,
                      lang: lang,
                      onTap: () async {
                        await Navigator.pushNamed(
                          context,
                          '/service-request-detail',
                          arguments: sr.id,
                        );
                        _loadBackendData();
                      },
                    ),
                  ),
                ),
              if (_directRequests.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.lg),
                AppSectionHeader(
                  title:
                      '${lang.t('direct_requests_title')} (${_directRequests.length})',
                  icon: Icons.send_outlined,
                ),
                const SizedBox(height: AppSpacing.sm),
                ..._directRequests.map(
                  (dr) => Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.md),
                    child: AppSurfaceCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  dr.karigorName,
                                  style: AppTextStyles.h3,
                                ),
                              ),
                              AppStatusBadge.fromStatus(dr.status, lang),
                            ],
                          ),
                          const SizedBox(height: AppSpacing.xs),
                          Text(dr.description, style: AppTextStyles.bodyMuted),
                          const SizedBox(height: AppSpacing.sm),
                          Row(
                            children: [
                              const Icon(
                                Icons.location_on_outlined,
                                size: 14,
                                color: AppColors.inkSoft,
                              ),
                              const SizedBox(width: 4),
                              Expanded(
                                child: Text(
                                  '${dr.location} · ৳${dr.amount.toInt()}',
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTextStyles.caption,
                                ),
                              ),
                              if (dr.status == 'pending')
                                TextButton(
                                  onPressed: () async {
                                    await ApiService.transitionDirectBookingRequest(
                                      dr.id,
                                      'cancel',
                                    );
                                    _loadBackendData();
                                  },
                                  child: Text(
                                    lang.t('cancel'),
                                    style: const TextStyle(color: AppColors.danger),
                                  ),
                                ),
                              if (dr.bookingId != null)
                                TextButton(
                                  onPressed: () => Navigator.pushNamed(
                                    context,
                                    '/booking-detail',
                                    arguments: dr.bookingId,
                                  ),
                                  child: Text(lang.t('booking_details_title')),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBookingsTab() {
    final lang = context.watch<LanguageProvider>();

    if (_isLoadingRequests) {
      return const AppLoadingState();
    }
    if (_requestsError != null) {
      return AppErrorState(
        message: _requestsError!,
        retryLabel: lang.t('retry'),
        onRetry: _loadBackendData,
      );
    }

    return RefreshIndicator(
      color: AppColors.slate,
      onRefresh: _loadBackendData,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: ResponsiveContentFrame(
          maxWidth: 820,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AppSectionHeader(
                title: '${lang.t('my_bookings_title')} (${_bookings.length})',
                actionLabel: lang.t('nav_history'),
                onAction: () async {
                  await Navigator.pushNamed(context, '/request-history');
                  _loadBackendData();
                },
              ),
              const SizedBox(height: AppSpacing.md),
              if (_bookings.isEmpty)
                AppEmptyState(
                  icon: Icons.event_available_outlined,
                  title: lang.t('no_bookings_yet'),
                  subtitle: lang.t('no_bookings_sub'),
                  actionLabel: lang.t('browse_marketplace'),
                  onAction: () => setState(() => _currentIndex = 1),
                )
              else
                ..._bookings.map(
                  (bk) => Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.md),
                    child: BookingSummaryCard(
                      booking: bk,
                      isSeeker: true,
                      lang: lang,
                      onTap: () async {
                        await Navigator.pushNamed(
                          context,
                          '/booking-detail',
                          arguments: bk.id,
                        );
                        _loadBackendData();
                      },
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildProfileTab(AuthProvider auth) {
    final lang = context.watch<LanguageProvider>();
    final user = auth.currentUser;
    final name = user?.name.isNotEmpty == true ? user!.name : 'Guest';

    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: ResponsiveContentFrame(
        maxWidth: 720,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AppSurfaceCard(
              child: Row(
                children: [
                  ProfileAvatar(
                    imageUrl: user?.primaryAvatarUrl,
                    name: name,
                    size: 60,
                    borderRadius: 30,
                    fallbackGradient: AppColors.slateGradient,
                  ),
                  const SizedBox(width: AppSpacing.md + 2),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(name, style: AppTextStyles.h2),
                        const SizedBox(height: 2),
                        Text(user?.email ?? '', style: AppTextStyles.bodyMuted),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(
                      Icons.edit_outlined,
                      color: AppColors.slate,
                    ),
                    tooltip: lang.t('edit_profile_title'),
                    onPressed: () =>
                        Navigator.pushNamed(context, '/edit-profile').then(
                      (_) => _loadBackendData(),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            ElevatedButton.icon(
              icon: const Icon(Icons.edit_outlined, size: 18),
              label: Text(lang.t('edit_profile_title')),
              onPressed: () => Navigator.pushNamed(context, '/edit-profile').then(
                (_) => _loadBackendData(),
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            AppSurfaceCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AppSectionHeader(
                    title: lang.t('your_location'),
                    icon: Icons.location_on_outlined,
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    _locationDisplay.isNotEmpty
                        ? _locationDisplay
                        : lang.t('no_saved_location'),
                    style: AppTextStyles.body.copyWith(fontWeight: FontWeight.w600),
                  ),
                  if (_locationSub.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    AppStatusBadge(
                      label: lang.t('gps_saved_badge'),
                      color: AppColors.slate,
                      backgroundColor: AppColors.sageBg,
                    ),
                  ],
                  const SizedBox(height: AppSpacing.md),
                  Wrap(
                    spacing: AppSpacing.sm,
                    runSpacing: AppSpacing.sm,
                    children: [
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.slate,
                        ),
                        icon: _isGettingLocation
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  color: Colors.white,
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.my_location_rounded, size: 18),
                        label: Text(lang.t('auto_detect_btn')),
                        onPressed: _isGettingLocation ? null : _detectLocation,
                      ),
                      OutlinedButton.icon(
                        onPressed: () async {
                          await Navigator.pushNamed(context, '/location-settings');
                          await _loadBackendData();
                        },
                        icon: const Icon(Icons.edit_location_alt_outlined, size: 18),
                        label: Text(lang.t('location_settings_title')),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            AppSurfaceCard(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  ListTile(
                    leading: const Icon(
                      Icons.auto_awesome_outlined,
                      color: AppColors.slate,
                    ),
                    title: Text(lang.t('nav_ai_chat')),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => Navigator.pushNamed(context, '/ai-chat'),
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.history_rounded, color: AppColors.slate),
                    title: Text(lang.t('request_history_title')),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => Navigator.pushNamed(context, '/request-history'),
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.language_rounded),
                    title: Text(lang.t('language')),
                    trailing: const LanguageSwitchButton(isDark: false),
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.settings_outlined),
                    title: Text(lang.t('settings')),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => Navigator.pushNamed(context, '/settings'),
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.logout_rounded, color: AppColors.danger),
                    title: Text(
                      lang.t('logout'),
                      style: const TextStyle(
                        color: AppColors.danger,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    onTap: () => _confirmLogout(auth, lang),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _titleForIndex(LanguageProvider lang, String userName) {
    switch (_currentIndex) {
      case 0:
        return '${lang.t('welcome_greeting')}, $userName';
      case 1:
        return lang.t('marketplace_title');
      case 2:
        return lang.t('my_requests_title');
      case 3:
        return lang.t('my_bookings_title');
      case 4:
        return lang.t('conversations_title');
      default:
        return lang.t('profile_title');
    }
  }

  int _phoneNavIndex() {
    switch (_currentIndex) {
      case 0:
        return 0;
      case 1:
        return 1;
      case 2:
      case 3:
        return 2;
      case 4:
        return 3;
      default:
        return 4;
    }
  }

  void _onPhoneNavSelect(int idx) {
    const map = [0, 1, 2, 4, 5];
    setState(() => _currentIndex = map[idx]);
  }

  Widget _buildDrawer(LanguageProvider lang, AuthProvider auth) {
    final user = auth.currentUser;
    final name = user?.name.isNotEmpty == true ? user!.name : 'Guest';

    return NavigationDrawer(
      selectedIndex: _currentIndex,
      onDestinationSelected: (idx) {
        Navigator.pop(context);
        setState(() => _currentIndex = idx);
      },
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.xl,
            AppSpacing.xl,
            AppSpacing.lg,
            AppSpacing.md,
          ),
          child: Row(
            children: [
              ProfileAvatar(
                imageUrl: user?.primaryAvatarUrl,
                name: name,
                size: 44,
                borderRadius: 22,
                fallbackGradient: AppColors.slateGradient,
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.h3,
                    ),
                    Text(
                      lang.t('app_name'),
                      style: AppTextStyles.caption,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const Divider(),
        NavigationDrawerDestination(
          icon: const Icon(Icons.home_outlined),
          selectedIcon: const Icon(Icons.home_rounded),
          label: Text(lang.t('nav_home')),
        ),
        NavigationDrawerDestination(
          icon: const Icon(Icons.explore_outlined),
          selectedIcon: const Icon(Icons.explore_rounded),
          label: Text(lang.t('nav_explore')),
        ),
        NavigationDrawerDestination(
          icon: const Icon(Icons.assignment_outlined),
          selectedIcon: const Icon(Icons.assignment_rounded),
          label: Text(lang.t('nav_requests')),
        ),
        NavigationDrawerDestination(
          icon: const Icon(Icons.event_available_outlined),
          selectedIcon: const Icon(Icons.event_available_rounded),
          label: Text(lang.t('nav_bookings')),
        ),
        NavigationDrawerDestination(
          icon: Badge(
            isLabelVisible: _unreadMessages > 0,
            label: Text('$_unreadMessages'),
            child: const Icon(Icons.chat_bubble_outline_rounded),
          ),
          selectedIcon: Badge(
            isLabelVisible: _unreadMessages > 0,
            label: Text('$_unreadMessages'),
            child: const Icon(Icons.chat_bubble_rounded),
          ),
          label: Text(lang.t('nav_chat')),
        ),
        NavigationDrawerDestination(
          icon: const Icon(Icons.person_outline_rounded),
          selectedIcon: const Icon(Icons.person_rounded),
          label: Text(lang.t('nav_profile')),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final lang = context.watch<LanguageProvider>();
    final user = auth.currentUser;
    final userName = user?.name.isNotEmpty == true ? user!.name : 'Guest';
    final isWide = MediaQuery.sizeOf(context).width >= 720;

    return ListenableBuilder(
      listenable: _repo,
      builder: (context, _) {
        final body = IndexedStack(
          index: _currentIndex,
          children: [
            _buildHomeTab(auth),
            const AllKarigorsScreen(embedded: true),
            _buildRequestsTab(),
            _buildBookingsTab(),
            const ConversationsListScreen(embedded: true),
            _buildProfileTab(auth),
          ],
        );

        return Scaffold(
          backgroundColor: AppColors.clayBg,
          drawer: isWide ? null : _buildDrawer(lang, auth),
          appBar: AppBar(
            backgroundColor: AppColors.slateDark,
            foregroundColor: Colors.white,
            elevation: 0,
            leading: _currentIndex == 0
                ? (isWide
                    ? null
                    : Builder(
                        builder: (ctx) => IconButton(
                          icon: const Icon(Icons.menu_rounded),
                          tooltip: lang.t('menu_tooltip'),
                          onPressed: () => Scaffold.of(ctx).openDrawer(),
                        ),
                      ))
                : IconButton(
                    icon: const Icon(Icons.arrow_back_rounded),
                    tooltip: lang.t('back'),
                    onPressed: () => setState(() => _currentIndex = 0),
                  ),
            title: Text(
              _titleForIndex(lang, userName),
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Colors.white),
            ),
            actions: [
              IconButton(
                icon: const Icon(
                  Icons.auto_awesome_outlined,
                  color: Colors.white,
                ),
                tooltip: lang.t('nav_ai_chat'),
                onPressed: () => Navigator.pushNamed(context, '/ai-chat'),
              ),
              const Center(child: LanguageSwitchButton(isDark: true)),
              const SizedBox(width: AppSpacing.xs),
              Padding(
                padding: const EdgeInsets.only(right: AppSpacing.md),
                child: InkWell(
                  borderRadius: BorderRadius.circular(18),
                  onTap: () => setState(() => _currentIndex = 5),
                  child: ProfileAvatar(
                    imageUrl: user?.primaryAvatarUrl,
                    name: userName,
                    size: 34,
                    borderRadius: 17,
                    fallbackGradient: AppColors.slateGradient,
                  ),
                ),
              ),
            ],
          ),
          body: SafeArea(
            child: isWide
                ? Row(
                    children: [
                      NavigationRail(
                        selectedIndex: _currentIndex,
                        backgroundColor: AppColors.panel,
                        labelType: NavigationRailLabelType.all,
                        selectedIconTheme: const IconThemeData(
                          color: AppColors.slate,
                        ),
                        indicatorColor: AppColors.sageBg,
                        onDestinationSelected: (i) =>
                            setState(() => _currentIndex = i),
                        destinations: [
                          NavigationRailDestination(
                            icon: const Icon(Icons.home_outlined),
                            selectedIcon: const Icon(Icons.home_rounded),
                            label: Text(lang.t('nav_home')),
                          ),
                          NavigationRailDestination(
                            icon: const Icon(Icons.explore_outlined),
                            selectedIcon: const Icon(Icons.explore_rounded),
                            label: Text(lang.t('nav_explore')),
                          ),
                          NavigationRailDestination(
                            icon: const Icon(Icons.assignment_outlined),
                            selectedIcon: const Icon(Icons.assignment_rounded),
                            label: Text(lang.t('nav_requests')),
                          ),
                          NavigationRailDestination(
                            icon: const Icon(Icons.event_available_outlined),
                            selectedIcon:
                                const Icon(Icons.event_available_rounded),
                            label: Text(lang.t('nav_bookings')),
                          ),
                          NavigationRailDestination(
                            icon: Badge(
                              isLabelVisible: _unreadMessages > 0,
                              label: Text('$_unreadMessages'),
                              child: const Icon(Icons.chat_bubble_outline_rounded),
                            ),
                            selectedIcon: Badge(
                              isLabelVisible: _unreadMessages > 0,
                              label: Text('$_unreadMessages'),
                              child: const Icon(Icons.chat_bubble_rounded),
                            ),
                            label: Text(lang.t('nav_chat')),
                          ),
                          NavigationRailDestination(
                            icon: const Icon(Icons.person_outline_rounded),
                            selectedIcon: const Icon(Icons.person_rounded),
                            label: Text(lang.t('nav_profile')),
                          ),
                        ],
                      ),
                      const VerticalDivider(width: 1),
                      Expanded(child: body),
                    ],
                  )
                : body,
          ),
          bottomNavigationBar: isWide
              ? null
              : NavigationBarTheme(
                  data: NavigationBarThemeData(
                    backgroundColor: AppColors.slateDark,
                    indicatorColor: AppColors.sageBg,
                    surfaceTintColor: Colors.transparent,
                    labelTextStyle: WidgetStateProperty.resolveWith((states) {
                      final selected = states.contains(WidgetState.selected);
                      return TextStyle(
                        fontSize: 11.5,
                        fontWeight:
                            selected ? FontWeight.w700 : FontWeight.w500,
                        color: selected
                            ? Colors.white
                            : Colors.white.withValues(alpha: 0.72),
                        fontFamily: AppTextStyles.bodyFont,
                      );
                    }),
                    iconTheme: WidgetStateProperty.resolveWith((states) {
                      final selected = states.contains(WidgetState.selected);
                      return IconThemeData(
                        color: selected
                            ? AppColors.slateDark
                            : Colors.white.withValues(alpha: 0.72),
                        size: 22,
                      );
                    }),
                  ),
                  child: NavigationBar(
                    backgroundColor: AppColors.slateDark,
                    indicatorColor: AppColors.sageBg,
                    selectedIndex: _phoneNavIndex(),
                    onDestinationSelected: _onPhoneNavSelect,
                    destinations: [
                      NavigationDestination(
                        icon: const Icon(Icons.home_outlined),
                        selectedIcon: const Icon(Icons.home_rounded),
                        label: lang.t('nav_home'),
                      ),
                      NavigationDestination(
                        icon: const Icon(Icons.explore_outlined),
                        selectedIcon: const Icon(Icons.explore_rounded),
                        label: lang.t('nav_explore'),
                      ),
                      NavigationDestination(
                        icon: const Icon(Icons.assignment_outlined),
                        selectedIcon: const Icon(Icons.assignment_rounded),
                        label: lang.t('nav_requests'),
                      ),
                      NavigationDestination(
                        icon: Badge(
                          isLabelVisible: _unreadMessages > 0,
                          label: Text('$_unreadMessages'),
                          child: const Icon(Icons.chat_bubble_outline_rounded),
                        ),
                        selectedIcon: Badge(
                          isLabelVisible: _unreadMessages > 0,
                          label: Text('$_unreadMessages'),
                          child: const Icon(Icons.chat_bubble_rounded),
                        ),
                        label: lang.t('nav_chat'),
                      ),
                      NavigationDestination(
                        icon: const Icon(Icons.person_outline_rounded),
                        selectedIcon: const Icon(Icons.person_rounded),
                        label: lang.t('nav_profile'),
                      ),
                    ],
                  ),
                ),
        );
      },
    );
  }
}
