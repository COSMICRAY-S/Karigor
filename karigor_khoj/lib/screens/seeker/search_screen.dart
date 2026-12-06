import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../models/provider_model.dart';
import '../../services/api_service.dart';
import '../../services/language_provider.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_components.dart';
import '../../widgets/bangladesh_location_selector.dart';
import '../../widgets/provider_card.dart';

class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final _searchController = TextEditingController();
  List<ProviderModel> _results = [];
  String _sort = 'rating';
  String? _filterDivision;
  String? _filterDistrict;
  String? _filterUpazila;
  bool _isLoading = false;
  bool _hasSearched = false;
  String? _error;

  Future<void> _search(String query) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty &&
        _filterDivision == null &&
        _filterDistrict == null &&
        _filterUpazila == null) {
      return;
    }
    setState(() {
      _isLoading = true;
      _hasSearched = true;
      _error = null;
    });

    try {
      final paged = await ApiService.getProvidersPaged(
        search: trimmed.isNotEmpty ? trimmed : null,
        division: _filterDivision,
        district: _filterDistrict,
        upazila: _filterUpazila,
        sort: _sort,
        page: 1,
        pageSize: 30,
      );
      if (!mounted) return;
      setState(() {
        _results = paged.results;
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

  Future<void> _openLocationFilter() async {
    final lang = context.read<LanguageProvider>();
    String? tempDiv = _filterDivision;
    String? tempDist = _filterDistrict;
    String? tempUp = _filterUpazila;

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
          child: ResponsiveContentFrame(
            maxWidth: 520,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(lang.t('filter_by_location_title'), style: AppTextStyles.h2),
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
                          });
                          if (_searchController.text.trim().isNotEmpty) {
                            _search(_searchController.text);
                          }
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
                          });
                          _search(_searchController.text);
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

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LanguageProvider>();

    return Scaffold(
      backgroundColor: AppColors.clayBg,
      appBar: AppBar(
        backgroundColor: AppColors.panel,
        foregroundColor: AppColors.ink,
        elevation: 0,
        title: TextField(
          controller: _searchController,
          autofocus: true,
          style: const TextStyle(color: AppColors.ink),
          cursorColor: AppColors.terracotta,
          decoration: InputDecoration(
            hintText: lang.t('search_karigor_hint'),
            hintStyle: const TextStyle(color: AppColors.inkSoft, fontSize: 13.5),
            border: InputBorder.none,
            enabledBorder: InputBorder.none,
            focusedBorder: InputBorder.none,
            fillColor: Colors.transparent,
          ),
          onSubmitted: _search,
        ),
        actions: [
          IconButton(
            icon: Icon(
              Icons.location_on_outlined,
              color: (_filterDivision != null || _filterDistrict != null)
                  ? AppColors.terracotta
                  : AppColors.slate,
            ),
            tooltip: lang.t('filter_by_location_title'),
            onPressed: _openLocationFilter,
          ),
          IconButton(
            icon: const Icon(Icons.search_rounded, color: AppColors.terracotta),
            onPressed: () => _search(_searchController.text),
          ),
        ],
      ),
      body: Column(
        children: [
          Container(
            color: AppColors.panel,
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.lg,
              vertical: AppSpacing.xs,
            ),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _sortChip(lang.t('sort_rating'), 'rating'),
                  const SizedBox(width: AppSpacing.xs),
                  _sortChip(lang.t('sort_status'), 'status'),
                  const SizedBox(width: AppSpacing.xs),
                  _sortChip(lang.t('sort_rate'), 'hourly_rate'),
                  const SizedBox(width: AppSpacing.xs),
                  _sortChip(lang.t('sort_experience'), 'experience'),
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
                        onRetry: () => _search(_searchController.text),
                      )
                    : !_hasSearched
                        ? AppEmptyState(
                            icon: Icons.search_rounded,
                            title: lang.t('browse_marketplace'),
                            subtitle: lang.t('search_karigor_hint'),
                          )
                        : _results.isEmpty
                            ? AppEmptyState(
                                icon: Icons.person_search_outlined,
                                title: lang.t('no_karigors_found'),
                              )
                            : ListView.builder(
                                padding: const EdgeInsets.all(AppSpacing.lg),
                                itemCount: _results.length,
                                itemBuilder: (_, i) => ResponsiveContentFrame(
                                  maxWidth: 820,
                                  padding: const EdgeInsets.only(
                                    bottom: AppSpacing.md,
                                  ),
                                  child: ProviderCard(
                                    provider: _results[i],
                                    onTap: () => Navigator.pushNamed(
                                      context,
                                      '/provider-detail',
                                      arguments: _results[i].id,
                                    ),
                                  ),
                                ),
                              ),
          ),
        ],
      ),
    );
  }

  Widget _sortChip(String label, String key) {
    final active = _sort == key;
    return ChoiceChip(
      label: Text(label, style: const TextStyle(fontSize: 11.5)),
      selected: active,
      selectedColor: AppColors.slate,
      labelStyle: TextStyle(color: active ? Colors.white : AppColors.inkSoft),
      onSelected: (_) {
        setState(() => _sort = key);
        if (_searchController.text.trim().isNotEmpty) {
          _search(_searchController.text);
        }
      },
    );
  }
}
