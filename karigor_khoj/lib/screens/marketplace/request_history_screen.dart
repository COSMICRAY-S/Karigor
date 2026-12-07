import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../models/service_request_model.dart';
import '../../services/api_service.dart';
import '../../services/language_provider.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_components.dart';
import '../../widgets/service_cards.dart';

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
        title: Text(lang.t('request_history_title')),
        elevation: 0,
      ),
      body: Column(
        children: [
          Container(
            color: AppColors.panel,
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.lg,
              vertical: AppSpacing.sm,
            ),
            child: ResponsiveContentFrame(
              maxWidth: 820,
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
                  const SizedBox(width: AppSpacing.sm),
                  ChoiceChip(
                    label: Text(lang.t('archived_label')),
                    selected: _showArchived,
                    onSelected: (_) {
                      setState(() => _showArchived = true);
                      _load();
                    },
                  ),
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
                        onRetry: _load,
                      )
                    : _items.isEmpty
                        ? AppEmptyState(
                            icon: Icons.history_rounded,
                            title: lang.t('no_requests_found'),
                          )
                        : RefreshIndicator(
                            color: Theme.of(context).colorScheme.primary,
                            onRefresh: _load,
                            child: ListView.builder(
                              padding: const EdgeInsets.all(AppSpacing.lg),
                              itemCount: _items.length,
                              itemBuilder: (_, i) {
                                final sr = _items[i];
                                return ResponsiveContentFrame(
                                  maxWidth: 820,
                                  padding: const EdgeInsets.only(
                                    bottom: AppSpacing.md,
                                  ),
                                  child: ServiceRequestSummaryCard(
                                    request: sr,
                                    lang: lang,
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
