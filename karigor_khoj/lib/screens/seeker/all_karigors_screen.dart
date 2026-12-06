import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../models/location_model.dart';
import '../../models/provider_model.dart';
import '../../services/api_service.dart';
import '../../services/auth_provider.dart';
import '../../services/language_provider.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_components.dart';
import '../../widgets/bangladesh_location_selector.dart';
import '../../widgets/provider_card.dart';

class AllKarigorsScreen extends StatefulWidget {
  final String? initialCategory;
  final String? title;
  final bool embedded;

  const AllKarigorsScreen({
    super.key,
    this.initialCategory,
    this.title,
    this.embedded = false,
  });

  @override
  State<AllKarigorsScreen> createState() => _AllKarigorsScreenState();
}

class _AllKarigorsScreenState extends State<AllKarigorsScreen> {
  final _searchCtrl = TextEditingController();
  final _locationCtrl = TextEditingController();

  String? _selectedCategory;
  String? _filterDivision;
  String? _filterDistrict;
  String? _filterUpazila;
  bool _useNearbyGps = false;
  double? _lat;
  double? _lng;
  String _currentSort = 'status';
  bool _onlineOnly = false;

  List<Map<String, dynamic>> _categories = [];
  List<ProviderModel> _providers = [];
  int _page = 1;
  bool _hasNext = false;
  bool _isLoading = true;
  bool _isLoadingMore = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _selectedCategory = widget.initialCategory;
    _loadCategories();
    _fetchProviders(reset: true);
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _locationCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadCategories() async {
    try {
      final cats = await ApiService.getCategories();
      if (mounted && cats.isNotEmpty) {
        setState(() => _categories = cats);
      }
    } catch (_) {}
  }

