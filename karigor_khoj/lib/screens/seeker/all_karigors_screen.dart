import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../models/provider_model.dart';
import '../../services/api_service.dart';
import '../../services/language_provider.dart';
import '../../theme/app_theme.dart';
import '../../widgets/provider_card.dart';

class AllKarigorsScreen extends StatefulWidget {
  final String? initialCategory;
  final String? title;

  const AllKarigorsScreen({
    super.key,
    this.initialCategory,
    this.title,
  });

  @override
  State<AllKarigorsScreen> createState() => _AllKarigorsScreenState();
}

class _AllKarigorsScreenState extends State<AllKarigorsScreen> {
  final _searchCtrl = TextEditingController();
  final _locationCtrl = TextEditingController();

  String? _selectedCategory;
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

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LanguageProvider>();

    final filterItems = <Map<String, String>>[
      {'label': lang.t('cat_all'), 'value': ''},
      if (_categories.isNotEmpty)
        ..._categories.map((c) => {
              'label': '${c['icon'] ?? ''} ${lang.isBengali ? c['name_bn'] : c['name_en']}'.trim(),
              'value': '${c['slug'] ?? c['name_bn'] ?? ''}',
            })
      else ...[
        {'label': '🔥 ${lang.t('cat_gas')}', 'value': 'গ্যাস'},
        {'label': '🔌 ${lang.t('cat_electrician')}', 'value': 'ইলেকট্রিক'},
        {'label': '🚰 ${lang.t('cat_plumber')}', 'value': 'প্লাম্ব'},
        {'label': '🪚 ${lang.t('cat_carpenter')}', 'value': 'কাঠ'},
        {'label': '❄️ ${lang.t('cat_ac')}', 'value': 'ac'},
        {'label': '🎨 ${lang.t('cat_painter')}', 'value': 'রং'},
      ],
    ];

    final sortOptions = [
      {'label': lang.t('sort_status'), 'value': 'status'},
      {'label': lang.t('sort_rating'), 'value': 'rating'},
      {'label': lang.t('sort_rate'), 'value': 'hourly_rate'},
      {'label': lang.t('sort_experience'), 'value': 'experience'},
      {'label': lang.t('sort_distance'), 'value': 'distance'},
    ];

    return Scaffold(
      backgroundColor: AppColors.clayBg,
      appBar: AppBar(
        backgroundColor: AppColors.panel,
        foregroundColor: AppColors.ink,
        title: Text(
          widget.title ?? lang.t('marketplace_title'),
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17),
        ),
        elevation: 0,
      ),
      body: Column(
        children: [
          // Search + Location Filter Bar
          Container(
            color: AppColors.panel,
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 8),
            child: Column(
              children: [
                TextField(
                  controller: _searchCtrl,
                  textInputAction: TextInputAction.search,
                  decoration: InputDecoration(
                    hintText: lang.t('search_karigor_hint'),
                    prefixIcon: const Icon(Icons.search, color: AppColors.terracotta),
                    suffixIcon: _searchCtrl.text.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.clear, size: 18),
                            onPressed: () {
                              _searchCtrl.clear();
                              _fetchProviders(reset: true);
                            },
                          )
                        : null,
                    filled: true,
                    fillColor: AppColors.clayBg,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  ),
                  onSubmitted: (_) => _fetchProviders(reset: true),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _locationCtrl,
                        textInputAction: TextInputAction.search,
                        decoration: InputDecoration(
                          hintText: lang.t('filter_location_hint'),
                          prefixIcon: const Icon(Icons.location_on_outlined, size: 18),
                          filled: true,
                          fillColor: AppColors.clayBg,
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                        ),
                        onSubmitted: (_) => _fetchProviders(reset: true),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilterChip(
                      label: Text(lang.t('online_only'), style: const TextStyle(fontSize: 11.5)),
                      selected: _onlineOnly,
                      selectedColor: AppColors.success.withValues(alpha: 0.2),
                      checkmarkColor: AppColors.success,
                      onSelected: (val) {
                        setState(() => _onlineOnly = val);
                        _fetchProviders(reset: true);
                      },
                    ),
                    const SizedBox(width: 4),
                    IconButton(
                      icon: const Icon(Icons.tune, color: AppColors.terracotta),
                      tooltip: lang.t('retry'),
                      onPressed: () => _fetchProviders(reset: true),
                    ),
                  ],
                ),
              ],
            ),
          ),

          // Category Filter Chips
          Container(
            color: AppColors.panel,
            padding: const EdgeInsets.only(bottom: 8),
            child: SizedBox(
              height: 36,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                itemCount: filterItems.length,
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (context, i) {
                  final item = filterItems[i];
                  final val = item['value']!;
                  final isSelected =
                      (_selectedCategory == null && val.isEmpty) || (_selectedCategory == val);
                  return FilterChip(
                    label: Text(item['label']!),
                    selected: isSelected,
                    selectedColor: AppColors.terracotta,
                    backgroundColor: AppColors.panel,
                    side: BorderSide(color: isSelected ? AppColors.terracotta : AppColors.line),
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

          // Sort Row
          Container(
            color: AppColors.panel,
            padding: const EdgeInsets.fromLTRB(16, 2, 16, 10),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  Text(
                    '${lang.t('sort_by')}: ',
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppColors.inkSoft),
                  ),
                  ...sortOptions.map((opt) {
                    final active = _currentSort == opt['value'];
                    return Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ChoiceChip(
                        label: Text(opt['label']!, style: const TextStyle(fontSize: 11)),
                        selected: active,
                        selectedColor: AppColors.slate,
                        labelStyle: TextStyle(color: active ? Colors.white : AppColors.inkSoft),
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

          // Providers List
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator(color: AppColors.terracotta))
                : _error != null
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.error_outline, size: 42, color: AppColors.danger),
                              const SizedBox(height: 8),
                              Text(_error!, textAlign: TextAlign.center),
                              const SizedBox(height: 12),
                              ElevatedButton(
                                onPressed: () => _fetchProviders(reset: true),
                                child: Text(lang.t('retry')),
                              ),
                            ],
                          ),
                        ),
                      )
                    : _providers.isEmpty
                        ? Center(
                            child: Padding(
                              padding: const EdgeInsets.all(24),
                              child: Text(
                                lang.t('no_karigors_found'),
                                textAlign: TextAlign.center,
                                style: const TextStyle(fontSize: 13.5, color: AppColors.inkSoft),
                              ),
                            ),
                          )
                        : RefreshIndicator(
                            color: AppColors.terracotta,
                            onRefresh: () => _fetchProviders(reset: true),
                            child: ListView.builder(
                              padding: const EdgeInsets.all(16),
                              itemCount: _providers.length + (_hasNext ? 1 : 0),
                              itemBuilder: (context, i) {
                                if (i == _providers.length) {
                                  return Padding(
                                    padding: const EdgeInsets.symmetric(vertical: 12),
                                    child: Center(
                                      child: _isLoadingMore
                                          ? const CircularProgressIndicator(color: AppColors.terracotta)
                                          : OutlinedButton(
                                              onPressed: () => _fetchProviders(reset: false),
                                              child: Text(lang.t('load_more')),
                                            ),
                                    ),
                                  );
                                }
                                final p = _providers[i];
                                return Padding(
                                  padding: const EdgeInsets.only(bottom: 12),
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
      ),
    );
  }
}
