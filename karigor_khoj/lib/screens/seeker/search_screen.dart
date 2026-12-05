import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../models/provider_model.dart';
import '../../services/api_service.dart';
import '../../services/language_provider.dart';
import '../../theme/app_theme.dart';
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
  bool _isLoading = false;
  bool _hasSearched = false;
  String? _error;

  Future<void> _search(String query) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return;
    setState(() {
      _isLoading = true;
      _hasSearched = true;
      _error = null;
    });

    try {
      final paged = await ApiService.getProvidersPaged(
        search: trimmed,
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
            icon: const Icon(Icons.search, color: AppColors.terracotta),
            onPressed: () => _search(_searchController.text),
          ),
        ],
      ),
      body: Column(
        children: [
          Container(
            color: AppColors.panel,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _sortChip(lang.t('sort_rating'), 'rating'),
                  const SizedBox(width: 6),
                  _sortChip(lang.t('sort_status'), 'status'),
                  const SizedBox(width: 6),
                  _sortChip(lang.t('sort_rate'), 'hourly_rate'),
                  const SizedBox(width: 6),
                  _sortChip(lang.t('sort_experience'), 'experience'),
                ],
              ),
            ),
          ),
          const Divider(height: 1, color: AppColors.line),
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator(color: AppColors.terracotta))
                : _error != null
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(_error!, textAlign: TextAlign.center),
                            const SizedBox(height: 10),
                            ElevatedButton(
                              onPressed: () => _search(_searchController.text),
                              child: Text(lang.t('retry')),
                            ),
                          ],
                        ),
                      )
                    : !_hasSearched
                        ? Center(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                const Icon(Icons.search, size: 64, color: AppColors.inkSoft),
                                const SizedBox(height: 12),
                                Text(
                                  lang.t('search_karigor_hint'),
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(color: AppColors.inkSoft, fontSize: 14),
                                ),
                              ],
                            ),
                          )
                        : _results.isEmpty
                            ? Center(
                                child: Text(
                                  lang.t('no_karigors_found'),
                                  style: const TextStyle(color: AppColors.inkSoft),
                                ),
                              )
                            : ListView.builder(
                                padding: const EdgeInsets.all(16),
                                itemCount: _results.length,
                                itemBuilder: (_, i) => Padding(
                                  padding: const EdgeInsets.only(bottom: 12),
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
