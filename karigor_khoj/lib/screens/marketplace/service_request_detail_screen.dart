import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../models/service_request_model.dart';
import '../../services/api_service.dart';
import '../../services/auth_provider.dart';
import '../../services/language_provider.dart';
import '../../theme/app_theme.dart';
import '../../widgets/profile_avatar.dart';
import '../seeker/karigor_direct_chat_screen.dart';
import 'service_request_form_screen.dart';

class ServiceRequestDetailScreen extends StatefulWidget {
  final int requestId;

  const ServiceRequestDetailScreen({super.key, required this.requestId});

  @override
  State<ServiceRequestDetailScreen> createState() => _ServiceRequestDetailScreenState();
}

class _ServiceRequestDetailScreenState extends State<ServiceRequestDetailScreen> {
  ServiceRequestModel? _request;
  List<ServiceApplicationModel> _applicants = [];
  bool _isLoading = true;
  bool _isBusy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    final currentUser = context.read<AuthProvider>().currentUser;
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final req = await ApiService.getServiceRequestById(widget.requestId);
      List<ServiceApplicationModel> apps = [];
      if (currentUser != null && req.seekerId == currentUser.id) {
        apps = await ApiService.getServiceRequestApplications(req.id);
      }
      if (!mounted) return;
      setState(() {
        _request = req;
        _applicants = apps;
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

  Future<bool> _confirmDialog(String title, String message) async {
    final lang = context.read<LanguageProvider>();
    final res = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(lang.t('cancel'))),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.terracotta),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('OK'),
          ),
        ],
      ),
    );
    return res == true;
  }

  Future<void> _acceptApplicant(ServiceApplicationModel app) async {
    final lang = context.read<LanguageProvider>();
    final ok = await _confirmDialog(lang.t('confirm_accept_title'), lang.t('confirm_accept_msg'));
    if (!ok) return;

    setState(() => _isBusy = true);
    try {
      await ApiService.acceptServiceApplication(app.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${app.karigorName} accepted!'),
          backgroundColor: AppColors.success,
        ),
      );
      await _loadData();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString().replaceAll('Exception: ', '')), backgroundColor: AppColors.danger),
        );
      }
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _rejectApplicant(ServiceApplicationModel app) async {
    setState(() => _isBusy = true);
    try {
      await ApiService.rejectServiceApplication(app.id);
      await _loadData();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString().replaceAll('Exception: ', '')), backgroundColor: AppColors.danger),
        );
      }
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _showApplySheet(ServiceRequestModel req) async {
    final lang = context.read<LanguageProvider>();
    final amountCtrl = TextEditingController(
      text: req.budgetAmount > 0 ? req.budgetAmount.toStringAsFixed(0) : '',
    );
    final durationCtrl = TextEditingController();
    final msgCtrl = TextEditingController();

    final submitted = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(20, 20, 20, MediaQuery.of(ctx).viewInsets.bottom + 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(lang.t('apply_now_btn'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 12),
            TextField(
              controller: amountCtrl,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(labelText: lang.t('proposed_budget_label'), prefixText: '৳ '),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: durationCtrl,
              decoration: InputDecoration(labelText: lang.t('estimated_duration_label')),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: msgCtrl,
              maxLines: 3,
              decoration: InputDecoration(labelText: lang.t('proposal_message_label')),
            ),
            const SizedBox(height: 16),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: AppColors.terracotta),
              onPressed: () async {
                final amount = double.tryParse(amountCtrl.text.trim());
                if (amountCtrl.text.trim().isNotEmpty && (amount == null || amount < 0)) {
                  ScaffoldMessenger.of(ctx).showSnackBar(
                    const SnackBar(content: Text('Enter a valid amount'), backgroundColor: AppColors.danger),
                  );
                  return;
                }
                try {
                  await ApiService.applyToServiceRequest(
                    req.id,
                    proposedAmount: amount,
                    message: msgCtrl.text,
                    estimatedDuration: durationCtrl.text,
                  );
                  if (ctx.mounted) Navigator.pop(ctx, true);
                } catch (e) {
                  if (ctx.mounted) {
                    ScaffoldMessenger.of(ctx).showSnackBar(
                      SnackBar(
                        content: Text(e.toString().replaceAll('Exception: ', '')),
                        backgroundColor: AppColors.danger,
                      ),
                    );
                  }
                }
              },
              child: Text(lang.t('submit_application_btn')),
            ),
          ],
        ),
      ),
    );
    if (submitted == true) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Application submitted!'), backgroundColor: AppColors.success),
        );
      }
      _loadData();
    }
  }

  Future<void> _withdrawApplication(int appId) async {
    final lang = context.read<LanguageProvider>();
    final ok = await _confirmDialog(lang.t('withdraw_app_btn'), 'Withdraw your pending application?');
    if (!ok) return;
    setState(() => _isBusy = true);
    try {
      await ApiService.cancelServiceApplication(appId);
      await _loadData();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString().replaceAll('Exception: ', '')), backgroundColor: AppColors.danger),
        );
      }
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _runStatusAction(Future<ServiceRequestModel> Function() actionFn, {String? confirmMsg}) async {
    if (confirmMsg != null) {
      final ok = await _confirmDialog('Confirm Action', confirmMsg);
      if (!ok) return;
    }
    setState(() => _isBusy = true);
    try {
      await actionFn();
      await _loadData();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString().replaceAll('Exception: ', '')), backgroundColor: AppColors.danger),
        );
      }
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _deleteRequest(ServiceRequestModel req) async {
    final lang = context.read<LanguageProvider>();
    final ok = await _confirmDialog(lang.t('delete_request_btn'), 'Permanently delete this service request?');
    if (!ok) return;
    setState(() => _isBusy = true);
    try {
      await ApiService.deleteServiceRequest(req.id);
      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() => _isBusy = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString().replaceAll('Exception: ', '')), backgroundColor: AppColors.danger),
        );
      }
    }
  }

  Color _statusColor(String status) {
    switch (status) {
      case 'open':
        return AppColors.success;
      case 'pending':
        return Colors.orange;
      case 'booked':
        return Colors.blue;
      case 'in_progress':
        return AppColors.brassDark;
      case 'completed':
        return AppColors.slate;
      case 'cancelled':
        return AppColors.danger;
      default:
        return AppColors.inkSoft;
    }
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LanguageProvider>();
    final user = context.watch<AuthProvider>().currentUser;

    if (_isLoading) {
      return const Scaffold(
        backgroundColor: AppColors.clayBg,
        body: Center(child: CircularProgressIndicator(color: AppColors.terracotta)),
      );
    }

    if (_error != null || _request == null) {
      return Scaffold(
        backgroundColor: AppColors.clayBg,
        appBar: AppBar(title: Text(lang.t('request_details_title'))),
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_error ?? 'Not found', textAlign: TextAlign.center),
              const SizedBox(height: 12),
              ElevatedButton(onPressed: _loadData, child: Text(lang.t('retry'))),
            ],
          ),
        ),
      );
    }

    final req = _request!;
    final isOwner = user != null && user.id == req.seekerId;
    final isSelectedKarigor = user != null && user.id == req.selectedKarigorId;
    final isOpenOrPending = req.status == 'open' || req.status == 'pending';
    final canApply = !isOwner &&
        user != null &&
        (user.role == 'karigor' || user.hasKarigorProfile) &&
        isOpenOrPending &&
        !req.isArchived &&
        (req.myApplication == null ||
            (req.myApplication!['status'] != 'pending' && req.myApplication!['status'] != 'accepted'));

    return Scaffold(
      backgroundColor: AppColors.clayBg,
      appBar: AppBar(
        backgroundColor: AppColors.panel,
        foregroundColor: AppColors.ink,
        title: Text(lang.t('request_details_title'), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
        elevation: 0,
        actions: [
          if (isOwner && isOpenOrPending && !req.isArchived)
            IconButton(
              icon: const Icon(Icons.edit_outlined),
              onPressed: _isBusy
                  ? null
                  : () async {
                      final updated = await Navigator.push<bool>(
                        context,
                        MaterialPageRoute(builder: (_) => ServiceRequestFormScreen(existing: req)),
                      );
                      if (updated == true) _loadData();
                    },
            ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _loadData,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header card
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppColors.panel,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: AppColors.line),
                  boxShadow: AppTheme.softShadow,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: _statusColor(req.status).withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            lang.trStatus(req.status).toUpperCase(),
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.bold,
                              color: _statusColor(req.status),
                            ),
                          ),
                        ),
                        if (req.isArchived) ...[
                          const SizedBox(width: 8),
                          Chip(
                            label: Text(lang.isEnglish ? 'ARCHIVED' : 'আর্কাইভ', style: const TextStyle(fontSize: 10)),
                            visualDensity: VisualDensity.compact,
                          ),
                        ],
                        const Spacer(),
                        if (req.budgetAmount > 0)
                          Text(
                            '৳ ${req.budgetAmount.toStringAsFixed(0)}',
                            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: AppColors.success),
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(
                      req.title.isNotEmpty ? req.title : req.description,
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppColors.ink),
                    ),
                    const SizedBox(height: 8),
                    if (req.displayCategory(lang.isBengali).isNotEmpty)
                      Text(
                        '${req.displayCategory(lang.isBengali)}'
                        '${req.displaySkill(lang.isBengali).isNotEmpty ? ' · ${req.displaySkill(lang.isBengali)}' : ''}',
                        style: const TextStyle(color: AppColors.terracotta, fontWeight: FontWeight.w600, fontSize: 13),
                      ),
                    const SizedBox(height: 10),
                    Text(req.description, style: const TextStyle(fontSize: 14, height: 1.5, color: AppColors.inkSoft)),
                    const SizedBox(height: 12),
                    if (req.displayLocation.isNotEmpty)
                      Row(
                        children: [
                          const Icon(Icons.location_on_outlined, size: 16, color: AppColors.inkSoft),
                          const SizedBox(width: 6),
                          Expanded(child: Text(req.displayLocation, style: const TextStyle(fontSize: 13))),
                        ],
                      ),
                    const Divider(height: 22),
                    Row(
                      children: [
                        ProfileAvatar(
                          imageUrl: req.seekerAvatarUrl,
                          name: req.seekerName,
                          size: 36,
                          borderRadius: 10,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(req.seekerName, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5)),
                              if (req.seekerArea.isNotEmpty || req.seekerCity.isNotEmpty)
                                Text(
                                  [req.seekerArea, req.seekerCity].where((e) => e.isNotEmpty).join(', '),
                                  style: const TextStyle(fontSize: 11.5, color: AppColors.inkSoft),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              // Images
              if (req.images.isNotEmpty) ...[
                const SizedBox(height: 16),
                SizedBox(
                  height: 110,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: req.images.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 10),
                    itemBuilder: (_, i) => ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: CachedNetworkImage(
                        imageUrl: req.images[i].imageUrl,
                        width: 130,
                        height: 110,
                        fit: BoxFit.cover,
                      ),
                    ),
                  ),
                ),
              ],

              // Selected Karigor Card
              if (req.selectedKarigorId != null) ...[
                const SizedBox(height: 18),
                Text(
                  lang.t('selected_karigor_label'),
                  style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppColors.panel,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: Colors.blue.withValues(alpha: 0.4)),
                  ),
                  child: Row(
                    children: [
                      ProfileAvatar(
                        imageUrl: req.selectedKarigorAvatarUrl,
                        name: req.selectedKarigorName,
                        size: 46,
                        borderRadius: 14,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          req.selectedKarigorName,
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                        ),
                      ),
                      if (isOwner || isSelectedKarigor)
                        IconButton(
                          icon: const Icon(Icons.chat_bubble_outline, color: AppColors.slate),
                          onPressed: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => KarigorDirectChatScreen(
                                participantId: isOwner ? req.selectedKarigorId : req.seekerId,
                                participantName: isOwner ? req.selectedKarigorName : req.seekerName,
                                participantAvatarUrl:
                                    isOwner ? req.selectedKarigorAvatarUrl : req.seekerAvatarUrl,
                                initialConversationId: req.conversationId,
                                serviceRequestId: req.id,
                                bookingId: req.activeBookingId,
                              ),
                            ),
                          ),
                        ),
                      TextButton(
                        onPressed: () => Navigator.pushNamed(
                          context,
                          '/provider-detail',
                          arguments: req.selectedKarigorId,
                        ),
                        child: Text(lang.t('view_all')),
                      ),
                    ],
                  ),
                ),
              ],

              // Action buttons for Booking / Workflow
              if ((isOwner || isSelectedKarigor) && req.activeBookingId != null) ...[
                const SizedBox(height: 12),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.slate,
                    minimumSize: const Size.fromHeight(46),
                  ),
                  icon: const Icon(Icons.assignment_turned_in_outlined),
                  label: Text(lang.t('booking_details_title')),
                  onPressed: () async {
                    await Navigator.pushNamed(context, '/booking-detail', arguments: req.activeBookingId);
                    _loadData();
                  },
                ),
              ],

              if (isOwner) ...[
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    if (req.status == 'booked')
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(backgroundColor: AppColors.brassDark),
                        icon: const Icon(Icons.play_arrow),
                        label: Text(lang.t('start_work_btn')),
                        onPressed: _isBusy ? null : () => _runStatusAction(() => ApiService.startServiceRequest(req.id)),
                      ),
                    if (req.status == 'booked' || req.status == 'in_progress')
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(backgroundColor: AppColors.success),
                        icon: const Icon(Icons.check_circle_outline),
                        label: Text(lang.t('complete_work_btn')),
                        onPressed: _isBusy
                            ? null
                            : () => _runStatusAction(
                                  () => ApiService.completeServiceRequest(req.id),
                                  confirmMsg: 'Mark this service request as COMPLETED?',
                                ),
                      ),
                    if (req.status == 'open' || req.status == 'pending' || req.status == 'booked')
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(foregroundColor: AppColors.danger),
                        icon: const Icon(Icons.cancel_outlined),
                        label: Text(lang.t('cancel_request_btn')),
                        onPressed: _isBusy
                            ? null
                            : () => _runStatusAction(
                                  () => ApiService.cancelServiceRequest(req.id),
                                  confirmMsg: 'Are you sure you want to cancel this request?',
                                ),
                      ),
                    if (req.status == 'completed' || req.status == 'cancelled') ...[
                      OutlinedButton.icon(
                        icon: Icon(req.isArchived ? Icons.unarchive_outlined : Icons.archive_outlined),
                        label: Text(req.isArchived ? lang.t('unarchive_request_btn') : lang.t('archive_request_btn')),
                        onPressed: _isBusy
                            ? null
                            : () => _runStatusAction(
                                  () => ApiService.archiveServiceRequest(req.id, archived: !req.isArchived),
                                ),
                      ),
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(foregroundColor: AppColors.danger),
                        icon: const Icon(Icons.delete_outline),
                        label: Text(lang.t('delete_request_btn')),
                        onPressed: _isBusy ? null : () => _deleteRequest(req),
                      ),
                    ],
                  ],
                ),
              ],

              // Karigor's own application card + Apply button
              if (!isOwner && req.myApplication != null) ...[
                const SizedBox(height: 18),
                Container(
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
                        children: [
                          Text(
                            lang.isEnglish ? 'Your Application' : 'আপনার আবেদন',
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                          ),
                          const Spacer(),
                          Text(
                            lang.trStatus('${req.myApplication!['status']}').toUpperCase(),
                            style: const TextStyle(fontWeight: FontWeight.bold, color: AppColors.terracotta),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text('৳ ${req.myApplication!['proposed_amount']}'),
                      if ('${req.myApplication!['message']}'.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text('${req.myApplication!['message']}', style: const TextStyle(color: AppColors.inkSoft)),
                      ],
                      if (req.myApplication!['status'] == 'pending') ...[
                        const SizedBox(height: 10),
                        OutlinedButton(
                          style: OutlinedButton.styleFrom(foregroundColor: AppColors.danger),
                          onPressed: _isBusy
                              ? null
                              : () => _withdrawApplication(req.myApplication!['id'] as int),
                          child: Text(lang.t('withdraw_app_btn')),
                        ),
                      ],
                    ],
                  ),
                ),
              ],

              if (canApply) ...[
                const SizedBox(height: 18),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.terracotta,
                    minimumSize: const Size.fromHeight(50),
                  ),
                  icon: const Icon(Icons.handyman_outlined),
                  label: Text(lang.t('apply_now_btn'), style: const TextStyle(fontWeight: FontWeight.bold)),
                  onPressed: _isBusy ? null : () => _showApplySheet(req),
                ),
              ],

              // Seeker Applicants List
              if (isOwner) ...[
                const SizedBox(height: 24),
                Text(
                  '${lang.t('applicants_section')} (${_applicants.length})',
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 10),
                if (_applicants.isEmpty)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppColors.panel,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: AppColors.line),
                    ),
                    child: Text(lang.t('no_applicants_yet'), style: const TextStyle(color: AppColors.inkSoft)),
                  )
                else
                  ..._applicants.map((app) => _buildApplicantCard(app, req)),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildApplicantCard(ServiceApplicationModel app, ServiceRequestModel req) {
    final lang = context.watch<LanguageProvider>();
    final canSelect = (req.status == 'open' || req.status == 'pending') && app.status == 'pending';

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.panel,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: app.status == 'accepted' ? AppColors.success : AppColors.line,
          width: app.status == 'accepted' ? 1.5 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              ProfileAvatar(
                imageUrl: app.karigorAvatarUrl,
                name: app.karigorName,
                size: 46,
                borderRadius: 14,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            app.karigorName,
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14.5),
                          ),
                        ),
                        if (app.karigorIsVerified) ...[
                          const SizedBox(width: 4),
                          const Icon(Icons.verified, size: 15, color: Colors.blue),
                        ],
                      ],
                    ),
                    Text(
                      '${app.karigorTitle.isNotEmpty ? app.karigorTitle : app.karigorCategory} · ⭐ ${app.karigorRating.toStringAsFixed(1)}',
                      style: const TextStyle(fontSize: 12, color: AppColors.inkSoft),
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    '৳ ${app.proposedAmount.toStringAsFixed(0)}',
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: AppColors.success),
                  ),
                  Text(
                    lang.trStatus(app.status).toUpperCase(),
                    style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: AppColors.inkSoft),
                  ),
                ],
              ),
            ],
          ),
          if (app.estimatedDuration.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text('⏱ ${app.estimatedDuration}', style: const TextStyle(fontSize: 12, color: AppColors.slate)),
          ],
          if (app.message.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(app.message, style: const TextStyle(fontSize: 13, color: AppColors.inkSoft)),
          ],
          const SizedBox(height: 10),
          Row(
            children: [
              TextButton(
                onPressed: () => Navigator.pushNamed(context, '/provider-detail', arguments: app.karigorId),
                child: Text(lang.isEnglish ? 'Profile' : 'প্রোফাইল'),
              ),
              IconButton(
                icon: const Icon(Icons.chat_bubble_outline, size: 18, color: AppColors.slate),
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => KarigorDirectChatScreen(
                      participantId: app.karigorId,
                      participantName: app.karigorName,
                      participantAvatarUrl: app.karigorAvatarUrl,
                      serviceRequestId: req.id,
                    ),
                  ),
                ),
              ),
              if (canSelect) ...[
                const Spacer(),
                OutlinedButton(
                  onPressed: _isBusy ? null : () => _rejectApplicant(app),
                  style: OutlinedButton.styleFrom(foregroundColor: AppColors.danger),
                  child: Text(lang.t('reject_btn'), style: const TextStyle(fontSize: 12)),
                ),
                const SizedBox(width: 8),
                ElevatedButton(
                  onPressed: _isBusy ? null : () => _acceptApplicant(app),
                  style: ElevatedButton.styleFrom(backgroundColor: AppColors.terracotta),
                  child: Text(lang.t('accept_karigor_btn'), style: const TextStyle(fontSize: 12)),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}
