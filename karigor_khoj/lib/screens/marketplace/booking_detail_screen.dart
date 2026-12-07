import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../models/booking_model.dart';
import '../../services/api_service.dart';
import '../../services/auth_provider.dart';
import '../../services/language_provider.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_components.dart';
import '../../widgets/profile_avatar.dart';
import '../seeker/karigor_direct_chat_screen.dart';

class BookingDetailScreen extends StatefulWidget {
  final int bookingId;

  const BookingDetailScreen({super.key, required this.bookingId});

  @override
  State<BookingDetailScreen> createState() => _BookingDetailScreenState();
}

class _BookingDetailScreenState extends State<BookingDetailScreen> {
  BookingModel? _booking;
  bool _isLoading = true;
  bool _isBusy = false;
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
      final bk = await ApiService.getBookingById(widget.bookingId);
      if (!mounted) return;
      setState(() {
        _booking = bk;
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

  Future<void> _runAction(
    Future<BookingModel> Function() fn, {
    String? confirmTitle,
    String? confirm,
    bool isDestructive = false,
  }) async {
    final lang = context.read<LanguageProvider>();
    if (confirm != null) {
      final ok = await showAppConfirmDialog(
        context,
        title: confirmTitle ?? lang.t('ok_btn'),
        message: confirm,
        cancelLabel: lang.t('cancel'),
        confirmLabel: lang.t('ok_btn'),
        isDestructive: isDestructive,
      );
      if (!ok) return;
    }

    setState(() => _isBusy = true);
    try {
      final updated = await fn();
      if (!mounted) return;
      setState(() {
        _booking = updated;
        _isBusy = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _isBusy = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.toString().replaceAll('Exception: ', '')),
          backgroundColor: AppColors.danger,
        ),
      );
    }
  }

  Future<void> _showReviewDialog(BookingModel bk) async {
    final lang = context.read<LanguageProvider>();
    int rating = 5;
    final commentCtrl = TextEditingController();
    bool? submitted;
    try {
      submitted = await showDialog<bool>(
        context: context,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setDialogState) => AlertDialog(
            title: Text(lang.t('write_review_btn'), style: AppTextStyles.h3),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: List.generate(5, (index) {
                    final star = index + 1;
                    return IconButton(
                      icon: Icon(
                        star <= rating
                            ? Icons.star_rounded
                            : Icons.star_border_rounded,
                        color: AppColors.brassDark,
                      ),
                      onPressed: () => setDialogState(() => rating = star),
                    );
                  }),
                ),
                const SizedBox(height: AppSpacing.xs),
                TextField(
                  controller: commentCtrl,
                  maxLines: 3,
                  decoration: InputDecoration(
                    hintText: lang.t('share_feedback_hint'),
                  ),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text(lang.t('cancel')),
              ),
              ElevatedButton(
                onPressed: () async {
                  if (commentCtrl.text.trim().isEmpty) return;
                  try {
                    await ApiService.submitBookingReview(
                      bk.id,
                      rating,
                      commentCtrl.text,
                    );
                    if (ctx.mounted) Navigator.pop(ctx, true);
                  } catch (e) {
                    if (ctx.mounted) {
                      ScaffoldMessenger.of(ctx).showSnackBar(
                        SnackBar(
                          content:
                              Text(e.toString().replaceAll('Exception: ', '')),
                          backgroundColor: AppColors.danger,
                        ),
                      );
                    }
                  }
                },
                child: Text(lang.t('submit_btn')),
              ),
            ],
          ),
        ),
      );
    } finally {
      commentCtrl.dispose();
    }

    if (submitted == true) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(lang.t('review_submitted_msg')),
            backgroundColor: AppColors.success,
          ),
        );
      }
      _load();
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

    if (_error != null || _booking == null) {
      return Scaffold(
        backgroundColor: AppColors.clayBg,
        appBar: AppBar(title: Text(lang.t('booking_details_title'))),
        body: AppErrorState(
          message: _error ?? lang.t('not_found_msg'),
          retryLabel: lang.t('retry'),
          onRetry: _load,
        ),
      );
    }

    final bk = _booking!;
    final isSeeker = user?.id == bk.seekerId;
    final peerId = isSeeker ? bk.karigorId : bk.seekerId;
    final peerName = isSeeker ? bk.karigorName : bk.seekerName;
    final peerAvatar = isSeeker ? bk.karigorAvatarUrl : bk.seekerAvatarUrl;
    final peerPhone = isSeeker ? bk.karigorPhone : bk.seekerPhone;

    return Scaffold(
      backgroundColor: AppColors.clayBg,
      appBar: AppBar(
        backgroundColor: AppColors.panel,
        foregroundColor: AppColors.ink,
        title: Text(lang.t('booking_details_title')),
        elevation: 0,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: ResponsiveContentFrame(
          maxWidth: 720,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AppSurfaceCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text('#${bk.id}', style: AppTextStyles.h3),
                        const SizedBox(width: AppSpacing.sm),
                        AppStatusBadge.fromStatus(bk.status, lang),
                        const Spacer(),
                        Text(
                          '৳${bk.agreedAmount.toStringAsFixed(0)}',
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 18,
                            color: AppColors.success,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    _buildProgressBar(bk.status, lang),
                    if (bk.serviceRequestTitle.isNotEmpty) ...[
                      const Divider(height: AppSpacing.xxl),
                      Text(bk.serviceRequestTitle, style: AppTextStyles.h2),
                      if (bk.serviceRequestDescription.isNotEmpty) ...[
                        const SizedBox(height: AppSpacing.xs),
                        Text(
                          bk.serviceRequestDescription,
                          style: AppTextStyles.bodyMuted,
                        ),
                      ],
                    ],
                    if (bk.location.isNotEmpty) ...[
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
                            child: Text(bk.location, style: AppTextStyles.body),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              AppSurfaceCard(
                child: Row(
                  children: [
                    ProfileAvatar(
                      imageUrl: peerAvatar,
                      name: peerName,
                      size: 52,
                      borderRadius: AppRadius.md,
                    ),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(peerName, style: AppTextStyles.h3),
                          if (isSeeker && bk.karigorCategory.isNotEmpty)
                            Text(
                              lang.trCategory(bk.karigorCategory),
                              style: TextStyle(
                                fontSize: 12.5,
                                color: Theme.of(context).colorScheme.primary,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          if (peerPhone.isNotEmpty)
                            Text(peerPhone, style: AppTextStyles.caption),
                        ],
                      ),
                    ),
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Theme.of(context).colorScheme.primary,
                      ),
                      icon: const Icon(Icons.chat_bubble_outline_rounded, size: 16),
                      label: Text(lang.t('message')),
                      onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => KarigorDirectChatScreen(
                            participantId: peerId,
                            participantName: peerName,
                            participantAvatarUrl: peerAvatar,
                            initialConversationId: bk.conversationId,
                            serviceRequestId: bk.serviceRequestId,
                            bookingId: bk.id,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.xl),
              if (bk.status == 'confirmed') ...[
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Theme.of(context).colorScheme.primary,
                  ),
                  icon: const Icon(Icons.play_arrow_rounded),
                  label: Text(lang.t('start_work_btn')),
                  onPressed: _isBusy
                      ? null
                      : () => _runAction(() => ApiService.startBooking(bk.id)),
                ),
                const SizedBox(height: AppSpacing.md),
              ],
              if (bk.status == 'confirmed' || bk.status == 'in_progress') ...[
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.success,
                  ),
                  icon: const Icon(Icons.check_circle_outline_rounded),
                  label: Text(lang.t('complete_work_btn')),
                  onPressed: _isBusy
                      ? null
                      : () => _runAction(
                            () => ApiService.completeBooking(bk.id),
                            confirmTitle: lang.t('complete_work_btn'),
                            confirm: lang.t('confirm_complete_booking_msg'),
                          ),
                ),
                const SizedBox(height: AppSpacing.md),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.danger,
                  ),
                  icon: const Icon(Icons.cancel_outlined),
                  label: Text(lang.t('cancel')),
                  onPressed: _isBusy
                      ? null
                      : () => _runAction(
                            () => ApiService.cancelBooking(bk.id),
                            confirmTitle: lang.t('cancel'),
                            confirm: lang.t('confirm_cancel_booking_msg'),
                            isDestructive: true,
                          ),
                ),
              ],
              if (isSeeker && bk.status == 'completed' && !bk.hasReview)
                ElevatedButton.icon(
                  icon: const Icon(Icons.star_outline_rounded),
                  label: Text(lang.t('write_review_btn')),
                  onPressed: () => _showReviewDialog(bk),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildProgressBar(String status, LanguageProvider lang) {
    final steps = ['confirmed', 'in_progress', 'completed'];
    final currentIdx = steps.indexOf(status);
    if (status == 'cancelled') {
      return AppStatusBadge.fromStatus('cancelled', lang);
    }

    return Row(
      children: List.generate(steps.length, (i) {
        final active = currentIdx >= i;
        return Expanded(
          child: Row(
            children: [
              CircleAvatar(
                radius: 12,
                backgroundColor: active ? AppColors.success : AppColors.line,
                child: Icon(
                  Icons.check_rounded,
                  size: 14,
                  color: active ? Colors.white : AppColors.inkSoft,
                ),
              ),
              const SizedBox(width: AppSpacing.xxs),
              Expanded(
                child: Text(
                  lang.trStatus(steps[i]),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: active ? FontWeight.w700 : FontWeight.normal,
                    color: active ? AppColors.ink : AppColors.inkSoft,
                  ),
                ),
              ),
            ],
          ),
        );
      }),
    );
  }
}
