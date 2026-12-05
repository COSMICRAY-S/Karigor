import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../models/provider_model.dart';
import '../../services/api_service.dart';
import '../../services/auth_provider.dart';
import '../../services/language_provider.dart';
import '../../theme/app_theme.dart';
import '../../widgets/profile_avatar.dart';
import '../../widgets/request_job_modal.dart';
import 'karigor_direct_chat_screen.dart';

class ProviderDetailScreen extends StatefulWidget {
  final int providerId;
  const ProviderDetailScreen({super.key, required this.providerId});

  @override
  State<ProviderDetailScreen> createState() => _ProviderDetailScreenState();
}

class _ProviderDetailScreenState extends State<ProviderDetailScreen> {
  ProviderModel? _provider;
  List<dynamic> _reviews = [];
  bool _isLoading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final provider = await ApiService.getProviderById(widget.providerId);
      final reviews = await ApiService.getProviderReviews(widget.providerId);
      if (mounted) {
        setState(() {
          _provider = provider;
          _reviews = reviews;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString().replaceAll('Exception: ', '');
          _isLoading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LanguageProvider>();
    final currentUser = context.watch<AuthProvider>().currentUser;

    if (_isLoading) {
      return const Scaffold(
        backgroundColor: AppColors.clayBg,
        body: Center(child: CircularProgressIndicator(color: AppColors.terracotta)),
      );
    }

    if (_error != null) {
      return Scaffold(
        backgroundColor: AppColors.clayBg,
        appBar: AppBar(title: Text(lang.t('error'))),
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_error!, textAlign: TextAlign.center),
              const SizedBox(height: 12),
              ElevatedButton(onPressed: _loadData, child: Text(lang.t('retry'))),
            ],
          ),
        ),
      );
    }

    final p = _provider;
    if (p == null) {
      return Scaffold(
        backgroundColor: AppColors.clayBg,
        appBar: AppBar(title: Text(lang.t('no_karigors_found'))),
        body: Center(child: Text(lang.t('no_karigors_found'))),
      );
    }

    final isSelf = currentUser != null && currentUser.id == p.id;

    return Scaffold(
      backgroundColor: AppColors.clayBg,
      body: CustomScrollView(
        slivers: [
          SliverAppBar(
            expandedHeight: 190,
            pinned: true,
            backgroundColor: AppColors.slate,
            foregroundColor: Colors.white,
            flexibleSpace: FlexibleSpaceBar(
              title: Text(p.name, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
              background: Container(
                decoration: const BoxDecoration(gradient: AppColors.slateGradient),
                child: Center(
                  child: ProfileAvatar(
                    imageUrl: p.avatarUrl,
                    name: p.name,
                    size: 76,
                    borderRadius: 22,
                    fallbackGradient: AppColors.brassGradient,
                  ),
                ),
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Status & Rating row
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: (p.isOnline ? AppColors.success : AppColors.offline)
                              .withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: p.isOnline ? AppColors.success : AppColors.offline),
                        ),
                        child: Text(
                          p.isOnline ? '🟢 ${lang.t('online')}' : '⚪ ${lang.t('offline')}',
                          style: TextStyle(
                            color: p.isOnline ? AppColors.success : AppColors.inkSoft,
                            fontWeight: FontWeight.bold,
                            fontSize: 12,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      if (p.isVerified)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: Colors.blue.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: Colors.blue),
                          ),
                          child: Text(
                            '✓ ${lang.t('verified')}',
                            style: const TextStyle(color: Colors.blue, fontWeight: FontWeight.bold, fontSize: 12),
                          ),
                        ),
                      const Spacer(),
                      Row(
                        children: [
                          const Icon(Icons.star, color: AppColors.brassDark, size: 20),
                          const SizedBox(width: 4),
                          Text(
                            '${p.rating.toStringAsFixed(1)} (${p.reviewCount} ${lang.t('reviews')})',
                            style: const TextStyle(fontWeight: FontWeight.bold, color: AppColors.ink),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  if (p.professionalTitle.isNotEmpty) ...[
                    Text(
                      p.professionalTitle,
                      style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: AppColors.ink),
                    ),
                    const SizedBox(height: 8),
                  ],

                  _buildDetailRow(
                    Icons.work_outline,
                    lang.isEnglish ? 'Category' : 'পেশা',
                    lang.trCategory(p.category),
                  ),
                  if (p.experienceYears > 0) ...[
                    const SizedBox(height: 8),
                    _buildDetailRow(
                      Icons.workspace_premium_outlined,
                      lang.t('experience'),
                      '${p.experienceYears} ${lang.t('years')}',
                    ),
                  ],
                  if (p.hourlyRate > 0) ...[
                    const SizedBox(height: 8),
                    _buildDetailRow(
                      Icons.payments_outlined,
                      lang.t('hourly_rate_label'),
                      '৳ ${p.hourlyRate.toStringAsFixed(0)} / ${lang.t('per_hour')}',
                    ),
                  ],
                  if (p.publicLocation.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    _buildDetailRow(
                      Icons.location_on_outlined,
                      lang.t('area_label'),
                      p.publicLocation,
                    ),
                  ],
                  if (p.distance > 0) ...[
                    const SizedBox(height: 8),
                    _buildDetailRow(
                      Icons.near_me_outlined,
                      lang.t('sort_distance'),
                      '${p.distance.toStringAsFixed(1)} ${lang.t('km_away')}',
                    ),
                  ],

                  // Skills chips
                  if (p.skills.isNotEmpty) ...[
                    const Divider(height: 28, color: AppColors.line),
                    Text(
                      lang.t('skills_label'),
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppColors.ink),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: p.skills.map((s) {
                        final label = lang.isBengali
                            ? (s['skill_name_bn'] ?? s['skill_name_en'] ?? '')
                            : (s['skill_name_en'] ?? s['skill_name_bn'] ?? '');
                        return Chip(
                          label: Text('$label', style: const TextStyle(fontSize: 12)),
                          backgroundColor: AppColors.sageBg,
                          side: const BorderSide(color: AppColors.line),
                        );
                      }).toList(),
                    ),
                  ],

                  const Divider(height: 32, color: AppColors.line),

                  Text(
                    lang.isEnglish ? 'About' : 'পরিচিতি',
                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: AppColors.ink),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    p.bio.isNotEmpty
                        ? p.bio
                        : (lang.isEnglish
                            ? 'Professional service provider on Karigor Khoj.'
                            : 'কারিগর খোঁজ প্ল্যাটফর্মের পেশাদার কারিগর।'),
                    style: const TextStyle(fontSize: 14, height: 1.5, color: AppColors.inkSoft),
                  ),

                  // Portfolio Gallery
                  if (p.portfolioImages.isNotEmpty) ...[
                    const SizedBox(height: 24),
                    Text(
                      lang.t('portfolio_images_label'),
                      style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: AppColors.ink),
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      height: 110,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: p.portfolioImages.length,
                        separatorBuilder: (_, __) => const SizedBox(width: 10),
                        itemBuilder: (_, i) {
                          final img = p.portfolioImages[i];
                          final url = img['image_url']?.toString() ?? '';
                          return ClipRRect(
                            borderRadius: BorderRadius.circular(14),
                            child: CachedNetworkImage(
                              imageUrl: url,
                              width: 130,
                              height: 110,
                              fit: BoxFit.cover,
                              errorWidget: (_, __, ___) => Container(
                                width: 130,
                                color: AppColors.panel,
                                child: const Icon(Icons.broken_image),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ],

                  const SizedBox(height: 24),
                  Text(
                    lang.t('ratings_reviews_title'),
                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: AppColors.ink),
                  ),
                  const SizedBox(height: 12),
                  if (_reviews.isEmpty)
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: AppColors.panel,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: AppColors.line),
                      ),
                      child: Text(
                        lang.isEnglish ? 'No reviews yet.' : 'এখনো কোনো রিভিউ নেই।',
                        style: const TextStyle(fontSize: 13, color: AppColors.inkSoft),
                      ),
                    )
                  else
                    ..._reviews.map((r) => Container(
                          margin: const EdgeInsets.only(bottom: 10),
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: AppColors.panel,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: AppColors.line),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    r['seeker_name']?.toString() ?? 'Customer',
                                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5),
                                  ),
                                  Text(
                                    '⭐ ${r['rating']}',
                                    style: const TextStyle(fontWeight: FontWeight.bold, color: AppColors.brassDark),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Text(
                                r['comment']?.toString() ?? '',
                                style: const TextStyle(fontSize: 12.5, color: AppColors.inkSoft),
                              ),
                            ],
                          ),
                        )),
                  const SizedBox(height: 80),
                ],
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: isSelf
          ? null
          : Container(
              padding: const EdgeInsets.all(16),
              decoration: const BoxDecoration(
                color: AppColors.panel,
                border: Border(top: BorderSide(color: AppColors.line)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.chat_bubble_outline),
                      label: Text(lang.t('message')),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.slate,
                        side: const BorderSide(color: AppColors.line),
                      ),
                      onPressed: () {
                        if (currentUser == null) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Please login to start a conversation.')),
                          );
                          return;
                        }
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => KarigorDirectChatScreen(karigor: p),
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ElevatedButton.icon(
                      icon: const Icon(Icons.send_rounded),
                      label: Text(lang.t('book_now')),
                      style: ElevatedButton.styleFrom(backgroundColor: AppColors.terracotta),
                      onPressed: () {
                        if (currentUser == null) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Please login to send a booking request.')),
                          );
                          return;
                        }
                        RequestJobModal.show(context, karigor: p);
                      },
                    ),
                  ),
                ],
              ),
            ),
    );
  }

  Widget _buildDetailRow(IconData icon, String label, String value) {
    return Row(
      children: [
        Icon(icon, size: 18, color: AppColors.slate),
        const SizedBox(width: 8),
        Text('$label: ', style: const TextStyle(color: AppColors.inkSoft, fontSize: 13)),
        Expanded(
          child: Text(
            value,
            style: const TextStyle(fontWeight: FontWeight.w600, color: AppColors.ink, fontSize: 13.5),
          ),
        ),
      ],
    );
  }
}
