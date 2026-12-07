import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../models/service_request_model.dart';
import '../../services/api_service.dart';
import '../../services/auth_provider.dart';
import '../../services/language_provider.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_components.dart';
import '../../widgets/profile_avatar.dart';
import '../seeker/karigor_direct_chat_screen.dart';
import 'service_request_form_screen.dart';

class ServiceRequestDetailScreen extends StatefulWidget {
  final int requestId;

  const ServiceRequestDetailScreen({super.key, required this.requestId});

  @override
  State<ServiceRequestDetailScreen> createState() =>
      _ServiceRequestDetailScreenState();
}

class _ServiceRequestDetailScreenState
    extends State<ServiceRequestDetailScreen> {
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

  Future<bool> _confirmDialog(
    String title,
    String message, {
    bool isDestructive = false,
  }) async {
    final lang = context.read<LanguageProvider>();
    return showAppConfirmDialog(
      context,
      title: title,
      message: message,
      cancelLabel: lang.t('cancel'),
      confirmLabel: lang.t('ok_btn'),
      isDestructive: isDestructive,
    );
  }

  Future<void> _acceptApplicant(ServiceApplicationModel app) async {
    final lang = context.read<LanguageProvider>();
    final ok = await _confirmDialog(
      lang.t('confirm_accept_title'),
      lang.t('confirm_accept_msg'),
    );
    if (!ok) return;

    setState(() => _isBusy = true);
    try {
      await ApiService.acceptServiceApplication(app.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${app.karigorName} — ${lang.t('status_accepted')}'),
          backgroundColor: AppColors.success,
        ),
      );
      await _loadData();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(e.toString().replaceAll('Exception: ', '')),
            backgroundColor: AppColors.danger,
          ),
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
          SnackBar(
            content: Text(e.toString().replaceAll('Exception: ', '')),
            backgroundColor: AppColors.danger,
          ),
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

    bool? submitted;
    try {
      submitted = await showModalBottomSheet<bool>(
        context: context,
        isScrollControlled: true,
        builder: (ctx) => Padding(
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
                Text(lang.t('apply_now_btn'), style: AppTextStyles.h2),
                const SizedBox(height: AppSpacing.md),
                TextField(
                  controller: amountCtrl,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: lang.t('proposed_budget_label'),
                    prefixText: '৳ ',
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                TextField(
                  controller: durationCtrl,
                  decoration: InputDecoration(
                    labelText: lang.t('estimated_duration_label'),
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                TextField(
                  controller: msgCtrl,
                  maxLines: 3,
                  decoration: InputDecoration(
                    labelText: lang.t('proposal_message_label'),
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),
                ElevatedButton(
                  onPressed: () async {
                    final amount = double.tryParse(amountCtrl.text.trim());
                    if (amountCtrl.text.trim().isNotEmpty &&
                        (amount == null || amount < 0)) {
                      ScaffoldMessenger.of(ctx).showSnackBar(
                        SnackBar(
                          content: Text(lang.t('invalid_budget_msg')),
                          backgroundColor: AppColors.danger,
                        ),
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
                            content: Text(
                                e.toString().replaceAll('Exception: ', '')),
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
        ),
      );
    } finally {
      amountCtrl.dispose();
      durationCtrl.dispose();
      msgCtrl.dispose();
    }
    if (submitted == true) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(lang.t('success')),
            backgroundColor: AppColors.success,
          ),
        );
      }
      _loadData();
    }
  }

  Future<void> _withdrawApplication(int appId) async {
    final lang = context.read<LanguageProvider>();
    final ok = await _confirmDialog(
      lang.t('withdraw_app_btn'),
      lang.t('withdraw_app_btn'),
      isDestructive: true,
    );
    if (!ok) return;
    setState(() => _isBusy = true);
    try {
      await ApiService.cancelServiceApplication(appId);
      await _loadData();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(e.toString().replaceAll('Exception: ', '')),
            backgroundColor: AppColors.danger,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _runStatusAction(
    Future<ServiceRequestModel> Function() actionFn, {
    String? confirmTitle,
    String? confirmMsg,
    bool isDestructive = false,
  }) async {
    if (confirmMsg != null) {
      final ok = await _confirmDialog(
        confirmTitle ?? confirmMsg,
        confirmMsg,
        isDestructive: isDestructive,
      );
      if (!ok) return;
    }
    setState(() => _isBusy = true);
    try {
      await actionFn();
      await _loadData();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(e.toString().replaceAll('Exception: ', '')),
            backgroundColor: AppColors.danger,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _deleteRequest(ServiceRequestModel req) async {
    final lang = context.read<LanguageProvider>();
    final ok = await _confirmDialog(
      lang.t('delete_request_btn'),
      '${lang.t('delete_request_btn')}?',
      isDestructive: true,
    );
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
          SnackBar(
            content: Text(e.toString().replaceAll('Exception: ', '')),
            backgroundColor: AppColors.danger,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LanguageProvider>();
    final user = context.watch<AuthProvider>().currentUser;

    if (_isLoading) {
      return const Scaffold(
        backgroundColor: AppColors.clayBg,
        body: AppLoadingState(),
      );
    }

    if (_error != null || _request == null) {
      return Scaffold(
        backgroundColor: AppColors.clayBg,
        appBar: AppBar(title: Text(lang.t('request_details_title'))),
        body: AppErrorState(
          message: _error ?? lang.t('not_found_msg'),
          retryLabel: lang.t('retry'),
          onRetry: _loadData,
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
            (req.myApplication!['status'] != 'pending' &&
                req.myApplication!['status'] != 'accepted'));

    return Scaffold(
      backgroundColor: AppColors.clayBg,
      appBar: AppBar(
        backgroundColor: AppColors.panel,
        foregroundColor: AppColors.ink,
        title: Text(lang.t('request_details_title')),
        elevation: 0,
        actions: [
          if (isOwner && isOpenOrPending && !req.isArchived)
            IconButton(
              icon: const Icon(Icons.edit_outlined),
              tooltip: lang.t('edit_request_title'),
              onPressed: _isBusy
                  ? null
                  : () async {
                      final updated = await Navigator.push<bool>(
                        context,
                        MaterialPageRoute(
                          builder: (_) =>
                              ServiceRequestFormScreen(existing: req),
                        ),
                      );
                      if (updated == true) _loadData();
                    },
            ),
        ],
      ),
      body: RefreshIndicator(
        color: Theme.of(context).colorScheme.primary,
        onRefresh: _loadData,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: ResponsiveContentFrame(
            maxWidth: 780,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AppSurfaceCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          AppStatusBadge.fromStatus(req.status, lang),
                          if (req.isArchived) ...[
                            const SizedBox(width: AppSpacing.sm),
                            AppStatusBadge(
                              label: lang.t('archived_badge'),
                              color: AppColors.inkSoft,
                              backgroundColor: AppColors.clayBg,
                            ),
                          ],
                          const Spacer(),
                          if (req.budgetAmount > 0)
                            Text(
                              '৳${req.budgetAmount.toStringAsFixed(0)}',
                              style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w700,
                                color: AppColors.success,
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.md),
                      Text(
                        req.title.isNotEmpty ? req.title : req.description,
                        style: AppTextStyles.h1,
                      ),
                      if (req.displayCategory(lang.isBengali).isNotEmpty) ...[
                        const SizedBox(height: AppSpacing.xs),
                        Text(
                          '${req.displayCategory(lang.isBengali)}'
                          '${req.displaySkill(lang.isBengali).isNotEmpty ? ' · ${req.displaySkill(lang.isBengali)}' : ''}',
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.primary,
                            fontWeight: FontWeight.w600,
                            fontSize: 13,
                          ),
                        ),
                      ],
                      const SizedBox(height: AppSpacing.md),
                      Text(
                        req.description,
                        style: AppTextStyles.bodyMuted.copyWith(height: 1.5),
                      ),
                      if (req.displayLocation.isNotEmpty) ...[
                        const SizedBox(height: AppSpacing.md),
                        Row(
                          children: [
                            const Icon(
                              Icons.location_on_outlined,
                              size: 16,
                              color: AppColors.inkSoft,
                            ),
                            const SizedBox(width: AppSpacing.xs),
                            Expanded(
                              child: Text(
                                req.displayLocation,
                                style: AppTextStyles.body,
                              ),
                            ),
                          ],
                        ),
                      ],
                      const Divider(height: AppSpacing.xxl),
                      Row(
                        children: [
                          ProfileAvatar(
                            imageUrl: req.seekerAvatarUrl,
                            name: req.seekerName,
                            size: 38,
                            borderRadius: AppRadius.sm + 2,
                          ),
                          const SizedBox(width: AppSpacing.md),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(req.seekerName, style: AppTextStyles.h3),
                                if (req.seekerArea.isNotEmpty ||
                                    req.seekerCity.isNotEmpty)
                                  Text(
                                    [req.seekerArea, req.seekerCity]
                                        .where((e) => e.isNotEmpty)
                                        .join(', '),
                                    style: AppTextStyles.caption,
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                if (req.images.isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.lg),
                  SizedBox(
                    height: 112,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: req.images.length,
                      separatorBuilder: (_, __) =>
                          const SizedBox(width: AppSpacing.sm + 2),
                      itemBuilder: (_, i) => ClipRRect(
                        borderRadius: BorderRadius.circular(AppRadius.md),
                        child: CachedNetworkImage(
                          imageUrl: req.images[i].imageUrl,
                          width: 132,
                          height: 112,
                          fit: BoxFit.cover,
                        ),
                      ),
                    ),
                  ),
                ],
                if (req.selectedKarigorId != null) ...[
                  const SizedBox(height: AppSpacing.xl),
                  AppSectionHeader(title: lang.t('selected_karigor_label')),
                  const SizedBox(height: AppSpacing.sm),
                  AppSurfaceCard(
                    borderColor: AppColors.info.withValues(alpha: 0.4),
                    child: Row(
                      children: [
                        ProfileAvatar(
                          imageUrl: req.selectedKarigorAvatarUrl,
                          name: req.selectedKarigorName,
                          size: 46,
                          borderRadius: AppRadius.md,
                        ),
                        const SizedBox(width: AppSpacing.md),
                        Expanded(
                          child: Text(
                            req.selectedKarigorName,
                            style: AppTextStyles.h3,
                          ),
                        ),
                        if (isOwner || isSelectedKarigor)
                          IconButton(
                            icon: Icon(
                              Icons.chat_bubble_outline_rounded,
                              color: Theme.of(context).colorScheme.primary,
                            ),
                            onPressed: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => KarigorDirectChatScreen(
                                  participantId: isOwner
                                      ? req.selectedKarigorId
                                      : req.seekerId,
                                  participantName: isOwner
                                      ? req.selectedKarigorName
                                      : req.seekerName,
                                  participantAvatarUrl: isOwner
                                      ? req.selectedKarigorAvatarUrl
                                      : req.seekerAvatarUrl,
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
                          child: Text(lang.t('profile_btn')),
                        ),
                      ],
                    ),
                  ),
                ],
                if ((isOwner || isSelectedKarigor) &&
                    req.activeBookingId != null) ...[
                  const SizedBox(height: AppSpacing.md),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Theme.of(context).colorScheme.primary,
                      ),
                      icon: const Icon(Icons.assignment_turned_in_outlined),
                      label: Text(lang.t('booking_details_title')),
                      onPressed: () async {
                        await Navigator.pushNamed(
                          context,
                          '/booking-detail',
                          arguments: req.activeBookingId,
                        );
                        _loadData();
                      },
                    ),
                  ),
                ],
                if (isOwner) ...[
                  const SizedBox(height: AppSpacing.md),
                  Wrap(
                    spacing: AppSpacing.sm,
                    runSpacing: AppSpacing.sm,
                    children: [
                      if (req.status == 'booked')
                        ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor:
                                Theme.of(context).colorScheme.primary,
                          ),
                          icon: const Icon(Icons.play_arrow_rounded),
                          label: Text(lang.t('start_work_btn')),
                          onPressed: _isBusy
                              ? null
                              : () => _runStatusAction(
                                    () =>
                                        ApiService.startServiceRequest(req.id),
                                  ),
                        ),
                      if (req.status == 'booked' || req.status == 'in_progress')
                        ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.success,
                          ),
                          icon: const Icon(Icons.check_circle_outline_rounded),
                          label: Text(lang.t('complete_work_btn')),
                          onPressed: _isBusy
                              ? null
                              : () => _runStatusAction(
                                    () => ApiService.completeServiceRequest(
                                        req.id),
                                    confirmTitle: lang.t('complete_work_btn'),
                                    confirmMsg:
                                        lang.t('confirm_complete_booking_msg'),
                                  ),
                        ),
                      if (req.status == 'open' ||
                          req.status == 'pending' ||
                          req.status == 'booked')
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.danger,
                          ),
                          icon: const Icon(Icons.cancel_outlined),
                          label: Text(lang.t('cancel_request_btn')),
                          onPressed: _isBusy
                              ? null
                              : () => _runStatusAction(
                                    () =>
                                        ApiService.cancelServiceRequest(req.id),
                                    confirmTitle: lang.t('cancel_request_btn'),
                                    confirmMsg:
                                        lang.t('confirm_cancel_booking_msg'),
                                    isDestructive: true,
                                  ),
                        ),
                      if (req.status == 'completed' ||
                          req.status == 'cancelled') ...[
                        OutlinedButton.icon(
                          icon: Icon(
                            req.isArchived
                                ? Icons.unarchive_outlined
                                : Icons.archive_outlined,
                          ),
                          label: Text(
                            req.isArchived
                                ? lang.t('unarchive_request_btn')
                                : lang.t('archive_request_btn'),
                          ),
                          onPressed: _isBusy
                              ? null
                              : () => _runStatusAction(
                                    () => ApiService.archiveServiceRequest(
                                      req.id,
                                      archived: !req.isArchived,
                                    ),
                                  ),
                        ),
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.danger,
                          ),
                          icon: const Icon(Icons.delete_outline_rounded),
                          label: Text(lang.t('delete_request_btn')),
                          onPressed: _isBusy ? null : () => _deleteRequest(req),
                        ),
                      ],
                    ],
                  ),
                ],
                if (!isOwner && req.myApplication != null) ...[
                  const SizedBox(height: AppSpacing.xl),
                  AppSurfaceCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(
                              lang.t('your_application_label'),
                              style: AppTextStyles.h3,
                            ),
                            const Spacer(),
                            AppStatusBadge.fromStatus(
                              '${req.myApplication!['status']}',
                              lang,
                            ),
                          ],
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        Text(
                          '৳${req.myApplication!['proposed_amount']}',
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            color: AppColors.success,
                          ),
                        ),
                        if ('${req.myApplication!['message']}'.isNotEmpty) ...[
                          const SizedBox(height: AppSpacing.xs),
                          Text(
                            '${req.myApplication!['message']}',
                            style: AppTextStyles.bodyMuted,
                          ),
                        ],
                        if (req.myApplication!['status'] == 'pending') ...[
                          const SizedBox(height: AppSpacing.md),
                          OutlinedButton(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppColors.danger,
                            ),
                            onPressed: _isBusy
                                ? null
                                : () => _withdrawApplication(
                                      req.myApplication!['id'] as int,
                                    ),
                            child: Text(lang.t('withdraw_app_btn')),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
                if (canApply) ...[
                  const SizedBox(height: AppSpacing.xl),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      icon: const Icon(Icons.handyman_outlined),
                      label: Text(lang.t('apply_now_btn')),
                      onPressed: _isBusy ? null : () => _showApplySheet(req),
                    ),
                  ),
                ],
                if (isOwner) ...[
                  const SizedBox(height: AppSpacing.xxl),
                  AppSectionHeader(
                    title:
                        '${lang.t('applicants_section')} (${_applicants.length})',
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  if (_applicants.isEmpty)
                    AppEmptyState(
                      icon: Icons.group_outlined,
                      title: lang.t('no_applicants_yet'),
                    )
                  else
                    ..._applicants.map((app) => _buildApplicantCard(app, req)),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildApplicantCard(
    ServiceApplicationModel app,
    ServiceRequestModel req,
  ) {
    final lang = context.watch<LanguageProvider>();
    final canSelect = (req.status == 'open' || req.status == 'pending') &&
        app.status == 'pending';

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: AppSurfaceCard(
        borderColor:
            app.status == 'accepted' ? AppColors.success : AppColors.line,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                ProfileAvatar(
                  imageUrl: app.karigorAvatarUrl,
                  name: app.karigorName,
                  size: 46,
                  borderRadius: AppRadius.md,
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              app.karigorName,
                              style: AppTextStyles.h3,
                            ),
                          ),
                          if (app.karigorIsVerified) ...[
                            const SizedBox(width: AppSpacing.xxs),
                            const Icon(
                              Icons.verified_rounded,
                              size: 15,
                              color: AppColors.info,
                            ),
                          ],
                        ],
                      ),
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              app.karigorTitle.isNotEmpty
                                  ? app.karigorTitle
                                  : app.karigorCategory,
                              overflow: TextOverflow.ellipsis,
                              style: AppTextStyles.caption,
                            ),
                          ),
                          const SizedBox(width: AppSpacing.xs),
                          const Icon(
                            Icons.star_rounded,
                            size: 14,
                            color: AppColors.brassDark,
                          ),
                          Text(
                            app.karigorRating.toStringAsFixed(1),
                            style: AppTextStyles.caption,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      '৳${app.proposedAmount.toStringAsFixed(0)}',
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                        color: AppColors.success,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xxs),
                    AppStatusBadge.fromStatus(app.status, lang),
                  ],
                ),
              ],
            ),
            if (app.estimatedDuration.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.sm),
              Row(
                children: [
                  Icon(
                    Icons.schedule_rounded,
                    size: 14,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  const SizedBox(width: AppSpacing.xxs),
                  Text(
                    app.estimatedDuration,
                    style: TextStyle(
                      fontSize: 12,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ),
                ],
              ),
            ],
            if (app.message.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.xs),
              Text(app.message, style: AppTextStyles.bodyMuted),
            ],
            const SizedBox(height: AppSpacing.md),
            Row(
              children: [
                TextButton(
                  onPressed: () => Navigator.pushNamed(
                    context,
                    '/provider-detail',
                    arguments: app.karigorId,
                  ),
                  child: Text(lang.t('profile_btn')),
                ),
                IconButton(
                  icon: Icon(
                    Icons.chat_bubble_outline_rounded,
                    size: 18,
                    color: Theme.of(context).colorScheme.primary,
                  ),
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
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.danger,
                    ),
                    child: Text(lang.t('reject_btn')),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  ElevatedButton(
                    onPressed: _isBusy ? null : () => _acceptApplicant(app),
                    child: Text(lang.t('accept_karigor_btn')),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}
