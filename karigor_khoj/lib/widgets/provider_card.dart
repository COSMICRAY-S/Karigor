import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/provider_model.dart';
import '../services/language_provider.dart';
import '../theme/app_theme.dart';
import 'app_components.dart';
import 'profile_avatar.dart';

class ProviderCard extends StatelessWidget {
  final ProviderModel provider;
  final VoidCallback onTap;

  const ProviderCard({super.key, required this.provider, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LanguageProvider>();
    final primaryColor = Theme.of(context).colorScheme.primary;

    return AppSurfaceCard(
      onTap: onTap,
      padding: const EdgeInsets.all(AppSpacing.md + 2),
      child: Row(
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              ProfileAvatar(
                imageUrl: provider.avatarUrl,
                name: provider.name,
                size: 54,
                borderRadius: 14,
                fallbackGradient: AppColors.slateGradient,
              ),
              Positioned(
                bottom: -2,
                right: -2,
                child: Container(
                  width: 14,
                  height: 14,
                  decoration: BoxDecoration(
                    color:
                        provider.isOnline ? AppColors.success : AppColors.offline,
                    shape: BoxShape.circle,
                    border: Border.all(color: AppColors.panel, width: 2),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(width: AppSpacing.md + 2),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        provider.name,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.h3,
                      ),
                    ),
                    if (provider.isVerified) ...[
                      const SizedBox(width: AppSpacing.xxs),
                      const Icon(
                        Icons.verified_rounded,
                        size: 16,
                        color: AppColors.info,
                      ),
                    ],
                  ],
                ),
                if (provider.professionalTitle.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    provider.professionalTitle,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.caption,
                  ),
                ],
                const SizedBox(height: AppSpacing.xs),
                Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.xxs,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      lang.trCategory(provider.category),
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: primaryColor,
                        fontWeight: FontWeight.w600,
                        fontSize: 12.5,
                      ),
                    ),
                    AppStatusBadge(
                      label: provider.isOnline
                          ? lang.t('online')
                          : lang.t('offline'),
                      color: provider.isOnline
                          ? AppColors.success
                          : AppColors.inkMuted,
                      backgroundColor: provider.isOnline
                          ? AppColors.successSoft
                          : AppColors.clayBg,
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.sm),
                Row(
                  children: [
                    const Icon(
                      Icons.star_rounded,
                      size: 15,
                      color: AppColors.brassDark,
                    ),
                    const SizedBox(width: 2),
                    Text(
                      provider.rating.toStringAsFixed(1),
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.ink,
                      ),
                    ),
                    Text(
                      ' (${provider.reviewCount})',
                      style: AppTextStyles.caption,
                    ),
                    if (provider.hourlyRate > 0) ...[
                      const SizedBox(width: AppSpacing.sm),
                      Text(
                        '৳${provider.hourlyRate.toInt()}/${lang.t('per_hour')}',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: primaryColor,
                        ),
                      ),
                    ],
                    const Spacer(),
                    if (provider.distance != null) ...[
                      const Icon(
                        Icons.location_on_outlined,
                        size: 14,
                        color: AppColors.inkSoft,
                      ),
                      const SizedBox(width: 2),
                      Text(
                        '${provider.distance!.toStringAsFixed(1)} ${lang.t('km_away')}',
                        style: AppTextStyles.caption,
                      ),
                    ] else if (provider.publicLocation.isNotEmpty) ...[
                      const Icon(
                        Icons.location_on_outlined,
                        size: 14,
                        color: AppColors.inkSoft,
                      ),
                      const SizedBox(width: 2),
                      Flexible(
                        child: Text(
                          provider.publicLocation,
                          overflow: TextOverflow.ellipsis,
                          style: AppTextStyles.caption,
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          const Icon(
            Icons.chevron_right_rounded,
            size: 20,
            color: AppColors.inkMuted,
          ),
        ],
      ),
    );
  }
}
