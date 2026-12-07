import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../models/booking_model.dart';
import '../../models/location_model.dart';
import '../../models/provider_model.dart';
import '../../models/service_request_model.dart';
import '../../services/api_service.dart';
import '../../services/auth_provider.dart';
import '../../services/language_provider.dart';
import '../../services/location_helper.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_components.dart';
import '../../widgets/bangladesh_location_selector.dart';
import '../../widgets/language_switch_button.dart';
import '../../widgets/profile_avatar.dart';
import '../../widgets/service_cards.dart';
import '../chat/conversations_list_screen.dart';

class KarigorHomeScreen extends StatefulWidget {
  const KarigorHomeScreen({super.key});

  @override
  State<KarigorHomeScreen> createState() => _KarigorHomeScreenState();
}

class _KarigorHomeScreenState extends State<KarigorHomeScreen> {
  // 0: Dashboard, 1: Find Service Requests, 2: My Services, 3: Bookings, 4: Messages, 5: Profile
  int _currentIndex = 0;
  bool _isOnline = true;
  bool _isLoading = true;
  bool _isUpdatingLocation = false;
  String? _error;

  final _searchCtrl = TextEditingController();
  String? _selectedCategorySlug;
  String? _filterDivision;
  String? _filterDistrict;
  String? _filterUpazila;
  bool _useNearbyGps = false;
  double? _lat;
  double? _lng;

