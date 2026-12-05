import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../models/service_request_model.dart';
import '../../services/api_service.dart';
import '../../services/language_provider.dart';
import '../../theme/app_theme.dart';

class RequestHistoryScreen extends StatefulWidget {
  const RequestHistoryScreen({super.key});

  @override
  State<RequestHistoryScreen> createState() => _RequestHistoryScreenState();
}

class _RequestHistoryScreenState extends State<RequestHistoryScreen> {
  bool _showArchived = false;
  List<ServiceRequestModel> _items = [];
  bool _isLoading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final res = await ApiService.getServiceRequests(
        mine: true,
        statusFilter: _showArchived ? null : 'completed,cancelled',
        isArchived: _showArchived,
        pageSize: 50,
      );
      if (!mounted) return;
      setState(() {
        _items = res.results;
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
  Widget build(BuildContext context) {
    final lang = context.watch<LanguageProvider>();

    return Scaffold(
      backgroundColor: AppColors.clayBg,
      appBar: AppBar(
        backgroundColor: AppColors.panel,
        foregroundColor: AppColors.ink,
        title: Text(lang.t('request_history_title'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
        elevation: 0,
      ),
      body: Column(
        children: [
          Container(
            color: AppColors.panel,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(
              children: [
                ChoiceChip(
                  label: Text(lang.trStatus('completed')),
                  selected: !_showArchived,
                  onSelected: (_) {
                    setState(() => _showArchived = false);
                    _load();
                  },
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: Text(lang.isEnglish ? 'Archived' : 'আর্কাইভ'),
                  selected: _showArchived,
                  onSelected: (_) {
                    setState(() => _showArchived = true);
                    _load();
                  },
                ),
              ],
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
                            Text(_error!),
                            const SizedBox(height: 10),
                            ElevatedButton(onPressed: _load, child: Text(lang.t('retry'))),
                          ],
                        ),
                      )
                    : _items.isEmpty
                        ? Center(
                            child: Text(lang.t('no_requests_found'), style: const TextStyle(color: AppColors.inkSoft)),
                          )
                        : RefreshIndicator(
                            onRefresh: _load,
                            child: ListView.builder(
                              padding: const EdgeInsets.all(16),
                              itemCount: _items.length,
                              itemBuilder: (_, i) {
                                final sr = _items[i];
                                return Card(
                                  margin: const EdgeInsets.only(bottom: 12),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                                  child: ListTile(
                                    title: Text(sr.title.isNotEmpty ? sr.title : sr.description,
                                        style: const TextStyle(fontWeight: FontWeight.bold)),
                                    subtitle: Text(
                                      '${lang.trStatus(sr.status)} · ৳${sr.budgetAmount.toInt()}'
                                      '${sr.selectedKarigorName.isNotEmpty ? ' · ${sr.selectedKarigorName}' : ''}',
                                    ),
                                    trailing: const Icon(Icons.chevron_right),
                                    onTap: () async {
                                      await Navigator.pushNamed(
                                        context,
                                        '/service-request-detail',
                                        arguments: sr.id,
                                      );
                                      _load();
                                    },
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
