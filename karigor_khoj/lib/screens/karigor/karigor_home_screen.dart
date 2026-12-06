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
import '../../widgets/bangladesh_location_selector.dart';
import '../../widgets/language_switch_button.dart';
import '../../widgets/profile_avatar.dart';

class KarigorHomeScreen extends StatefulWidget {
  const KarigorHomeScreen({super.key});

  @override
  State<KarigorHomeScreen> createState() => _KarigorHomeScreenState();
}

class _KarigorHomeScreenState extends State<KarigorHomeScreen> {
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
    if (user == null) return;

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
        _openRequests = srRes.results.where((r) => r.seekerId != user.id).toList();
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
    setState(() => _isOnline = val);
    if (user != null) {
      await ApiService.updateOnlineStatus(user.id, val);
    }
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(val ? 'Online 🟢' : 'Offline ⚪'),
          backgroundColor: val ? AppColors.success : AppColors.ink,
          behavior: SnackBarBehavior.floating,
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
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(lang.t('location_saved_msg')), backgroundColor: AppColors.success),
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
          SnackBar(content: Text(e.toString().replaceAll('Exception: ', '')), backgroundColor: AppColors.danger),
        );
      }
    }
  }

  Future<void> _openLocationFilterSheet() async {
    final lang = context.read<LanguageProvider>();
    final userLocMap = context.read<AuthProvider>().currentUser?.currentLocation;
    final savedLoc = userLocMap != null ? UserLocationModel.fromJson(userLocMap) : null;

    String? tempDiv = _filterDivision;
    String? tempDist = _filterDistrict;
    String? tempUp = _filterUpazila;
    bool tempNearby = _useNearbyGps;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Padding(
          padding: EdgeInsets.fromLTRB(20, 20, 20, MediaQuery.of(ctx).viewInsets.bottom + 24),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  lang.t('filter_by_location_title'),
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 12),
                if (savedLoc != null && !savedLoc.isEmpty)
                  OutlinedButton.icon(
                    onPressed: () {
                      setModalState(() {
                        if (savedLoc.division.isNotEmpty) tempDiv = savedLoc.division;
                        if (savedLoc.district.isNotEmpty) tempDist = savedLoc.district;
                        if (savedLoc.upazila.isNotEmpty) tempUp = savedLoc.upazila;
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
                const SizedBox(height: 12),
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
                  const SizedBox(height: 8),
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
                const SizedBox(height: 14),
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
                    const SizedBox(width: 12),
                    Expanded(
                      flex: 2,
                      child: ElevatedButton(
                        onPressed: () {
                          Navigator.pop(ctx);
                          setState(() {
                            _filterDivision = tempDiv;
                            _filterDistrict = tempDist;
                            _filterUpazila = tempUp;
                            _useNearbyGps = tempNearby && _lat != null && _lng != null;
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
    );
  }

  Widget _buildHomeTab(AuthProvider auth) {
    final lang = context.watch<LanguageProvider>();
    final user = auth.currentUser;
    final name = user?.name.isNotEmpty == true ? user!.name : 'Karigor';

    return RefreshIndicator(
      color: AppColors.terracotta,
      onRefresh: _loadAllData,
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
                    '${lang.t('welcome_greeting')}, $name',
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: AppColors.ink),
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
                        _loadAllData();
                      },
                    ),
                    IconButton(
                      icon: const Icon(Icons.auto_awesome_outlined, color: AppColors.terracotta),
                      onPressed: () => Navigator.pushNamed(context, '/ai-chat'),
                    ),
                    const LanguageSwitchButton(isDark: false),
                    const SizedBox(width: 6),
                    InkWell(
                      onTap: () => Navigator.pushNamed(context, '/edit-profile').then((_) => _loadAllData()),
                      child: ProfileAvatar(
                        imageUrl: user?.primaryAvatarUrl,
                        name: name,
                        size: 38,
                        borderRadius: 19,
                        fallbackGradient: AppColors.terracottaGradient,
                      ),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 14),

            // Online / Offline Toggle
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: AppColors.panel,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: AppColors.line),
                boxShadow: AppTheme.softShadow,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _isOnline ? '🟢 ${lang.t('online')}' : '⚪ ${lang.t('offline')}',
                          style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.bold),
                        ),
                        Text(
                          _isOnline ? lang.t('status_available') : lang.t('status_unavailable'),
                          style: const TextStyle(fontSize: 11.5, color: AppColors.inkSoft),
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
            const SizedBox(height: 12),

            // Marketplace Banner for Karigor
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(44),
                side: const BorderSide(color: AppColors.slate),
                foregroundColor: AppColors.slate,
              ),
              icon: const Icon(Icons.storefront_outlined),
              label: Text(lang.t('browse_marketplace')),
              onPressed: () => Navigator.pushNamed(context, '/marketplace'),
            ),
            const SizedBox(height: 18),

            // Open Feed Search, Location Filter & Category Filter
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _searchCtrl,
                    textInputAction: TextInputAction.search,
                    decoration: InputDecoration(
                      hintText: lang.t('search_requests_hint'),
                      prefixIcon: const Icon(Icons.search, color: AppColors.terracotta),
                      suffixIcon: _searchCtrl.text.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.clear),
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
                const SizedBox(width: 8),
                Material(
                  color: AppColors.panel,
                  borderRadius: BorderRadius.circular(14),
                  child: IconButton(
                    tooltip: lang.t('filter_by_location_title'),
                    icon: Icon(
                      Icons.location_on_outlined,
                      color: (_filterDivision != null ||
                              _filterDistrict != null ||
                              _filterUpazila != null ||
                              _useNearbyGps)
                          ? AppColors.terracotta
                          : AppColors.slate,
                    ),
                    onPressed: _openLocationFilterSheet,
                  ),
                ),
              ],
            ),
            if (_filterDivision != null || _filterDistrict != null || _filterUpazila != null || _useNearbyGps)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    if (_filterDistrict != null || _filterUpazila != null || _filterDivision != null)
                      Chip(
                        label: Text(
                          [_filterUpazila, _filterDistrict, _filterDivision]
                              .where((e) => e != null && e.isNotEmpty)
                              .join(', '),
                          style: const TextStyle(fontSize: 11),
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
                        label: Text(lang.t('nearby_gps_toggle'), style: const TextStyle(fontSize: 11)),
                        onDeleted: () {
                          setState(() => _useNearbyGps = false);
                          _loadAllData();
                        },
                      ),
                  ],
                ),
              ),
            const SizedBox(height: 10),
            if (_categories.isNotEmpty)
              SizedBox(
                height: 36,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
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
                        padding: const EdgeInsets.only(right: 6),
                        child: FilterChip(
                          label: Text(lang.isBengali ? '${c['name_bn']}' : '${c['name_en']}'),
                          selected: active,
                          onSelected: (_) {
                            setState(() => _selectedCategorySlug = active ? null : slug);
                            _loadAllData();
                          },
                        ),
                      );
                    }),
                  ],
                ),
              ),
            const SizedBox(height: 16),

            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  '${lang.t('open_feed_title')} (${_openRequests.length})',
                  style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.bold, color: AppColors.ink),
                ),
              ],
            ),
            const SizedBox(height: 12),

            if (_openRequests.isEmpty)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: AppColors.panel,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.line),
                ),
                child: Text(
                  lang.t('no_new_requests'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: AppColors.inkSoft),
                ),
              )
            else
              ..._openRequests.map((sr) => _buildOpenServiceRequestCard(sr, lang)),
          ],
        ),
      ),
    );
  }

  Widget _buildOpenServiceRequestCard(ServiceRequestModel sr, LanguageProvider lang) {
    final alreadyApplied = sr.myApplication != null && sr.myApplication!['status'] == 'pending';

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () async {
          await Navigator.pushNamed(context, '/service-request-detail', arguments: sr.id);
          _loadAllData();
        },
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  ProfileAvatar(imageUrl: sr.seekerAvatarUrl, name: sr.seekerName, size: 38, borderRadius: 10),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(sr.title.isNotEmpty ? sr.title : sr.description,
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                        Text(
                          '${sr.seekerName}${sr.displayLocation.isNotEmpty ? ' · ${sr.displayLocation}' : ''}',
                          style: const TextStyle(fontSize: 11.5, color: AppColors.inkSoft),
                        ),
                      ],
                    ),
                  ),
                  if (sr.budgetAmount > 0)
                    Text('৳ ${sr.budgetAmount.toInt()}',
                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: AppColors.success)),
                ],
              ),
              const SizedBox(height: 8),
              if (sr.displayCategory(lang.isBengali).isNotEmpty)
                Text(
                  '${sr.displayCategory(lang.isBengali)}'
                  '${sr.displaySkill(lang.isBengali).isNotEmpty ? ' · ${sr.displaySkill(lang.isBengali)}' : ''}',
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.terracotta),
                ),
              const SizedBox(height: 6),
              Text(sr.description, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: AppColors.inkSoft)),
              const SizedBox(height: 10),
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: (alreadyApplied ? Colors.blue : AppColors.success).withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      alreadyApplied
                          ? lang.t('applied_badge')
                          : lang.trStatus(sr.status).toUpperCase(),
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.bold,
                        color: alreadyApplied ? Colors.blue : AppColors.success,
                      ),
                    ),
                  ),
                  const Spacer(),
                  Text(
                    '${sr.applicationsCount} ${lang.t('applicants_section')}',
                    style: const TextStyle(fontSize: 11.5, color: AppColors.inkSoft),
                  ),
                  const SizedBox(width: 4),
                  const Icon(Icons.chevron_right, size: 18, color: AppColors.inkSoft),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildJobsAndHistoryTab() {
    final lang = context.watch<LanguageProvider>();

    return RefreshIndicator(
      onRefresh: _loadAllData,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${lang.t('my_applications_title')} (${_myApplications.length})',
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            const SizedBox(height: 10),
            if (_myApplications.isEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: Text(lang.t('no_requests_found'), style: const TextStyle(color: AppColors.inkSoft)),
              )
            else
              ..._myApplications.map((app) => Card(
                    margin: const EdgeInsets.only(bottom: 10),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    child: ListTile(
                      title: Text(app.serviceRequestTitle, style: const TextStyle(fontWeight: FontWeight.bold)),
                      subtitle: Text(
                        '${app.seekerName} · ${lang.trStatus(app.status).toUpperCase()} · ৳${app.proposedAmount.toInt()}',
                      ),
                      trailing: app.status == 'pending'
                          ? TextButton(
                              onPressed: () async {
                                await ApiService.cancelServiceApplication(app.id);
                                _loadAllData();
                              },
                              child: Text(lang.t('cancel'), style: const TextStyle(color: AppColors.danger)),
                            )
                          : const Icon(Icons.chevron_right),
                      onTap: () async {
                        await Navigator.pushNamed(context, '/service-request-detail', arguments: app.serviceRequestId);
                        _loadAllData();
                      },
                    ),
                  )),

            const SizedBox(height: 18),
            Text('${lang.t('direct_requests_title')} (${_directRequests.length})',
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            const SizedBox(height: 10),
            if (_directRequests.isEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: Text(lang.t('no_new_requests'), style: const TextStyle(color: AppColors.inkSoft)),
              )
            else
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
                              Expanded(child: Text(dr.seekerName, style: const TextStyle(fontWeight: FontWeight.bold))),
                              Text('৳ ${dr.amount.toInt()}',
                                  style: const TextStyle(color: AppColors.success, fontWeight: FontWeight.bold)),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(dr.description, style: const TextStyle(fontSize: 12.5)),
                          const SizedBox(height: 6),
                          if (dr.status == 'pending')
                            Row(
                              children: [
                                Expanded(
                                  child: OutlinedButton(
                                    onPressed: () async {
                                      await ApiService.transitionDirectBookingRequest(dr.id, 'reject');
                                      _loadAllData();
                                    },
                                    child: Text(lang.t('decline_btn')),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: ElevatedButton(
                                    style: ElevatedButton.styleFrom(backgroundColor: AppColors.slate),
                                    onPressed: () async {
                                      await ApiService.transitionDirectBookingRequest(dr.id, 'accept');
                                      _loadAllData();
                                    },
                                    child: Text(lang.t('accept_btn')),
                                  ),
                                ),
                              ],
                            )
                          else
                            Text(lang.trStatus(dr.status).toUpperCase(),
                                style: const TextStyle(fontSize: 11.5, color: AppColors.inkSoft)),
                        ],
                      ),
                    ),
                  )),

            const SizedBox(height: 18),
            Text('${lang.t('my_bookings_title')} (${_bookings.length})',
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            const SizedBox(height: 10),
            if (_bookings.isEmpty)
              Text(lang.t('no_requests_found'), style: const TextStyle(color: AppColors.inkSoft))
            else
              ..._bookings.map((bk) => Card(
                    margin: const EdgeInsets.only(bottom: 10),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    child: ListTile(
                      leading: ProfileAvatar(imageUrl: bk.seekerAvatarUrl, name: bk.seekerName, size: 42, borderRadius: 12),
                      title: Text(
                        bk.serviceRequestTitle.isNotEmpty ? bk.serviceRequestTitle : bk.seekerName,
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      subtitle: Text('${bk.seekerName} · ${lang.trStatus(bk.status).toUpperCase()} · ৳${bk.agreedAmount.toInt()}'),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () async {
                        await Navigator.pushNamed(context, '/booking-detail', arguments: bk.id);
                        _loadAllData();
                      },
                    ),
                  )),
          ],
        ),
      ),
    );
  }

  Widget _buildRatingTab() {
    final lang = context.watch<LanguageProvider>();
    final rating = _myProfile?.rating ?? 0.0;
    final count = _myProfile?.reviewCount ?? _reviews.length;

    return RefreshIndicator(
      onRefresh: _loadAllData,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: AppColors.panel,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: AppColors.line),
              ),
              child: Column(
                children: [
                  Text(
                    rating.toStringAsFixed(1),
                    style: const TextStyle(fontSize: 38, fontWeight: FontWeight.bold, color: AppColors.brassDark),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '$count ${lang.t('reviews')}',
                    style: const TextStyle(fontSize: 13, color: AppColors.inkSoft),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            if (_reviews.isEmpty)
              Text(lang.t('no_reviews_yet'),
                  style: const TextStyle(color: AppColors.inkSoft))
            else
              ..._reviews.map((r) => Container(
                    margin: const EdgeInsets.only(bottom: 12),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: AppColors.panel,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: AppColors.line),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(r['seeker_name']?.toString() ?? 'Customer',
                                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5)),
                            Text('⭐ ${r['rating']}',
                                style: const TextStyle(fontWeight: FontWeight.bold, color: AppColors.brassDark)),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(r['comment']?.toString() ?? '', style: const TextStyle(fontSize: 12.5, color: AppColors.inkSoft)),
                      ],
                    ),
                  )),
          ],
        ),
      ),
    );
  }

  Widget _buildProfileTab(AuthProvider auth) {
    final lang = context.watch<LanguageProvider>();
    final user = auth.currentUser;
    final name = user?.name.isNotEmpty == true ? user!.name : 'Karigor';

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
            ),
            child: Row(
              children: [
                ProfileAvatar(
                  imageUrl: user?.primaryAvatarUrl,
                  name: name,
                  size: 56,
                  borderRadius: 28,
                  fallbackGradient: AppColors.terracottaGradient,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(name, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
                      Text(user?.email ?? '', style: const TextStyle(fontSize: 12.5, color: AppColors.inkSoft)),
                      if (_myProfile?.professionalTitle.isNotEmpty == true)
                        Text(_myProfile!.professionalTitle, style: const TextStyle(fontSize: 12, color: AppColors.terracotta)),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.edit_outlined, color: AppColors.terracotta),
                  onPressed: () => Navigator.pushNamed(context, '/edit-profile').then((_) => _loadAllData()),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.terracotta, minimumSize: const Size.fromHeight(46)),
            icon: const Icon(Icons.edit_outlined, size: 18),
            label: Text(lang.t('edit_profile_title')),
            onPressed: () => Navigator.pushNamed(context, '/edit-profile').then((_) => _loadAllData()),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(backgroundColor: AppColors.slate, minimumSize: const Size.fromHeight(46)),
                  icon: _isUpdatingLocation
                      ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                      : const Icon(Icons.my_location, size: 18),
                  label: Text(lang.t('auto_detect_btn')),
                  onPressed: _isUpdatingLocation ? null : _updateGPSLocation,
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(minimumSize: const Size(0, 46)),
                onPressed: () => Navigator.pushNamed(context, '/location-settings').then((_) => _loadAllData()),
                icon: const Icon(Icons.edit_location_alt_outlined, size: 18),
                label: Text(lang.t('location_settings_title')),
              ),
            ],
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
                    _loadAllData();
                  },
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.auto_awesome_outlined, color: AppColors.terracotta),
                  title: Text(lang.t('ai_banner_title')),
                  trailing: const Icon(Icons.arrow_forward_ios, size: 14),
                  onTap: () => Navigator.pushNamed(context, '/ai-chat'),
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

    return Scaffold(
      backgroundColor: AppColors.clayBg,
      appBar: _currentIndex == 0
          ? null
          : AppBar(
              backgroundColor: AppColors.panel,
              automaticallyImplyLeading: false,
              title: Text(
                _currentIndex == 1
                    ? lang.t('nav_jobs')
                    : _currentIndex == 2
                        ? lang.t('nav_rating')
                        : lang.t('profile_title'),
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
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: AppColors.terracotta))
          : _error != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(_error!, textAlign: TextAlign.center),
                        const SizedBox(height: 12),
                        ElevatedButton(onPressed: _loadAllData, child: Text(lang.t('retry'))),
                      ],
                    ),
                  ),
                )
              : SafeArea(
                  child: IndexedStack(
                    index: _currentIndex,
                    children: [
                      _buildHomeTab(auth),
                      _buildJobsAndHistoryTab(),
                      _buildRatingTab(),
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
          onTap: (i) => setState(() => _currentIndex = i),
          items: [
            BottomNavigationBarItem(icon: const Icon(Icons.home_outlined), activeIcon: const Icon(Icons.home), label: lang.t('nav_dashboard')),
            BottomNavigationBarItem(icon: const Icon(Icons.work_outline), activeIcon: const Icon(Icons.work), label: lang.t('nav_jobs')),
            BottomNavigationBarItem(icon: const Icon(Icons.star_outline), activeIcon: const Icon(Icons.star), label: lang.t('nav_rating')),
            BottomNavigationBarItem(icon: const Icon(Icons.person_outline), activeIcon: const Icon(Icons.person), label: lang.t('nav_profile')),
          ],
        ),
      ),
    );
  }
}
