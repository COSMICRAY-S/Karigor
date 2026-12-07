import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../models/provider_model.dart';
import '../../services/api_service.dart';
import '../../services/auth_provider.dart';
import '../../services/language_provider.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_components.dart';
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
  bool _isLoadingReviews = true;
  String? _error;
  String? _reviewsError;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() {
      _isLoading = true;
      _error = null;
      _reviewsError = null;
      _isLoadingReviews = true;
    });
    try {
      final provider = await ApiService.getProviderById(widget.providerId);
      if (!mounted) return;
      if (provider == null) {
        setState(() {
          _error =
              context.read<LanguageProvider>().t('karigor_profile_not_found');
          _isLoading = false;
        });
        return;
      }

      setState(() {
        _provider = provider;
        _isLoading = false;
      });

      try {
        final reviews = await ApiService.getProviderReviews(widget.providerId);
        if (mounted) {
          setState(() {
            _reviews = reviews;
            _isLoadingReviews = false;
          });
        }
      } catch (e) {
        if (mounted) {
          setState(() {
            _reviewsError = e.toString().replaceAll('Exception: ', '');
            _isLoadingReviews = false;
          });
        }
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
      return Scaffold(
        backgroundColor: AppColors.clayBg,
        appBar: AppBar(
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_rounded),
            onPressed: () => Navigator.maybePop(context),
          ),
        ),
        body: const AppLoadingState(),
      );
    }

    if (_error != null) {
      return Scaffold(
        backgroundColor: AppColors.clayBg,
        appBar: AppBar(
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_rounded),
            onPressed: () => Navigator.maybePop(context),
          ),
          title: Text(lang.t('error')),
        ),
        body: AppErrorState(
          message: _error!,
          retryLabel: lang.t('retry'),
          onRetry: _loadData,
        ),
      );
    }

    final p = _provider;
    if (p == null) {
      return Scaffold(
        backgroundColor: AppColors.clayBg,
        appBar: AppBar(
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_rounded),
            onPressed: () => Navigator.maybePop(context),
          ),
          title: Text(lang.t('no_karigors_found')),
        ),
        body: AppEmptyState(
          icon: Icons.person_off_outlined,
          title: lang.t('no_karigors_found'),
        ),
      );
    }

    final isSelf = currentUser != null && currentUser.id == p.id;

    return Scaffold(
      backgroundColor: AppColors.clayBg,
      body: SafeArea(
        top: false,
        bottom: false,
        child: Column(
          children: [
            AppBar(
              leading: IconButton(
                icon: const Icon(Icons.arrow_back_rounded),
                onPressed: () => Navigator.maybePop(context),
              ),
              title: Text(p.name, maxLines: 1, overflow: TextOverflow.ellipsis),
              backgroundColor: AppColors.slate,
              foregroundColor: Colors.white,
            ),
            Expanded(
              child: SingleChildScrollView(
                child: Column(
                  children: [
                    Container(
                      height: 208,
                      width: double.infinity,
                      decoration: const BoxDecoration(
                        gradient: AppColors.slateGradient,
                      ),
                      alignment: Alignment.center,
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          ProfileAvatar(
                            imageUrl: p.avatarUrl,
                            name: p.name,
                            size: 76,
                            borderRadius: AppRadius.lg + 4,
                            fallbackGradient: AppColors.slateGradient,
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          Text(
                            p.displayName.isNotEmpty ? p.displayName : p.name,
                            style:
                                AppTextStyles.h2.copyWith(color: Colors.white),
                          ),
                          if (p.professionalTitle.isNotEmpty ||
                              p.category.isNotEmpty) ...[
                            const SizedBox(height: AppSpacing.xxs),
                            Text(
                              p.professionalTitle.isNotEmpty
                                  ? p.professionalTitle
                                  : lang.trCategory(p.category),
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.85),
                                fontSize: 13,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.all(AppSpacing.xl),
                      child: ResponsiveContentFrame(
                        maxWidth: 780,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                AppStatusBadge(
                                  label: p.isOnline
                                      ? lang.t('online')
                                      : lang.t('offline'),
                                  color: p.isOnline
                                      ? AppColors.success
                                      : AppColors.inkMuted,
                                  backgroundColor: p.isOnline
                                      ? AppColors.successSoft
                                      : AppColors.surfaceSubtle,
                                  icon: p.isOnline
                                      ? Icons.circle
                                      : Icons.circle_outlined,
                                ),
                                if (p.isVerified) ...[
                                  const SizedBox(width: AppSpacing.sm),
                                  AppStatusBadge(
                                    label: lang.t('verified'),
                                    color: AppColors.info,
                                    backgroundColor: AppColors.infoSoft,
                                    icon: Icons.verified_rounded,
                                  ),
                                ],
                                const Spacer(),
                                Row(
                                  children: [
                                    const Icon(
                                      Icons.star_rounded,
                                      color: AppColors.brassDark,
                                      size: 20,
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      '${p.rating.toStringAsFixed(1)} (${p.reviewCount} ${lang.t('reviews')})',
                                      style: AppTextStyles.h3
                                          .copyWith(fontSize: 13.5),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                            const SizedBox(height: AppSpacing.lg),
                            AppSurfaceCard(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  _buildDetailRow(
                                    Icons.badge_outlined,
                                    lang.t('karigor_id_label'),
                                    '#${p.id}',
                                  ),
                                  const SizedBox(height: AppSpacing.sm),
                                  if (p.displayName.isNotEmpty &&
                                      p.displayName != p.name) ...[
                                    _buildDetailRow(
                                      Icons.person_outline_rounded,
                                      lang.t('full_name_label'),
                                      p.name,
                                    ),
                                    const SizedBox(height: AppSpacing.sm),
                                  ],
                                  if (p.professionalTitle.isNotEmpty) ...[
                                    Text(p.professionalTitle,
                                        style: AppTextStyles.h2),
                                    const SizedBox(height: AppSpacing.md),
                                  ],
                                  _buildDetailRow(
                                    Icons.work_outline_rounded,
                                    lang.t('category_label'),
                                    lang.trCategory(p.category),
                                  ),
                                  if (p.experienceYears > 0) ...[
                                    const SizedBox(height: AppSpacing.sm),
                                    _buildDetailRow(
                                      Icons.workspace_premium_outlined,
                                      lang.t('experience'),
                                      '${p.experienceYears} ${lang.t('years')}',
                                    ),
                                  ],
                                  if (p.hourlyRate > 0) ...[
                                    const SizedBox(height: AppSpacing.sm),
                                    _buildDetailRow(
                                      Icons.payments_outlined,
                                      lang.t('hourly_rate_label'),
                                      '৳${p.hourlyRate.toStringAsFixed(0)} / ${lang.t('per_hour')}',
                                    ),
                                  ],
                                  if (p.serviceRadiusKm > 0) ...[
                                    const SizedBox(height: AppSpacing.sm),
                                    _buildDetailRow(
                                      Icons.radar_rounded,
                                      lang.t('service_radius_label'),
                                      '${p.serviceRadiusKm.toStringAsFixed(0)} ${lang.t('km_away')}',
                                    ),
                                  ],
                                  if (p.publicLocation.isNotEmpty) ...[
                                    const SizedBox(height: AppSpacing.sm),
                                    _buildDetailRow(
                                      Icons.location_on_outlined,
                                      lang.t('area_label'),
                                      p.publicLocation,
                                    ),
                                  ],
                                  if (p.distance != null) ...[
                                    const SizedBox(height: AppSpacing.sm),
                                    _buildDetailRow(
                                      Icons.near_me_outlined,
                                      lang.t('sort_distance'),
                                      '${p.distance!.toStringAsFixed(1)} ${lang.t('km_away')}',
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            if (p.skills.isNotEmpty) ...[
                              const SizedBox(height: AppSpacing.xl),
                              AppSectionHeader(title: lang.t('skills_label')),
                              const SizedBox(height: AppSpacing.sm),
                              Wrap(
                                spacing: AppSpacing.sm,
                                runSpacing: AppSpacing.xs,
                                children: p.skills.map((s) {
                                  final label = lang.isBengali
                                      ? (s['skill_name_bn'] ??
                                          s['skill_name_en'] ??
                                          '')
                                      : (s['skill_name_en'] ??
                                          s['skill_name_bn'] ??
                                          '');
                                  return Chip(
                                    label: Text('$label',
                                        style: const TextStyle(fontSize: 12.5)),
                                    backgroundColor: AppColors.sageBg,
                                  );
                                }).toList(),
                              ),
                            ],
                            const SizedBox(height: AppSpacing.xl),
                            AppSectionHeader(title: lang.t('about_label')),
                            const SizedBox(height: AppSpacing.sm),
                            AppSurfaceCard(
                              child: Text(
                                p.bio.isNotEmpty
                                    ? p.bio
                                    : lang.t('default_provider_bio'),
                                style: AppTextStyles.bodyMuted
                                    .copyWith(height: 1.5),
                              ),
                            ),
                            if (p.portfolioImages.isNotEmpty) ...[
                              const SizedBox(height: AppSpacing.xl),
                              AppSectionHeader(
                                  title: lang.t('portfolio_images_label')),
                              const SizedBox(height: AppSpacing.sm),
                              SizedBox(
                                height: 112,
                                child: ListView.separated(
                                  scrollDirection: Axis.horizontal,
                                  itemCount: p.portfolioImages.length,
                                  separatorBuilder: (_, __) =>
                                      const SizedBox(width: AppSpacing.sm + 2),
                                  itemBuilder: (_, i) {
                                    final img = p.portfolioImages[i];
                                    final url =
                                        img['image_url']?.toString() ?? '';
                                    return ClipRRect(
                                      borderRadius:
                                          BorderRadius.circular(AppRadius.md),
                                      child: CachedNetworkImage(
                                        imageUrl: url,
                                        width: 134,
                                        height: 112,
                                        fit: BoxFit.cover,
                                        errorWidget: (_, __, ___) => Container(
                                          width: 134,
                                          color: AppColors.panel,
                                          child: const Icon(
                                              Icons.broken_image_outlined),
                                        ),
                                      ),
                                    );
                                  },
                                ),
                              ),
                            ],
                            const SizedBox(height: AppSpacing.xl),
                            AppSectionHeader(
                                title: lang.t('ratings_reviews_title')),
                            const SizedBox(height: AppSpacing.sm),
                            if (_isLoadingReviews)
                              const Padding(
                                padding: EdgeInsets.all(AppSpacing.xl),
                                child:
                                    Center(child: CircularProgressIndicator()),
                              )
                            else if (_reviewsError != null)
                              AppErrorState(
                                message: _reviewsError!,
                                retryLabel: lang.t('retry'),
                                onRetry: () async {
                                  setState(() {
                                    _reviewsError = null;
                                    _isLoadingReviews = true;
                                  });
                                  try {
                                    final reviews =
                                        await ApiService.getProviderReviews(
                                      widget.providerId,
                                    );
                                    if (mounted) {
                                      setState(() {
                                        _reviews = reviews;
                                        _isLoadingReviews = false;
                                      });
                                    }
                                  } catch (e) {
                                    if (mounted) {
                                      setState(() {
                                        _reviewsError = e
                                            .toString()
                                            .replaceAll('Exception: ', '');
                                        _isLoadingReviews = false;
                                      });
                                    }
                                  }
                                },
                              )
                            else if (_reviews.isEmpty)
                              AppEmptyState(
                                icon: Icons.rate_review_outlined,
                                title: lang.t('no_reviews_yet'),
                              )
                            else
                              ..._reviews.map(
                                (r) => Padding(
                                  padding: const EdgeInsets.only(
                                      bottom: AppSpacing.sm + 2),
                                  child: AppSurfaceCard(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.spaceBetween,
                                          children: [
                                            Text(
                                              r['seeker_name']?.toString() ??
                                                  'Customer',
                                              style: AppTextStyles.h3
                                                  .copyWith(fontSize: 14),
                                            ),
                                            Row(
                                              children: [
                                                const Icon(
                                                  Icons.star_rounded,
                                                  size: 16,
                                                  color: AppColors.brassDark,
                                                ),
                                                const SizedBox(width: 2),
                                                Text(
                                                  '${r['rating']}',
                                                  style: const TextStyle(
                                                    fontWeight: FontWeight.w700,
                                                    color: AppColors.brassDark,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: AppSpacing.xs),
                                        Text(
                                          r['comment']?.toString() ?? '',
                                          style: AppTextStyles.bodyMuted,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            const SizedBox(height: AppSpacing.xxxl),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (!isSelf)
              Container(
                padding: const EdgeInsets.all(AppSpacing.lg),
                decoration: const BoxDecoration(
                  color: AppColors.panel,
                  border: Border(top: BorderSide(color: AppColors.line)),
                ),
                child: SafeArea(
                  top: false,
                  child: ResponsiveContentFrame(
                    maxWidth: 780,
                    child: Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            icon: const Icon(Icons.chat_bubble_outline_rounded),
                            label: Text(lang.t('message')),
                            onPressed: () {
                              if (currentUser == null) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content:
                                        Text(lang.t('sign_in_required_msg')),
                                  ),
                                );
                                return;
                              }
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) =>
                                      KarigorDirectChatScreen(karigor: p),
                                ),
                              );
                            },
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm + 2),
                        Expanded(
                          child: ElevatedButton.icon(
                            icon: const Icon(Icons.send_rounded),
                            label: Text(lang.t('book_now')),
                            onPressed: () {
                              if (currentUser == null) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content:
                                        Text(lang.t('sign_in_required_msg')),
                                  ),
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
        const SizedBox(width: AppSpacing.sm),
        Text('$label: ', style: AppTextStyles.bodyMuted),
        Expanded(
          child: Text(
            value,
            style: AppTextStyles.body.copyWith(fontWeight: FontWeight.w600),
          ),
        ),
      ],
    );
  }
}
