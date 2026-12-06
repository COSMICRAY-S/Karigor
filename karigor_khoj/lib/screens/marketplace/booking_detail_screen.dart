import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../models/booking_model.dart';
import '../../services/api_service.dart';
import '../../services/auth_provider.dart';
import '../../services/language_provider.dart';
import '../../theme/app_theme.dart';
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

  Future<void> _runAction(Future<BookingModel> Function() fn, {String? confirm}) async {
    if (confirm != null) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Confirm'),
          content: Text(confirm),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Confirm')),
          ],
        ),
      );
      if (ok != true) return;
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
        SnackBar(content: Text(e.toString().replaceAll('Exception: ', '')), backgroundColor: AppColors.danger),
      );
    }
  }

  Future<void> _showReviewDialog(BookingModel bk) async {
    final lang = context.read<LanguageProvider>();
    int rating = 5;
    final commentCtrl = TextEditingController();

    final submitted = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(lang.t('write_review_btn')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(5, (index) {
                  final star = index + 1;
                  return IconButton(
                    icon: Icon(
                      star <= rating ? Icons.star : Icons.star_border,
                      color: AppColors.brassDark,
                    ),
                    onPressed: () => setDialogState(() => rating = star),
                  );
                }),
              ),
              TextField(
                controller: commentCtrl,
                maxLines: 3,
                decoration: InputDecoration(
                  hintText: lang.isEnglish ? 'Share your feedback...' : 'আপনার মতামত লিখুন...',
                ),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(lang.t('cancel'))),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: AppColors.terracotta),
              onPressed: () async {
                if (commentCtrl.text.trim().isEmpty) return;
                try {
                  await ApiService.submitBookingReview(bk.id, rating, commentCtrl.text);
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
              child: const Text('Submit'),
            ),
          ],
        ),
      ),
    );

    if (submitted == true) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(lang.t('review_submitted_msg')), backgroundColor: AppColors.success),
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
        body: Center(child: CircularProgressIndicator(color: AppColors.terracotta)),
      );
    }

    if (_error != null || _booking == null) {
      return Scaffold(
        backgroundColor: AppColors.clayBg,
        appBar: AppBar(title: Text(lang.t('booking_details_title'))),
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_error ?? 'Not found'),
              const SizedBox(height: 12),
              ElevatedButton(onPressed: _load, child: Text(lang.t('retry'))),
            ],
          ),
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
        title: Text(lang.t('booking_details_title'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
        elevation: 0,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Status tracker card
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppColors.panel,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: AppColors.line),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        '#${bk.id} · ${lang.trStatus(bk.status).toUpperCase()}',
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: AppColors.terracotta),
                      ),
                      const Spacer(),
                      Text(
                        '৳ ${bk.agreedAmount.toStringAsFixed(0)}',
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18, color: AppColors.success),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  _buildProgressBar(bk.status, lang),
                  if (bk.serviceRequestTitle.isNotEmpty) ...[
                    const Divider(height: 24),
                    Text(bk.serviceRequestTitle, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                    if (bk.serviceRequestDescription.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(bk.serviceRequestDescription, style: const TextStyle(color: AppColors.inkSoft)),
                    ],
                  ],
                  if (bk.location.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        const Icon(Icons.location_on_outlined, size: 16, color: AppColors.inkSoft),
                        const SizedBox(width: 6),
                        Expanded(child: Text(bk.location)),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Participant card
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppColors.panel,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: AppColors.line),
              ),
              child: Row(
                children: [
                  ProfileAvatar(imageUrl: peerAvatar, name: peerName, size: 50, borderRadius: 16),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(peerName, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                        if (isSeeker && bk.karigorCategory.isNotEmpty)
                          Text(lang.trCategory(bk.karigorCategory), style: const TextStyle(fontSize: 12.5, color: AppColors.terracotta)),
                        if (peerPhone.isNotEmpty)
                          Text(peerPhone, style: const TextStyle(fontSize: 12.5, color: AppColors.inkSoft)),
                      ],
                    ),
                  ),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(backgroundColor: AppColors.slate),
                    icon: const Icon(Icons.chat_bubble_outline, size: 16),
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
            const SizedBox(height: 20),

            if (bk.status == 'confirmed') ...[
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.brassDark,
                  minimumSize: const Size.fromHeight(48),
                ),
                icon: const Icon(Icons.play_arrow),
                label: Text(lang.t('start_work_btn')),
                onPressed: _isBusy ? null : () => _runAction(() => ApiService.startBooking(bk.id)),
              ),
              const SizedBox(height: 10),
            ],
            if (bk.status == 'confirmed' || bk.status == 'in_progress') ...[
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.success,
                  minimumSize: const Size.fromHeight(48),
                ),
                icon: const Icon(Icons.check_circle_outline),
                label: Text(lang.t('complete_work_btn')),
                onPressed: _isBusy
                    ? null
                    : () => _runAction(
                          () => ApiService.completeBooking(bk.id),
                          confirm: 'Mark this booking as completed?',
                        ),
              ),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.danger,
                  minimumSize: const Size.fromHeight(46),
                ),
                icon: const Icon(Icons.cancel_outlined),
                label: Text(lang.t('cancel')),
                onPressed: _isBusy
                    ? null
                    : () => _runAction(
                          () => ApiService.cancelBooking(bk.id),
                          confirm: 'Cancel this booking?',
                        ),
              ),
            ],
            if (isSeeker && bk.status == 'completed' && !bk.hasReview) ...[
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.terracotta,
                  minimumSize: const Size.fromHeight(48),
                ),
                icon: const Icon(Icons.star_outline),
                label: Text(lang.t('write_review_btn')),
                onPressed: () => _showReviewDialog(bk),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildProgressBar(String status, LanguageProvider lang) {
    final steps = ['confirmed', 'in_progress', 'completed'];
    final currentIdx = steps.indexOf(status);
    if (status == 'cancelled') {
      return Text(
        lang.trStatus('cancelled').toUpperCase(),
        style: const TextStyle(color: AppColors.danger, fontWeight: FontWeight.bold),
      );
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
                child: Icon(Icons.check, size: 14, color: active ? Colors.white : AppColors.inkSoft),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  lang.trStatus(steps[i]),
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: active ? FontWeight.bold : FontWeight.normal,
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