  Future<void> _openLocationFilterSheet() async {
    final lang = context.read<LanguageProvider>();
    final userLocMap = context.read<AuthProvider>().currentUser?.currentLocation;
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
                            _fetchProviders(reset: true);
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
                              if (_useNearbyGps) _currentSort = 'distance';
                            });
                            _fetchProviders(reset: true);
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

  Future<void> _fetchProviders({required bool reset}) async {
    if (reset) {
      setState(() {
        _page = 1;
        _isLoading = true;
        _error = null;
      });
    } else {
      if (_isLoadingMore || !_hasNext) return;
      setState(() => _isLoadingMore = true);
    }

    try {
      final targetPage = reset ? 1 : _page + 1;
      final res = await ApiService.getProvidersPaged(
        search: _searchCtrl.text,
        category: _selectedCategory,
        location: _locationCtrl.text,
        division: _filterDivision,
        district: _filterDistrict,
        upazila: _filterUpazila,
        lat: _useNearbyGps ? _lat : null,
        lng: _useNearbyGps ? _lng : null,
        isOnline: _onlineOnly ? true : null,
        sort: _currentSort,
        page: targetPage,
        pageSize: 15,
      );
      if (!mounted) return;
      setState(() {
        if (reset) {
          _providers = res.results;
        } else {
          _providers.addAll(res.results);
        }
        _page = targetPage;
        _hasNext = res.hasNext;
        _isLoading = false;
        _isLoadingMore = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString().replaceAll('Exception: ', '');
        _isLoading = false;
        _isLoadingMore = false;
      });
    }
  }

  Widget _buildContent(BuildContext context, LanguageProvider lang) {
    final filterItems = <Map<String, String>>[
      {'label': lang.t('cat_all'), 'value': ''},
      if (_categories.isNotEmpty)
        ..._categories.map(
          (c) => {
            'label': '${lang.isBengali ? c['name_bn'] : c['name_en']}'.trim(),
            'value': '${c['slug'] ?? c['name_bn'] ?? ''}',
          },
        )
      else ...[
        {'label': lang.t('cat_gas'), 'value': 'গ্যাস'},
        {'label': lang.t('cat_electrician'), 'value': 'ইলেকট্রিক'},
        {'label': lang.t('cat_plumber'), 'value': 'প্লাম্ব'},
        {'label': lang.t('cat_carpenter'), 'value': 'কাঠ'},
        {'label': lang.t('cat_ac'), 'value': 'ac'},
        {'label': lang.t('cat_painter'), 'value': 'রং'},
      ],
    ];

    final sortOptions = [
      {'label': lang.t('sort_status'), 'value': 'status'},
      {'label': lang.t('sort_rating'), 'value': 'rating'},
      {'label': lang.t('sort_rate'), 'value': 'hourly_rate'},
      {'label': lang.t('sort_experience'), 'value': 'experience'},
      {'label': lang.t('sort_distance'), 'value': 'distance'},
    ];

    return Column(
      children: [
        Container(
          color: AppColors.panel,
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.sm,
            AppSpacing.lg,
            AppSpacing.sm,
          ),
          child: ResponsiveContentFrame(
            maxWidth: 920,
            child: Column(
              children: [
                TextField(
                  controller: _searchCtrl,
                  textInputAction: TextInputAction.search,
                  decoration: InputDecoration(
                    hintText: lang.t('search_karigor_hint'),
                    prefixIcon:
                        const Icon(Icons.search_rounded, color: AppColors.terracotta),
                    suffixIcon: _searchCtrl.text.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.clear_rounded, size: 18),
                            onPressed: () {
                              _searchCtrl.clear();
                              _fetchProviders(reset: true);
                            },
                          )
                        : null,
                    filled: true,
                    fillColor: AppColors.clayBg,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.md,
                      vertical: 10,
                    ),
                  ),
                  onSubmitted: (_) => _fetchProviders(reset: true),
                ),
                const SizedBox(height: AppSpacing.sm),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _locationCtrl,
                        textInputAction: TextInputAction.search,
                        decoration: InputDecoration(
                          hintText: lang.t('filter_location_hint'),
                          prefixIcon:
                              const Icon(Icons.location_on_outlined, size: 18),
                          filled: true,
                          fillColor: AppColors.clayBg,
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 10,
                          ),
                        ),
                        onSubmitted: (_) => _fetchProviders(reset: true),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    FilterChip(
                      label: Text(
                        lang.t('online_only'),
                        style: const TextStyle(fontSize: 12),
                      ),
                      selected: _onlineOnly,
                      selectedColor: AppColors.successSoft,
                      checkmarkColor: AppColors.success,
                      onSelected: (val) {
                        setState(() => _onlineOnly = val);
                        _fetchProviders(reset: true);
                      },
                    ),
                    const SizedBox(width: AppSpacing.xxs),
                    IconButton(
                      icon: Icon(
                        Icons.tune_rounded,
                        color: (_filterDivision != null ||
                                _filterDistrict != null ||
                                _filterUpazila != null ||
                                _useNearbyGps)
                            ? AppColors.terracotta
                            : AppColors.slate,
                      ),
                      tooltip: lang.t('filter_by_location_title'),
                      onPressed: _openLocationFilterSheet,
                    ),
                  ],
                ),
                if (_filterDistrict != null ||
                    _filterUpazila != null ||
                    _filterDivision != null ||
                    _useNearbyGps)
                  Padding(
                    padding: const EdgeInsets.only(top: AppSpacing.xs),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Wrap(
                        spacing: AppSpacing.xs,
                        runSpacing: AppSpacing.xxs,
                        children: [
                          if (_filterDivision != null)
                            Chip(
                              label: Text(
                                _filterDivision!,
                                style: const TextStyle(fontSize: 11.5),
                              ),
                              onDeleted: () {
                                setState(() {
                                  _filterDivision = null;
                                  _filterDistrict = null;
                                  _filterUpazila = null;
                                });
                                _fetchProviders(reset: true);
                              },
                            ),
                          if (_filterDistrict != null)
                            Chip(
                              label: Text(
                                _filterDistrict!,
                                style: const TextStyle(fontSize: 11.5),
                              ),
                              onDeleted: () {
                                setState(() {
                                  _filterDistrict = null;
                                  _filterUpazila = null;
                                });
                                _fetchProviders(reset: true);
                              },
                            ),
                          if (_filterUpazila != null)
                            Chip(
                              label: Text(
                                _filterUpazila!,
                                style: const TextStyle(fontSize: 11.5),
                              ),
                              onDeleted: () {
                                setState(() => _filterUpazila = null);
                                _fetchProviders(reset: true);
                              },
                            ),
                          if (_useNearbyGps)
                            Chip(
                              label: Text(
                                lang.t('nearby_gps_toggle'),
                                style: const TextStyle(fontSize: 11.5),
                              ),
                              onDeleted: () {
                                setState(() {
                                  _useNearbyGps = false;
                                  if (_currentSort == 'distance') {
                                    _currentSort = 'status';
                                  }
                                });
                                _fetchProviders(reset: true);
                              },
                            ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        Container(
          color: AppColors.panel,
          padding: const EdgeInsets.only(bottom: AppSpacing.sm),
          child: SizedBox(
            height: 36,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
              itemCount: filterItems.length,
              separatorBuilder: (_, __) => const SizedBox(width: AppSpacing.sm),
              itemBuilder: (context, i) {
                final item = filterItems[i];
                final val = item['value']!;
                final isSelected =
                    (_selectedCategory == null && val.isEmpty) ||
                        (_selectedCategory == val);
                return FilterChip(
                  label: Text(item['label']!),
                  selected: isSelected,
                  selectedColor: AppColors.terracotta,
                  backgroundColor: AppColors.panel,
                  side: BorderSide(
                    color: isSelected ? AppColors.terracotta : AppColors.line,
                  ),
                  labelStyle: TextStyle(
                    color: isSelected ? Colors.white : AppColors.inkSoft,
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                  showCheckmark: false,
                  onSelected: (_) {
                    setState(() => _selectedCategory = val.isEmpty ? null : val);
                    _fetchProviders(reset: true);
                  },
                );
              },
            ),
          ),
        ),
        Container(
          color: AppColors.panel,
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            2,
            AppSpacing.lg,
            AppSpacing.md,
          ),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                Text(
                  '${lang.t('sort_by')}: ',
                  style: AppTextStyles.caption.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                ...sortOptions.map((opt) {
                  final active = _currentSort == opt['value'];
                  return Padding(
                    padding: const EdgeInsets.only(right: AppSpacing.xs),
                    child: ChoiceChip(
                      label: Text(
                        opt['label']!,
                        style: const TextStyle(fontSize: 11.5),
                      ),
                      selected: active,
                      selectedColor: AppColors.slate,
                      labelStyle: TextStyle(
                        color: active ? Colors.white : AppColors.inkSoft,
                      ),
                      onSelected: (_) {
                        setState(() => _currentSort = opt['value']!);
                        _fetchProviders(reset: true);
                      },
                    ),
                  );
                }),
              ],
            ),
          ),
        ),
        const Divider(height: 1, color: AppColors.line),
        Expanded(
          child: _isLoading
              ? const AppLoadingState()
              : _error != null
                  ? AppErrorState(
                      message: _error!,
                      retryLabel: lang.t('retry'),
                      onRetry: () => _fetchProviders(reset: true),
                    )
                  : _providers.isEmpty
                      ? AppEmptyState(
                          icon: Icons.person_search_outlined,
                          title: lang.t('no_karigors_found'),
                          actionLabel: lang.t('clear_filters_btn'),
                          onAction: () {
                            _searchCtrl.clear();
                            _locationCtrl.clear();
                            setState(() {
                              _selectedCategory = null;
                              _filterDivision = null;
                              _filterDistrict = null;
                              _filterUpazila = null;
                              _onlineOnly = false;
                              _useNearbyGps = false;
                            });
                            _fetchProviders(reset: true);
                          },
                        )
                      : RefreshIndicator(
                          color: AppColors.terracotta,
                          onRefresh: () => _fetchProviders(reset: true),
                          child: ListView.builder(
                            padding: const EdgeInsets.all(AppSpacing.lg),
                            itemCount: _providers.length + (_hasNext ? 1 : 0),
                            itemBuilder: (context, i) {
                              if (i == _providers.length) {
                                return Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: AppSpacing.md,
                                  ),
                                  child: Center(
                                    child: _isLoadingMore
                                        ? const CircularProgressIndicator(
                                            color: AppColors.terracotta,
                                          )
                                        : OutlinedButton(
                                            onPressed: () =>
                                                _fetchProviders(reset: false),
                                            child: Text(lang.t('load_more')),
                                          ),
                                  ),
                                );
                              }
                              final p = _providers[i];
                              return ResponsiveContentFrame(
                                maxWidth: 920,
                                padding: const EdgeInsets.only(
                                  bottom: AppSpacing.md,
                                ),
                                child: ProviderCard(
                                  provider: p,
                                  onTap: () => Navigator.pushNamed(
                                    context,
                                    '/provider-detail',
                                    arguments: p.id,
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LanguageProvider>();
    final content = _buildContent(context, lang);

    if (widget.embedded) {
      return ColoredBox(
        color: AppColors.clayBg,
        child: content,
      );
    }

    return Scaffold(
      backgroundColor: AppColors.clayBg,
      appBar: AppBar(
        backgroundColor: AppColors.panel,
        foregroundColor: AppColors.ink,
        title: Text(widget.title ?? lang.t('marketplace_title')),
        elevation: 0,
      ),
      body: content,
    );
  }
}
