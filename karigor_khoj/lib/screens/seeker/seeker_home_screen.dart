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
import '../../widgets/language_switch_button.dart';
import '../../widgets/profile_avatar.dart';
import '../../widgets/provider_card.dart';
import 'all_karigors_screen.dart';
import 'karigor_ai_chat_screen.dart';

class SeekerHomeScreen extends StatefulWidget {
  const SeekerHomeScreen({super.key});

  @override
  State<SeekerHomeScreen> createState() => _SeekerHomeScreenState();
}

class _SeekerHomeScreenState extends State<SeekerHomeScreen> {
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
      _locationDisplay = loc.shortDisplay.isNotEmpty ? loc.shortDisplay : loc.fullDisplay;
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
      final srFuture = ApiService.getServiceRequests(mine: true, isArchived: false, pageSize: 30);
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
        _directRequests = brRes.where((b) => b.seekerId == auth.currentUser!.id).toList();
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

      final decision = await LocationHelper.showConfirmLocationDialog(context, lang, candidate);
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

  Widget _buildHomeTab(AuthProvider auth) {
    final lang = context.watch<LanguageProvider>();
    final user = auth.currentUser;
    final userName = user?.name.isNotEmpty == true ? user!.name : 'Guest';
    final nearby = _repo.allProviders.take(4).toList();

    return RefreshIndicator(
      color: AppColors.terracotta,
      onRefresh: _loadBackendData,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    '${lang.t('welcome_greeting')}, $userName 👋',
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: AppColors.ink,
                      fontFamily: 'Baloo Da 2',
                    ),
                  ),
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      icon: Badge(
                        isLabelVisible: _unreadMessages > 0,
                        label: Text('$_unreadMessages'),
                        child: const Icon(Icons.chat_bubble_outline, color: AppColors.slate),
                      ),
                      onPressed: () async {
                        await Navigator.pushNamed(context, '/conversations');
                        _loadBackendData();
                      },
                    ),
                    const LanguageSwitchButton(isDark: false),
                    const SizedBox(width: 6),
                    InkWell(
                      onTap: () => Navigator.pushNamed(context, '/edit-profile'),
                      child: ProfileAvatar(
                        imageUrl: user?.primaryAvatarUrl,
                        name: userName,
                        size: 38,
                        borderRadius: 19,
                        fallbackGradient: AppColors.slateLightGradient,
                      ),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 10),

            // Saved Location Selector Pill
            InkWell(
              onTap: () async {
                await Navigator.pushNamed(context, '/location-settings');
                await _loadBackendData();
              },
              borderRadius: BorderRadius.circular(12),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: AppColors.sageBg,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.slateLight.withValues(alpha: 0.3)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.location_on, size: 17, color: AppColors.terracotta),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        _locationDisplay.isNotEmpty
                            ? _locationDisplay
                            : lang.t('select_location_prompt'),
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: AppColors.ink),
                      ),
                    ),
                    const Icon(Icons.edit_location_alt_outlined, size: 16, color: AppColors.slate),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),

            // Search Marketplace Bar
            InkWell(
              onTap: () => Navigator.pushNamed(context, '/search'),
              borderRadius: BorderRadius.circular(14),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                decoration: BoxDecoration(
                  color: AppColors.panel,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.line),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.search, color: AppColors.terracotta, size: 20),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        lang.t('search_karigor_hint'),
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: AppColors.inkSoft, fontSize: 13),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),

            // Post a Service Request CTA Card
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppColors.terracotta,
                borderRadius: BorderRadius.circular(18),
                boxShadow: AppTheme.softShadow,
              ),
              child: Row(
                children: [
                  const CircleAvatar(
                    backgroundColor: Colors.white24,
                    child: Icon(Icons.add_task, color: Colors.white),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          lang.t('post_request_title'),
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 15,
                          ),
                        ),
                        Text(
                          lang.t('post_request_sub'),
                          style: const TextStyle(color: Colors.white70, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: AppColors.terracotta,
                    ),
                    onPressed: () async {
                      final created = await Navigator.pushNamed(context, '/service-request-create');
                      if (created == true) {
                        await _loadBackendData();
                        if (mounted) setState(() => _currentIndex = 2);
                      }
                    },
                    child: Text(lang.t('post_btn')),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),

            // AI Banner
            InkWell(
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const KarigorAiChatScreen()),
                );
              },
              borderRadius: BorderRadius.circular(20),
              child: Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF2A4740), Color(0xFF1F3832)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: AppTheme.liftShadow,
                ),
                child: Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      alignment: Alignment.center,
                      child: const Text('✨', style: TextStyle(fontSize: 20)),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            lang.t('ai_banner_title'),
                            style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.bold),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            lang.t('ai_banner_subtitle'),
                            style: const TextStyle(color: Colors.white70, fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                    const Icon(Icons.arrow_forward_ios, color: Colors.white70, size: 16),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 22),

            // Service Categories Section
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  lang.t('popular_services'),
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: AppColors.ink),
                ),
                InkWell(
                  onTap: () => Navigator.pushNamed(context, '/marketplace'),
                  child: Text(
                    lang.t('browse_marketplace'),
                    style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: AppColors.terracotta),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                _buildCategoryItem('🔌', lang.t('cat_electrician'), 'electrician'),
                _buildCategoryItem('🔥', lang.t('cat_gas'), 'gas'),
                _buildCategoryItem('🚰', lang.t('cat_plumber'), 'plumber'),
                _buildCategoryItem('🪚', lang.t('cat_carpenter'), 'carpenter'),
              ],
            ),
            const SizedBox(height: 24),

            // Marketplace Karigors Section
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  lang.t('nearby_karigors'),
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: AppColors.ink),
                ),
                InkWell(
                  onTap: () => Navigator.pushNamed(context, '/marketplace'),
                  child: Text(
                    lang.t('view_all'),
                    style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: AppColors.terracotta),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (_repo.isLoading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 20),
                child: Center(child: CircularProgressIndicator(color: AppColors.terracotta)),
              )
            else if (_repo.lastError != null && nearby.isEmpty)
              Center(
                child: Column(
                  children: [
                    Text(_repo.lastError!, textAlign: TextAlign.center),
                    const SizedBox(height: 8),
                    ElevatedButton(onPressed: _loadBackendData, child: Text(lang.t('retry'))),
                  ],
                ),
              )
            else if (nearby.isEmpty)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: AppColors.panel,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.line),
                ),
                child: Text(
                  lang.t('no_karigors_found'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: AppColors.inkSoft),
                ),
              )
            else
              ...nearby.map(
                (ProviderModel k) => Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: ProviderCard(
                    provider: k,
                    onTap: () => Navigator.pushNamed(context, '/provider-detail', arguments: k.id),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildCategoryItem(String icon, String label, String catSlug) {
    return InkWell(
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => AllKarigorsScreen(initialCategory: catSlug, title: label),
          ),
        );
      },
      borderRadius: BorderRadius.circular(16),
      child: Column(
        children: [
          Container(
            width: 58,
            height: 58,
            decoration: BoxDecoration(
              color: AppColors.panel,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: AppColors.line),
              boxShadow: AppTheme.softShadow,
            ),
            alignment: Alignment.center,
            child: Text(icon, style: const TextStyle(fontSize: 24)),
          ),
          const SizedBox(height: 6),
          Text(label, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w500, color: AppColors.inkSoft)),
        ],
      ),
    );
  }

  Widget _buildRequestsTab() {
    final lang = context.watch<LanguageProvider>();

    if (_isLoadingRequests) {
      return const Center(child: CircularProgressIndicator(color: AppColors.terracotta));
    }
    if (_requestsError != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_requestsError!, textAlign: TextAlign.center),
              const SizedBox(height: 12),
              ElevatedButton(onPressed: _loadBackendData, child: Text(lang.t('retry'))),
            ],
          ),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _loadBackendData,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(backgroundColor: AppColors.terracotta),
                    icon: const Icon(Icons.add),
                    label: Text(lang.t('post_request_title')),
                    onPressed: () async {
                      final created = await Navigator.pushNamed(context, '/service-request-create');
                      if (created == true) _loadBackendData();
                    },
                  ),
                ),
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  icon: const Icon(Icons.history),
                  label: Text(lang.t('nav_history')),
                  onPressed: () async {
                    await Navigator.pushNamed(context, '/request-history');
                    _loadBackendData();
                  },
                ),
              ],
            ),
            const SizedBox(height: 20),

            Text(
              '${lang.t('my_requests_title')} (${_serviceRequests.length})',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppColors.ink),
            ),
            const SizedBox(height: 10),
            if (_serviceRequests.isEmpty)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: AppColors.panel,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.line),
                ),
                child: Text(lang.t('no_requests_found'), style: const TextStyle(color: AppColors.inkSoft)),
              )
            else
              ..._serviceRequests.map((sr) => Card(
                    margin: const EdgeInsets.only(bottom: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                    child: ListTile(
                      contentPadding: const EdgeInsets.all(14),
                      title: Text(
                        sr.title.isNotEmpty ? sr.title : sr.description,
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const SizedBox(height: 4),
                          Text(
                            '${lang.trStatus(sr.status).toUpperCase()} · '
                            '${sr.applicationsCount} ${lang.t('applicants_section')}'
                            '${sr.budgetAmount > 0 ? ' · ৳${sr.budgetAmount.toInt()}' : ''}',
                            style: const TextStyle(fontSize: 12, color: AppColors.terracotta, fontWeight: FontWeight.w600),
                          ),
                          if (sr.displayLocation.isNotEmpty)
                            Text(sr.displayLocation, style: const TextStyle(fontSize: 12, color: AppColors.inkSoft)),
                        ],
                      ),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () async {
                        await Navigator.pushNamed(context, '/service-request-detail', arguments: sr.id);
                        _loadBackendData();
                      },
                    ),
                  )),

            if (_bookings.isNotEmpty) ...[
              const SizedBox(height: 20),
              Text(
                '${lang.t('my_bookings_title')} (${_bookings.length})',
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppColors.ink),
              ),
              const SizedBox(height: 10),
              ..._bookings.map((bk) => Card(
                    margin: const EdgeInsets.only(bottom: 10),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    child: ListTile(
                      leading: ProfileAvatar(imageUrl: bk.karigorAvatarUrl, name: bk.karigorName, size: 42, borderRadius: 12),
                      title: Text(
                        bk.serviceRequestTitle.isNotEmpty ? bk.serviceRequestTitle : bk.karigorName,
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      subtitle: Text('${bk.karigorName} · ${lang.trStatus(bk.status).toUpperCase()} · ৳${bk.agreedAmount.toInt()}'),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () async {
                        await Navigator.pushNamed(context, '/booking-detail', arguments: bk.id);
                        _loadBackendData();
                      },
                    ),
                  )),
            ],

            if (_directRequests.isNotEmpty) ...[
              const SizedBox(height: 20),
              Text(
                '${lang.t('direct_requests_title')} (${_directRequests.length})',
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppColors.ink),
              ),
              const SizedBox(height: 10),
              ..._directRequests.map((dr) => Card(
                    margin: const EdgeInsets.only(bottom: 10),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(child: Text(dr.karigorName, style: const TextStyle(fontWeight: FontWeight.bold))),
                              Text(lang.trStatus(dr.status).toUpperCase(),
                                  style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: AppColors.terracotta)),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(dr.description, style: const TextStyle(fontSize: 12.5, color: AppColors.inkSoft)),
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              Text('📍 ${dr.location} · ৳${dr.amount.toInt()}',
                                  style: const TextStyle(fontSize: 11.5, color: AppColors.inkSoft)),
                              const Spacer(),
                              if (dr.status == 'pending')
                                TextButton(
                                  onPressed: () async {
                                    await ApiService.transitionDirectBookingRequest(dr.id, 'cancel');
                                    _loadBackendData();
                                  },
                                  child: Text(lang.t('cancel'), style: const TextStyle(color: AppColors.danger)),
                                ),
                              if (dr.bookingId != null)
                                TextButton(
                                  onPressed: () => Navigator.pushNamed(context, '/booking-detail', arguments: dr.bookingId),
                                  child: Text(lang.t('booking_details_title')),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  )),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildProfileTab(AuthProvider auth) {
    final lang = context.watch<LanguageProvider>();
    final user = auth.currentUser;
    final name = user?.name.isNotEmpty == true ? user!.name : 'Guest';

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.panel,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: AppColors.line),
              boxShadow: AppTheme.softShadow,
            ),
            child: Row(
              children: [
                ProfileAvatar(
                  imageUrl: user?.primaryAvatarUrl,
                  name: name,
                  size: 56,
                  borderRadius: 28,
                  fallbackGradient: AppColors.slateLightGradient,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(name, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: AppColors.ink)),
                      const SizedBox(height: 2),
                      Text(user?.email ?? '', style: const TextStyle(fontSize: 12.5, color: AppColors.inkSoft)),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.edit_outlined, color: AppColors.terracotta),
                  onPressed: () => Navigator.pushNamed(context, '/edit-profile'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.terracotta),
            icon: const Icon(Icons.edit_outlined, size: 18),
            label: Text(lang.t('edit_profile_title')),
            onPressed: () => Navigator.pushNamed(context, '/edit-profile'),
          ),
          const SizedBox(height: 20),

          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.panel,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: AppColors.line),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _locationDisplay.isNotEmpty ? _locationDisplay : lang.t('your_location'),
                  style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.bold),
                ),
                if (_locationSub.isNotEmpty) Text(_locationSub, style: const TextStyle(fontSize: 11.5, color: AppColors.inkSoft)),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.slate,
                          minimumSize: const Size.fromHeight(44),
                        ),
                        icon: _isGettingLocation
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                              )
                            : const Icon(Icons.my_location, size: 18),
                        label: Text(lang.t('auto_detect_btn')),
                        onPressed: _isGettingLocation ? null : _detectLocation,
                      ),
                    ),
                    const SizedBox(width: 8),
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
          const SizedBox(height: 20),

          Container(
            decoration: BoxDecoration(
              color: AppColors.panel,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: AppColors.line),
            ),
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.chat_bubble_outline, color: AppColors.slate),
                  title: Text(lang.t('conversations_title')),
                  trailing: _unreadMessages > 0
                      ? CircleAvatar(
                          radius: 11,
                          backgroundColor: AppColors.terracotta,
                          child: Text('$_unreadMessages',
                              style: const TextStyle(color: Colors.white, fontSize: 11)),
                        )
                      : const Icon(Icons.arrow_forward_ios, size: 14),
                  onTap: () async {
                    await Navigator.pushNamed(context, '/conversations');
                    _loadBackendData();
                  },
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.storefront_outlined, color: AppColors.terracotta),
                  title: Text(lang.t('browse_marketplace')),
                  trailing: const Icon(Icons.arrow_forward_ios, size: 14),
                  onTap: () => Navigator.pushNamed(context, '/marketplace'),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.history, color: AppColors.slate),
                  title: Text(lang.t('request_history_title')),
                  trailing: const Icon(Icons.arrow_forward_ios, size: 14),
                  onTap: () => Navigator.pushNamed(context, '/request-history'),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.language),
                  title: Text(lang.t('language')),
                  trailing: const LanguageSwitchButton(isDark: false),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.settings_outlined),
                  title: Text(lang.t('settings')),
                  trailing: const Icon(Icons.arrow_forward_ios, size: 14),
                  onTap: () => Navigator.pushNamed(context, '/settings'),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.logout, color: AppColors.danger),
                  title: Text(lang.t('logout'), style: const TextStyle(color: AppColors.danger, fontWeight: FontWeight.bold)),
                  onTap: () async {
                    await auth.logout();
                    if (mounted) Navigator.pushNamedAndRemoveUntil(context, '/role-select', (r) => false);
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final lang = context.watch<LanguageProvider>();

    return ListenableBuilder(
      listenable: _repo,
      builder: (context, _) {
        return Scaffold(
          backgroundColor: AppColors.clayBg,
          appBar: _currentIndex == 0
              ? null
              : AppBar(
                  backgroundColor: AppColors.panel,
                  automaticallyImplyLeading: false,
                  title: Text(
                    _currentIndex == 2 ? lang.t('my_requests_title') : lang.t('profile_title'),
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
                  ),
                  actions: [
                    IconButton(
                      icon: const Icon(Icons.settings_outlined),
                      onPressed: () => Navigator.pushNamed(context, '/settings'),
                    ),
                  ],
                  elevation: 0,
                ),
          body: SafeArea(
            child: IndexedStack(
              index: _currentIndex,
              children: [
                _buildHomeTab(auth),
                const SizedBox(),
                _buildRequestsTab(),
                _buildProfileTab(auth),
              ],
            ),
          ),
          bottomNavigationBar: Container(
            decoration: const BoxDecoration(
              color: AppColors.panel,
              border: Border(top: BorderSide(color: AppColors.line)),
            ),
            child: BottomNavigationBar(
              currentIndex: _currentIndex,
              backgroundColor: AppColors.panel,
              elevation: 0,
              type: BottomNavigationBarType.fixed,
              selectedItemColor: AppColors.terracotta,
              unselectedItemColor: AppColors.inkSoft,
              onTap: (i) {
                if (i == 1) {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const KarigorAiChatScreen()),
                  );
                } else {
                  setState(() => _currentIndex = i);
                }
              },
              items: [
                BottomNavigationBarItem(icon: const Icon(Icons.home_outlined), activeIcon: const Icon(Icons.home), label: lang.t('nav_home')),
                const BottomNavigationBarItem(icon: Icon(Icons.auto_awesome_outlined), activeIcon: Icon(Icons.auto_awesome), label: 'AI Chat'),
                BottomNavigationBarItem(icon: const Icon(Icons.receipt_long_outlined), activeIcon: const Icon(Icons.receipt_long), label: lang.t('nav_requests')),
                BottomNavigationBarItem(icon: const Icon(Icons.person_outline), activeIcon: const Icon(Icons.person), label: lang.t('nav_profile')),
              ],
            ),
          ),
        );
      },
    );
  }
}