  ProviderModel? _myProfile;
  List<Map<String, dynamic>> _categories = [];
  List<ServiceRequestModel> _openRequests = [];
  List<ServiceApplicationModel> _myApplications = [];
  List<DirectBookingRequestModel> _directRequests = [];
  List<BookingModel> _bookings = [];
  List<dynamic> _reviews = [];
  int _unreadMessages = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadAllData();
    });
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadAllData() async {
    final auth = context.read<AuthProvider>();
    final user = auth.currentUser;
    if (user == null) {
      if (mounted) setState(() => _isLoading = false);
      return;
    }

    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final catsFuture = ApiService.getCategories();
      final profFuture = ApiService.getProviderById(user.id);
      final srFuture = ApiService.getServiceRequests(
        statusFilter: 'open,pending',
        isArchived: false,
        category: _selectedCategorySlug,
        division: _filterDivision,
        district: _filterDistrict,
        upazila: _filterUpazila,
        lat: _useNearbyGps ? _lat : null,
        lng: _useNearbyGps ? _lng : null,
        sort: _useNearbyGps ? 'distance' : null,
        search: _searchCtrl.text.trim(),
        pageSize: 30,
      );
      final appFuture = ApiService.getMyApplications();
      final brFuture = ApiService.getBookingRequests();
      final bkFuture = ApiService.getBookings();
      final revFuture = ApiService.getProviderReviews(user.id);
      final unreadFuture = ApiService.getUnreadMessagesCount();

      final cats = await catsFuture;
      final prof = await profFuture;
      final srRes = await srFuture;
      final apps = await appFuture;
      final brs = await brFuture;
      final bks = await bkFuture;
      final revs = await revFuture;
      final unread = await unreadFuture;

      if (!mounted) return;
      setState(() {
        _categories = cats;
        _myProfile = prof;
        _isOnline = prof?.isOnline ?? true;
        _openRequests =
            srRes.results.where((r) => r.seekerId != user.id).toList();
        _myApplications = apps.where((a) => a.karigorId == user.id).toList();
        _directRequests = brs.where((b) => b.karigorId == user.id).toList();
        _bookings = bks;
        _reviews = revs;
        _unreadMessages = unread;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString().replaceAll('Exception: ', '');
        _isLoading = false;
      });
    }
  }

  Future<void> _toggleOnlineStatus(bool val) async {
    final user = context.read<AuthProvider>().currentUser;
    final lang = context.read<LanguageProvider>();
    setState(() => _isOnline = val);
    if (user != null) {
      await ApiService.updateOnlineStatus(user.id, val);
    }
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(val ? lang.t('online') : lang.t('offline')),
          backgroundColor: val ? AppColors.success : AppColors.inkMuted,
        ),
      );
    }
  }

  Future<void> _updateGPSLocation() async {
    final auth = context.read<AuthProvider>();
    final lang = context.read<LanguageProvider>();
    final user = auth.currentUser;
    if (user == null) return;
    setState(() => _isUpdatingLocation = true);
    try {
      final candidate = await LocationHelper.autoDetectCandidate(lang);
      if (!mounted) return;
      setState(() => _isUpdatingLocation = false);

      final decision = await LocationHelper.showConfirmLocationDialog(
          context, lang, candidate);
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
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(lang.t('location_saved_msg')),
            backgroundColor: AppColors.success,
          ),
        );
        await _loadAllData();
      } else if (decision == DetectedLocationDecision.editManually) {
        await Navigator.pushNamed(context, '/location-settings');
        await _loadAllData();
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isUpdatingLocation = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(e.toString().replaceAll('Exception: ', '')),
            backgroundColor: AppColors.danger,
          ),
        );
      }
    }
  }

  Future<void> _openLocationFilterSheet() async {
    final lang = context.read<LanguageProvider>();
    final userLocMap =
        context.read<AuthProvider>().currentUser?.currentLocation;
    final savedLoc =
        userLocMap != null ? UserLocationModel.fromJson(userLocMap) : null;

    String? tempDiv = _filterDivision;
    String? tempDist = _filterDistrict;
    String? tempUp = _filterUpazila;
    bool tempNearby = _useNearbyGps;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Padding(
          padding: EdgeInsets.fromLTRB(
            AppSpacing.xl,
            AppSpacing.xl,
            AppSpacing.xl,
            MediaQuery.of(ctx).viewInsets.bottom + AppSpacing.xxl,
          ),
          child: SingleChildScrollView(
            child: ResponsiveContentFrame(
              maxWidth: 520,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    lang.t('filter_by_location_title'),
                    style: AppTextStyles.h2,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  if (savedLoc != null && !savedLoc.isEmpty)
                    OutlinedButton.icon(
                      onPressed: () {
                        setModalState(() {
                          if (savedLoc.division.isNotEmpty) {
                            tempDiv = savedLoc.division;
                          }
                          if (savedLoc.district.isNotEmpty) {
                            tempDist = savedLoc.district;
                          }
                          if (savedLoc.upazila.isNotEmpty) {
                            tempUp = savedLoc.upazila;
                          }
                          if (savedLoc.hasCoordinates) {
                            _lat = savedLoc.latitude;
                            _lng = savedLoc.longitude;
                            tempNearby = true;
                          }
                        });
                      },
                      icon: const Icon(Icons.bookmark_added_outlined),
                      label: Text(lang.t('use_my_location_btn')),
                    ),
                  const SizedBox(height: AppSpacing.md),
                  BangladeshLocationSelector(
                    division: tempDiv,
                    district: tempDist,
                    upazila: tempUp,
                    showAddressField: false,
                    allowClearAll: true,
                    onDivisionChanged: (v) => setModalState(() => tempDiv = v),
                    onDistrictChanged: (v) => setModalState(() => tempDist = v),
                    onUpazilaChanged: (v) => setModalState(() => tempUp = v),
                  ),
                  if (savedLoc?.hasCoordinates == true) ...[
                    const SizedBox(height: AppSpacing.sm),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(lang.t('nearby_gps_toggle')),
                      value: tempNearby,
                      onChanged: (v) {
                        setModalState(() {
                          tempNearby = v;
                          _lat = savedLoc!.latitude;
                          _lng = savedLoc.longitude;
                        });
                      },
                    ),
                  ],
                  const SizedBox(height: AppSpacing.lg),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () {
                            Navigator.pop(ctx);
                            setState(() {
                              _filterDivision = null;
                              _filterDistrict = null;
                              _filterUpazila = null;
                              _useNearbyGps = false;
                            });
                            _loadAllData();
                          },
                          child: Text(lang.t('clear_filters_btn')),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.md),
                      Expanded(
                        flex: 2,
                        child: ElevatedButton(
                          onPressed: () {
                            Navigator.pop(ctx);
                            setState(() {
                              _filterDivision = tempDiv;
                              _filterDistrict = tempDist;
                              _filterUpazila = tempUp;
                              _useNearbyGps =
                                  tempNearby && _lat != null && _lng != null;
                            });
                            _loadAllData();
                          },
                          child: Text(lang.t('apply_filter_btn')),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Real profile completeness derived directly from loaded user/profile fields.
  double _computeProfileCompletion(AuthProvider auth) {
    final user = auth.currentUser;
    final checks = <bool>[
      user?.name.trim().isNotEmpty == true,
      _myProfile?.category.trim().isNotEmpty == true,
      _myProfile?.professionalTitle.trim().isNotEmpty == true,
      _myProfile?.skills.isNotEmpty == true,
      (_myProfile?.hourlyRate ?? 0) > 0,
      _myProfile?.bio.trim().isNotEmpty == true,
      user?.currentLocation != null &&
          !UserLocationModel.fromJson(user!.currentLocation!).isEmpty,
    ];
    final filled = checks.where((c) => c).length;
    return filled / checks.length;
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
        Navigator.pushNamedAndRemoveUntil(
            context, '/role-select', (r) => false);
      }
    }
  }

  Widget _buildDashboardTab(AuthProvider auth) {
    final lang = context.watch<LanguageProvider>();
    final completion = _computeProfileCompletion(auth);
    final completionPct = (completion * 100).round();
    final activeBookings = _bookings
        .where((b) =>
            b.status == 'confirmed' ||
            b.status == 'in_progress' ||
            b.status == 'pending')
        .length;
    final completedBookings =
        _bookings.where((b) => b.status == 'completed').length;

    return RefreshIndicator(
      color: AppColors.terracotta,
      onRefresh: _loadAllData,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: ResponsiveContentFrame(
          maxWidth: 920,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Online/Offline Status Switch Card
              AppSurfaceCard(
                backgroundColor: AppColors.terracotta,
                borderColor: AppColors.terracotta,
                child: Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: _isOnline
                            ? AppColors.successSoft
                            : AppColors.surfaceSubtle,
                        borderRadius: BorderRadius.circular(AppRadius.md),
                      ),
                      child: Icon(
                        _isOnline
                            ? Icons.check_circle_outline_rounded
                            : Icons.pause_circle_outline_rounded,
                        color:
                            _isOnline ? AppColors.success : AppColors.inkMuted,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _isOnline ? lang.t('online') : lang.t('offline'),
                            style:
                                AppTextStyles.h3.copyWith(color: Colors.white),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            _isOnline
                                ? lang.t('status_available')
                                : lang.t('status_unavailable'),
                            style: AppTextStyles.caption.copyWith(
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Switch(
                      value: _isOnline,
                      activeThumbColor: AppColors.success,
                      onChanged: _toggleOnlineStatus,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.md),

              // Real Profile Completion Card
              AppSurfaceCard(
                backgroundColor: completionPct < 100
                    ? AppColors.brassSoft
                    : AppColors.sageBg,
                borderColor: completionPct < 100
                    ? AppColors.brass.withValues(alpha: 0.4)
                    : AppColors.slateLight.withValues(alpha: 0.3),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            lang.t('profile_completion_label'),
                            style: AppTextStyles.h3,
                          ),
                        ),
                        AppStatusBadge(
                          label: '$completionPct%',
                          color: completionPct >= 80
                              ? AppColors.success
                              : AppColors.brassDark,
                          backgroundColor: AppColors.panel,
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                      child: LinearProgressIndicator(
                        value: completion,
                        minHeight: 7,
                        backgroundColor: AppColors.panel,
                        color: completionPct >= 80
                            ? AppColors.success
                            : AppColors.terracotta,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            completionPct < 100
                                ? lang.t('complete_your_profile_hint')
                                : lang.t('profile_ready_hint'),
                            style: AppTextStyles.caption,
                          ),
                        ),
                        if (completionPct < 100) ...[
                          const SizedBox(width: AppSpacing.sm),
                          TextButton(
                            onPressed: () => Navigator.pushNamed(
                              context,
                              '/edit-profile',
                            ).then((_) => _loadAllData()),
                            child: Text(lang.t('complete_now_btn')),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.lg),

              // Stats Overview (Real backend counts)
              Row(
                children: [
                  Expanded(
                    child: _buildDashMetric(
                      icon: Icons.work_outline_rounded,
                      value: '${_openRequests.length}',
                      label: lang.t('pending_requests_count'),
                      color: AppColors.terracotta,
                      onTap: () => setState(() => _currentIndex = 1),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: _buildDashMetric(
                      icon: Icons.event_available_rounded,
                      value: '$activeBookings',
                      label: lang.t('active_bookings_count'),
                      color: AppColors.terracotta,
                      onTap: () => setState(() => _currentIndex = 3),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: _buildDashMetric(
                      icon: Icons.star_rounded,
                      value: (_myProfile?.rating ?? 0).toStringAsFixed(1),
                      label: '$completedBookings ${lang.t('status_completed')}',
                      color: AppColors.brassDark,
                      onTap: () => setState(() => _currentIndex = 2),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.xl),

              // Incoming Requests Preview
              AppSectionHeader(
                title: '${lang.t('open_feed_title')} (${_openRequests.length})',
                actionLabel: lang.t('view_all'),
                onAction: () => setState(() => _currentIndex = 1),
              ),
              const SizedBox(height: AppSpacing.sm),
              if (_openRequests.isEmpty)
                AppEmptyState(
                  icon: Icons.work_outline_rounded,
                  title: lang.t('no_open_jobs_found'),
                  subtitle: lang.t('no_open_jobs_sub'),
                )
              else
                ..._openRequests
                    .take(3)
                    .map((sr) => _buildOpenServiceRequestCard(sr, lang)),

              const SizedBox(height: AppSpacing.lg),
              AppSectionHeader(
                title: lang.t('recent_bookings_title'),
                actionLabel: lang.t('view_all'),
                onAction: () => setState(() => _currentIndex = 3),
              ),
              const SizedBox(height: AppSpacing.sm),
              if (_bookings.isEmpty)
                AppEmptyState(
                  icon: Icons.event_available_outlined,
                  title: lang.t('no_bookings_yet'),
                  subtitle: lang.t('no_bookings_sub'),
                )
              else
                ..._bookings.take(2).map(
                      (bk) => Padding(
                        padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                        child: BookingSummaryCard(
                          booking: bk,
                          isSeeker: false,
                          lang: lang,
                          onTap: () async {
                            await Navigator.pushNamed(
                              context,
                              '/booking-detail',
                              arguments: bk.id,
                            );
                            _loadAllData();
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

  Widget _buildDashMetric({
    required IconData icon,
    required String value,
    required String label,
    required Color color,
    required VoidCallback onTap,
  }) {
    return AppSurfaceCard(
      onTap: onTap,
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(height: AppSpacing.xs),
          Text(value, style: AppTextStyles.h1.copyWith(color: color)),
          const SizedBox(height: 2),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyles.caption,
          ),
        ],
      ),
    );
  }

  Widget _buildFindRequestsTab() {
    final lang = context.watch<LanguageProvider>();

    return RefreshIndicator(
      color: AppColors.terracotta,
      onRefresh: _loadAllData,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: ResponsiveContentFrame(
          maxWidth: 900,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _searchCtrl,
                      textInputAction: TextInputAction.search,
                      decoration: InputDecoration(
                        hintText: lang.t('search_requests_hint'),
                        prefixIcon: const Icon(
                          Icons.search_rounded,
                          color: AppColors.terracotta,
                        ),
                        suffixIcon: _searchCtrl.text.isNotEmpty
                            ? IconButton(
                                icon: const Icon(Icons.clear_rounded),
                                onPressed: () {
                                  _searchCtrl.clear();
                                  _loadAllData();
                                },
                              )
                            : null,
                        filled: true,
                        fillColor: AppColors.panel,
                      ),
                      onSubmitted: (_) => _loadAllData(),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  AppSurfaceCard(
                    padding: EdgeInsets.zero,
                    child: IconButton(
                      tooltip: lang.t('filter_by_location_title'),
                      icon: Icon(
                        Icons.location_on_outlined,
                        color: (_filterDivision != null ||
                                _filterDistrict != null ||
                                _filterUpazila != null ||
                                _useNearbyGps)
                            ? AppColors.terracotta
                            : AppColors.inkSoft,
                      ),
                      onPressed: _openLocationFilterSheet,
                    ),
                  ),
                ],
              ),
              if (_filterDivision != null ||
                  _filterDistrict != null ||
                  _filterUpazila != null ||
                  _useNearbyGps)
                Padding(
                  padding: const EdgeInsets.only(top: AppSpacing.sm),
                  child: Wrap(
                    spacing: AppSpacing.xs,
                    runSpacing: AppSpacing.xxs,
                    children: [
                      if (_filterDistrict != null ||
                          _filterUpazila != null ||
                          _filterDivision != null)
                        Chip(
                          label: Text(
                            [_filterUpazila, _filterDistrict, _filterDivision]
                                .where((e) => e != null && e.isNotEmpty)
                                .join(', '),
                            style: const TextStyle(fontSize: 11.5),
                          ),
                          onDeleted: () {
                            setState(() {
                              _filterDivision = null;
                              _filterDistrict = null;
                              _filterUpazila = null;
                            });
                            _loadAllData();
                          },
                        ),
                      if (_useNearbyGps)
                        Chip(
                          label: Text(
                            lang.t('nearby_gps_toggle'),
                            style: const TextStyle(fontSize: 11.5),
                          ),
                          onDeleted: () {
                            setState(() => _useNearbyGps = false);
                            _loadAllData();
                          },
                        ),
                    ],
                  ),
                ),
              const SizedBox(height: AppSpacing.md),
              if (_categories.isNotEmpty)
                SizedBox(
                  height: 38,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(right: AppSpacing.xs),
                        child: FilterChip(
                          label: Text(lang.t('cat_all')),
                          selected: _selectedCategorySlug == null,
                          onSelected: (_) {
                            setState(() => _selectedCategorySlug = null);
                            _loadAllData();
                          },
                        ),
                      ),
                      ..._categories.map((c) {
                        final slug = '${c['slug']}';
                        final active = _selectedCategorySlug == slug;
                        return Padding(
                          padding: const EdgeInsets.only(right: AppSpacing.xs),
                          child: FilterChip(
                            label: Text(
                              lang.isBengali
                                  ? '${c['name_bn']}'
                                  : '${c['name_en']}',
                            ),
                            selected: active,
                            onSelected: (_) {
                              setState(
                                () => _selectedCategorySlug =
                                    active ? null : slug,
                              );
                              _loadAllData();
                            },
                          ),
                        );
                      }),
                    ],
                  ),
                ),
              const SizedBox(height: AppSpacing.lg),
              AppSectionHeader(
                title: '${lang.t('open_feed_title')} (${_openRequests.length})',
                icon: Icons.work_outline_rounded,
              ),
              const SizedBox(height: AppSpacing.sm),
              if (_openRequests.isEmpty)
                AppEmptyState(
                  icon: Icons.work_off_outlined,
                  title: lang.t('no_open_jobs_found'),
                  subtitle: lang.t('no_open_jobs_sub'),
                )
              else
                ..._openRequests
                    .map((sr) => _buildOpenServiceRequestCard(sr, lang)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildOpenServiceRequestCard(
    ServiceRequestModel sr,
    LanguageProvider lang,
  ) {
    final alreadyApplied =
        sr.myApplication != null && sr.myApplication!['status'] == 'pending';

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: AppSurfaceCard(
        onTap: () async {
          await Navigator.pushNamed(
            context,
            '/service-request-detail',
            arguments: sr.id,
          );
          _loadAllData();
        },
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                ProfileAvatar(
                  imageUrl: sr.seekerAvatarUrl,
                  name: sr.seekerName,
                  size: 40,
                  borderRadius: AppRadius.sm + 2,
                  fallbackGradient: AppColors.terracottaGradient,
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        sr.title.isNotEmpty ? sr.title : sr.description,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.h3,
                      ),
                      Text(
                        '${sr.seekerName}${sr.displayLocation.isNotEmpty ? ' · ${sr.displayLocation}' : ''}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.caption,
                      ),
                    ],
                  ),
                ),
                if (sr.budgetAmount > 0) ...[
                  const SizedBox(width: AppSpacing.sm),
                  Text(
                    '৳${sr.budgetAmount.toInt()}',
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: AppColors.success,
                    ),
                  ),
                ],
              ],
            ),
            if (sr.displayCategory(lang.isBengali).isNotEmpty) ...[
              const SizedBox(height: AppSpacing.sm),
              Text(
                '${sr.displayCategory(lang.isBengali)}'
                '${sr.displaySkill(lang.isBengali).isNotEmpty ? ' · ${sr.displaySkill(lang.isBengali)}' : ''}',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: AppColors.terracotta,
                ),
              ),
            ],
            const SizedBox(height: AppSpacing.xs),
            Text(
              sr.description,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.bodyMuted,
            ),
            const SizedBox(height: AppSpacing.md),
            Row(
              children: [
                AppStatusBadge.fromStatus(
                  alreadyApplied ? 'applied' : sr.status,
                  lang,
                  overrideLabel:
                      alreadyApplied ? lang.t('applied_badge') : null,
                ),
                const Spacer(),
                Text(
                  '${sr.applicationsCount} ${lang.t('applicants_section')}',
                  style: AppTextStyles.caption,
                ),
                const SizedBox(width: AppSpacing.xxs),
                const Icon(
                  Icons.chevron_right_rounded,
                  size: 18,
                  color: AppColors.inkMuted,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMyServicesTab() {
    final lang = context.watch<LanguageProvider>();
    final profile = _myProfile;
    final rating = profile?.rating ?? 0.0;
    final count = profile?.reviewCount ?? _reviews.length;

    return RefreshIndicator(
      color: AppColors.terracotta,
      onRefresh: _loadAllData,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: ResponsiveContentFrame(
          maxWidth: 820,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AppSurfaceCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            lang.t('my_services_title'),
                            style: AppTextStyles.h2,
                          ),
                        ),
                        OutlinedButton.icon(
                          icon: const Icon(Icons.edit_outlined, size: 16),
                          label: Text(lang.t('edit_profile')),
                          onPressed: () => Navigator.pushNamed(
                            context,
                            '/edit-profile',
                          ).then((_) => _loadAllData()),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.md),
                    if (profile == null ||
                        (profile.category.isEmpty &&
                            profile.professionalTitle.isEmpty &&
                            profile.skills.isEmpty))
                      Text(
                        lang.t('no_service_set_hint'),
                        style: AppTextStyles.bodyMuted,
                      )
                    else ...[
                      Wrap(
                        spacing: AppSpacing.sm,
                        runSpacing: AppSpacing.sm,
                        children: [
                          if (profile.category.isNotEmpty)
                            AppStatusBadge(
                              label: lang.trCategory(profile.category),
                              color: AppColors.terracotta,
                              backgroundColor: AppColors.terracottaSoft,
                            ),
                          if (profile.hourlyRate > 0)
                            AppStatusBadge(
                              label:
                                  '৳${profile.hourlyRate.toInt()}/${lang.t('per_hour')}',
                              color: AppColors.terracotta,
                              backgroundColor: AppColors.terracottaSoft,
                            ),
                          AppStatusBadge(
                            label:
                                '${profile.experienceYears} ${lang.t('years')}',
                            color: AppColors.info,
                            backgroundColor: AppColors.infoSoft,
                          ),
                        ],
                      ),
                      if (profile.professionalTitle.isNotEmpty) ...[
                        const SizedBox(height: AppSpacing.md),
                        Text(
                          profile.professionalTitle,
                          style: AppTextStyles.h3,
                        ),
                      ],
                      if (profile.bio.isNotEmpty) ...[
                        const SizedBox(height: AppSpacing.xs),
                        Text(profile.bio, style: AppTextStyles.bodyMuted),
                      ],
                      if (profile.skills.isNotEmpty) ...[
                        const SizedBox(height: AppSpacing.md),
                        Wrap(
                          spacing: AppSpacing.xs,
                          runSpacing: AppSpacing.xs,
                          children: profile.skills.map(
                            (s) {
                              final label = lang.isBengali
                                  ? (s['skill_name_bn'] ??
                                      s['skill_name_en'] ??
                                      '')
                                  : (s['skill_name_en'] ??
                                      s['skill_name_bn'] ??
                                      '');
                              return Chip(
                                label: Text(
                                  '$label',
                                  style: const TextStyle(fontSize: 12),
                                ),
                              );
                            },
                          ).toList(),
                        ),
                      ],
                    ],
                  ],
                ),
              ),
              if (profile != null && profile.portfolioImages.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.lg),
                AppSectionHeader(
                  title: lang.t('portfolio_images_label'),
                  icon: Icons.collections_outlined,
                ),
                const SizedBox(height: AppSpacing.sm),
                SizedBox(
                  height: 112,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: profile.portfolioImages.length,
                    separatorBuilder: (_, __) =>
                        const SizedBox(width: AppSpacing.sm),
                    itemBuilder: (_, idx) => ClipRRect(
                      borderRadius: BorderRadius.circular(AppRadius.md),
                      child: CachedNetworkImage(
                        imageUrl: profile.portfolioImages[idx]['image_url']
                                ?.toString() ??
                            '',
                        width: 140,
                        height: 112,
                        fit: BoxFit.cover,
                      ),
                    ),
                  ),
                ),
              ],
              const SizedBox(height: AppSpacing.xl),
              AppSectionHeader(
                title: lang.t('ratings_reviews_title'),
                icon: Icons.star_outline_rounded,
              ),
              const SizedBox(height: AppSpacing.sm),
              AppSurfaceCard(
                backgroundColor: AppColors.terracotta,
                borderColor: AppColors.terracotta,
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.lg,
                        vertical: AppSpacing.md,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.brassSoft,
                        borderRadius: BorderRadius.circular(AppRadius.md),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.star_rounded,
                            color: AppColors.brassDark,
                            size: 28,
                          ),
                          const SizedBox(width: AppSpacing.xs),
                          Text(
                            rating.toStringAsFixed(1),
                            style: AppTextStyles.display.copyWith(
                              color: AppColors.brassDark,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: AppSpacing.lg),
                    Expanded(
                      child: Text(
                        '$count ${lang.t('reviews')}',
                        style: AppTextStyles.h3,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              if (_reviews.isEmpty)
                AppEmptyState(
                  icon: Icons.rate_review_outlined,
                  title: lang.t('no_reviews_yet'),
                )
              else
                ..._reviews.map(
                  (r) => Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                    child: AppSurfaceCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                r['seeker_name']?.toString() ?? 'Customer',
                                style: AppTextStyles.h3.copyWith(fontSize: 14),
                              ),
                              Row(
                                children: [
                                  const Icon(
                                    Icons.star_rounded,
                                    size: 16,
                                    color: AppColors.brassDark,
                                  ),
                                  const SizedBox(width: 2),
                                  Text(
                                    '${r['rating']}',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.brassDark,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                          if ((r['comment']?.toString() ?? '').isNotEmpty) ...[
                            const SizedBox(height: AppSpacing.xs),
                            Text(
                              r['comment'].toString(),
                              style: AppTextStyles.bodyMuted,
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBookingsTab() {
    final lang = context.watch<LanguageProvider>();

    return RefreshIndicator(
      color: AppColors.terracotta,
      onRefresh: _loadAllData,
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
                icon: Icons.event_available_rounded,
              ),
              const SizedBox(height: AppSpacing.sm),
              if (_bookings.isEmpty)
                AppEmptyState(
                  icon: Icons.event_available_outlined,
                  title: lang.t('no_bookings_yet'),
                  subtitle: lang.t('no_bookings_sub'),
                )
              else
                ..._bookings.map(
                  (bk) => Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.md),
                    child: BookingSummaryCard(
                      booking: bk,
                      isSeeker: false,
                      lang: lang,
                      onTap: () async {
                        await Navigator.pushNamed(
                          context,
                          '/booking-detail',
                          arguments: bk.id,
                        );
                        _loadAllData();
                      },
                    ),
                  ),
                ),
              const SizedBox(height: AppSpacing.xl),
              AppSectionHeader(
                title:
                    '${lang.t('direct_requests_title')} (${_directRequests.length})',
                icon: Icons.inbox_outlined,
              ),
              const SizedBox(height: AppSpacing.sm),
              if (_directRequests.isEmpty)
                AppEmptyState(
                  icon: Icons.inbox_outlined,
                  title: lang.t('no_new_requests'),
                )
              else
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
                                  dr.seekerName,
                                  style: AppTextStyles.h3,
                                ),
                              ),
                              Text(
                                '৳${dr.amount.toInt()}',
                                style: const TextStyle(
                                  color: AppColors.success,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: AppSpacing.xs),
                          Text(dr.description, style: AppTextStyles.bodyMuted),
                          const SizedBox(height: AppSpacing.md),
                          if (dr.status == 'pending')
                            Row(
                              children: [
                                Expanded(
                                  child: OutlinedButton(
                                    onPressed: () async {
                                      await ApiService
                                          .transitionDirectBookingRequest(
                                        dr.id,
                                        'reject',
                                      );
                                      _loadAllData();
                                    },
                                    child: Text(lang.t('decline_btn')),
                                  ),
                                ),
                                const SizedBox(width: AppSpacing.sm),
                                Expanded(
                                  child: ElevatedButton(
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: AppColors.terracotta,
                                    ),
                                    onPressed: () async {
                                      await ApiService
                                          .transitionDirectBookingRequest(
                                        dr.id,
                                        'accept',
                                      );
                                      _loadAllData();
                                    },
                                    child: Text(lang.t('accept_btn')),
                                  ),
                                ),
                              ],
                            )
                          else
                            AppStatusBadge.fromStatus(dr.status, lang),
                        ],
                      ),
                    ),
                  ),
                ),
              const SizedBox(height: AppSpacing.xl),
              AppSectionHeader(
                title:
                    '${lang.t('my_applications_title')} (${_myApplications.length})',
                icon: Icons.send_outlined,
              ),
              const SizedBox(height: AppSpacing.sm),
              if (_myApplications.isEmpty)
                AppEmptyState(
                  icon: Icons.send_outlined,
                  title: lang.t('no_requests_found'),
                )
              else
                ..._myApplications.map(
                  (app) => Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.md),
                    child: AppSurfaceCard(
                      onTap: () async {
                        await Navigator.pushNamed(
                          context,
                          '/service-request-detail',
                          arguments: app.serviceRequestId,
                        );
                        _loadAllData();
                      },
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  app.serviceRequestTitle,
                                  style: AppTextStyles.h3,
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  '${app.seekerName} · ৳${app.proposedAmount.toInt()}',
                                  style: AppTextStyles.caption,
                                ),
                              ],
                            ),
                          ),
                          AppStatusBadge.fromStatus(app.status, lang),
                          if (app.status == 'pending') ...[
                            const SizedBox(width: AppSpacing.xs),
                            TextButton(
                              onPressed: () async {
                                await ApiService.cancelServiceApplication(
                                    app.id);
                                _loadAllData();
                              },
                              child: Text(
                                lang.t('cancel'),
                                style: const TextStyle(color: AppColors.danger),
                              ),
                            ),
                          ],
                        ],
                      ),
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
    final name = user?.name.isNotEmpty == true ? user!.name : 'Karigor';
    final savedLoc = user?.currentLocation != null
        ? UserLocationModel.fromJson(user!.currentLocation!)
        : null;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: ResponsiveContentFrame(
        maxWidth: 720,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AppSurfaceCard(
              backgroundColor: AppColors.terracotta,
              borderColor: AppColors.terracotta,
              child: Row(
                children: [
                  ProfileAvatar(
                    imageUrl: user?.primaryAvatarUrl,
                    name: name,
                    size: 60,
                    borderRadius: 30,
                    fallbackGradient: AppColors.terracottaGradient,
                  ),
                  const SizedBox(width: AppSpacing.md + 2),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          name,
                          style: AppTextStyles.h2.copyWith(color: Colors.white),
                        ),
                        Text(
                          user?.email ?? '',
                          style: AppTextStyles.bodyMuted.copyWith(
                            color: Colors.white.withValues(alpha: 0.82),
                          ),
                        ),
                        if (_myProfile?.professionalTitle.isNotEmpty ==
                            true) ...[
                          const SizedBox(height: 2),
                          Text(
                            _myProfile!.professionalTitle,
                            style: const TextStyle(
                              fontSize: 12.5,
                              color: Colors.white,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(
                      Icons.edit_outlined,
                      color: Colors.white,
                    ),
                    onPressed: () =>
                        Navigator.pushNamed(context, '/edit-profile')
                            .then((_) => _loadAllData()),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            ElevatedButton.icon(
              icon: const Icon(Icons.edit_outlined, size: 18),
              label: Text(lang.t('edit_profile_title')),
              onPressed: () => Navigator.pushNamed(context, '/edit-profile')
                  .then((_) => _loadAllData()),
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
                    savedLoc != null && !savedLoc.isEmpty
                        ? savedLoc.fullDisplay
                        : lang.t('no_saved_location'),
                    style: AppTextStyles.body
                        .copyWith(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Wrap(
                    spacing: AppSpacing.sm,
                    runSpacing: AppSpacing.sm,
                    children: [
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.terracotta,
                        ),
                        icon: _isUpdatingLocation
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
                        onPressed:
                            _isUpdatingLocation ? null : _updateGPSLocation,
                      ),
                      OutlinedButton.icon(
                        onPressed: () => Navigator.pushNamed(
                          context,
                          '/location-settings',
                        ).then((_) => _loadAllData()),
                        icon: const Icon(Icons.edit_location_alt_outlined,
                            size: 18),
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
                      Icons.home_repair_service_outlined,
                      color: AppColors.terracotta,
                    ),
                    title: Text(lang.t('nav_my_services')),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => setState(() => _currentIndex = 2),
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(
                      Icons.auto_awesome_outlined,
                      color: AppColors.terracotta,
                    ),
                    title: Text(lang.t('karigor_ai_title')),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => Navigator.pushNamed(context, '/karigor-ai'),
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(
                      Icons.storefront_outlined,
                      color: AppColors.terracotta,
                    ),
                    title: Text(lang.t('browse_marketplace')),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => Navigator.pushNamed(context, '/marketplace'),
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
                    leading: const Icon(Icons.logout_rounded,
                        color: AppColors.danger),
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

  String _titleForIndex(LanguageProvider lang, String name) {
    switch (_currentIndex) {
      case 0:
        return '${lang.t('welcome_greeting')}, $name';
      case 1:
        return lang.t('nav_find_requests');
      case 2:
        return lang.t('nav_my_services');
      case 3:
        return lang.t('nav_bookings');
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
    const map = [0, 1, 3, 4, 5];
    setState(() => _currentIndex = map[idx]);
  }

  Widget _buildDrawer(LanguageProvider lang, AuthProvider auth) {
    final user = auth.currentUser;
    final name = user?.name.isNotEmpty == true ? user!.name : 'Karigor';

    return NavigationDrawerTheme(
      data: NavigationDrawerThemeData(
        backgroundColor: AppColors.panel,
        indicatorColor: AppColors.terracottaSoft,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            color: selected ? AppColors.terracottaDark : AppColors.ink,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            fontFamily: AppTextStyles.bodyFont,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(
            color: selected ? AppColors.terracottaDark : AppColors.inkSoft,
          );
        }),
      ),
      child: NavigationDrawer(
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
                  fallbackGradient: AppColors.terracottaGradient,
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
                        lang.t('karigor_dashboard'),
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
            icon: const Icon(Icons.dashboard_outlined),
            selectedIcon: const Icon(Icons.dashboard_rounded),
            label: Text(lang.t('nav_dashboard')),
          ),
          NavigationDrawerDestination(
            icon: const Icon(Icons.search_rounded),
            selectedIcon: const Icon(Icons.manage_search_rounded),
            label: Text(lang.t('nav_find_requests')),
          ),
          NavigationDrawerDestination(
            icon: const Icon(Icons.home_repair_service_outlined),
            selectedIcon: const Icon(Icons.home_repair_service_rounded),
            label: Text(lang.t('nav_my_services')),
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
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final lang = context.watch<LanguageProvider>();
    final user = auth.currentUser;
    final name = user?.name.isNotEmpty == true ? user!.name : 'Karigor';
    final isWide = MediaQuery.sizeOf(context).width >= 720;

    final body = _isLoading
        ? const AppLoadingState()
        : _error != null
            ? AppErrorState(
                message: _error!,
                retryLabel: lang.t('retry'),
                onRetry: _loadAllData,
              )
            : IndexedStack(
                index: _currentIndex,
                children: [
                  _buildDashboardTab(auth),
                  _buildFindRequestsTab(),
                  _buildMyServicesTab(),
                  _buildBookingsTab(),
                  const ConversationsListScreen(embedded: true),
                  _buildProfileTab(auth),
                ],
              );

    return Scaffold(
      backgroundColor: AppColors.clayBg,
      drawer: isWide ? null : _buildDrawer(lang, auth),
      appBar: AppBar(
        backgroundColor: AppColors.terracotta,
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
          _titleForIndex(lang, name),
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            color: Colors.white,
            fontFamily: AppTextStyles.bodyFont,
            fontSize: 18,
            fontWeight: FontWeight.w700,
          ),
        ),
        actions: [
          IconButton(
            icon: const Icon(
              Icons.auto_awesome_outlined,
              color: Colors.white,
            ),
            tooltip: lang.t('karigor_ai_title'),
            onPressed: () => Navigator.pushNamed(context, '/karigor-ai'),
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
                name: name,
                size: 34,
                borderRadius: 17,
                fallbackGradient: AppColors.terracottaGradient,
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
                    backgroundColor: AppColors.terracotta,
                    labelType: NavigationRailLabelType.all,
                    selectedIconTheme: const IconThemeData(
                      color: AppColors.terracottaDark,
                    ),
                    unselectedIconTheme:
                        const IconThemeData(color: Colors.white),
                    selectedLabelTextStyle: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                    ),
                    unselectedLabelTextStyle: const TextStyle(
                      color: Colors.white,
                    ),
                    indicatorColor: AppColors.terracottaSoft,
                    onDestinationSelected: (i) =>
                        setState(() => _currentIndex = i),
                    destinations: [
                      NavigationRailDestination(
                        icon: const Icon(Icons.dashboard_outlined),
                        selectedIcon: const Icon(Icons.dashboard_rounded),
                        label: Text(lang.t('nav_dashboard')),
                      ),
                      NavigationRailDestination(
                        icon: const Icon(Icons.search_rounded),
                        selectedIcon: const Icon(Icons.manage_search_rounded),
                        label: Text(lang.t('nav_find_requests')),
                      ),
                      NavigationRailDestination(
                        icon: const Icon(Icons.home_repair_service_outlined),
                        selectedIcon:
                            const Icon(Icons.home_repair_service_rounded),
                        label: Text(lang.t('nav_my_services')),
                      ),
                      NavigationRailDestination(
                        icon: const Icon(Icons.event_available_outlined),
                        selectedIcon: const Icon(Icons.event_available_rounded),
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
                backgroundColor: AppColors.terracotta,
                indicatorColor: AppColors.terracottaSoft,
                surfaceTintColor: Colors.transparent,
                labelTextStyle: WidgetStateProperty.resolveWith((states) {
                  final selected = states.contains(WidgetState.selected);
                  return TextStyle(
                    fontSize: 11.5,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    color: Colors.white,
                    fontFamily: AppTextStyles.bodyFont,
                  );
                }),
                iconTheme: WidgetStateProperty.resolveWith((states) {
                  final selected = states.contains(WidgetState.selected);
                  return IconThemeData(
                    color: selected ? AppColors.terracottaDark : Colors.white,
                    size: 22,
                  );
                }),
              ),
              child: NavigationBar(
                backgroundColor: AppColors.terracotta,
                indicatorColor: AppColors.terracottaSoft,
                selectedIndex: _phoneNavIndex(),
                onDestinationSelected: _onPhoneNavSelect,
                destinations: [
                  NavigationDestination(
                    icon: const Icon(Icons.dashboard_outlined),
                    selectedIcon: const Icon(Icons.dashboard_rounded),
                    label: lang.t('nav_dashboard'),
                  ),
                  NavigationDestination(
                    icon: const Icon(Icons.search_rounded),
                    selectedIcon: const Icon(Icons.manage_search_rounded),
                    label: lang.t('nav_find_requests'),
                  ),
                  NavigationDestination(
                    icon: const Icon(Icons.event_available_outlined),
                    selectedIcon: const Icon(Icons.event_available_rounded),
                    label: lang.t('nav_bookings'),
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
  }
}
