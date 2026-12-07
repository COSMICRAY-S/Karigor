import 'package:flutter/material.dart';
import '../models/booking_model.dart';
import '../models/service_request_model.dart';
import '../services/language_provider.dart';
import '../theme/app_theme.dart';
import 'app_components.dart';
import 'profile_avatar.dart';

class ServiceRequestSummaryCard extends StatelessWidget {
  final ServiceRequestModel request;
  final LanguageProvider lang;
  final VoidCallback onTap;
  final bool showAppliedState;

  const ServiceRequestSummaryCard({
    super.key,
    required this.request,
    required this.lang,
    required this.onTap,
    this.showAppliedState = false,
  });

  @override
  Widget build(BuildContext context) {
    final primaryColor = Theme.of(context).colorScheme.primary;
    final alreadyApplied =
        showAppliedState && request.myApplication != null && request.myApplication!['status'] == 'pending';
    final categoryLabel = request.displayCategory(lang.isBengali);
    final skillLabel = request.displaySkill(lang.isBengali);

    return AppSurfaceCard(
      margin: const EdgeInsets.only(bottom: AppSpacing.md),
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              alreadyApplied
                  ? AppStatusBadge.fromStatus('applied', lang, overrideLabel: lang.t('applied_badge'))
                  : AppStatusBadge.fromStatus(request.status, lang),
              if (request.isArchived) ...[
                const SizedBox(width: AppSpacing.xs),
                AppStatusBadge(
                  label: lang.t('archived_badge'),
                  color: AppColors.inkSoft,
                  backgroundColor: AppColors.surfaceSubtle,
                ),
              ],
              const Spacer(),
              if (request.budgetAmount > 0)
                Text(
                  '৳ ${request.budgetAmount.toStringAsFixed(0)}',
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                    color: AppColors.success,
                  ),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            request.title.isNotEmpty ? request.title : request.description,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyles.h3.copyWith(fontSize: 15.5),
          ),
          if (categoryLabel.isNotEmpty) ...[
            const SizedBox(height: 3),
            Text(
              '$categoryLabel${skillLabel.isNotEmpty ? ' · $skillLabel' : ''}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: primaryColor,
              ),
            ),
          ],
          if (request.description.isNotEmpty && request.title.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.xs),
            Text(
              request.description,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.bodyMuted,
            ),
          ],
          const SizedBox(height: AppSpacing.md),
          Row(
            children: [
              if (request.displayLocation.isNotEmpty) ...[
                const Icon(Icons.location_on_outlined, size: 14, color: AppColors.inkSoft),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    request.displayLocation,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.caption,
                  ),
                ),
              ] else
                const Spacer(),
              const SizedBox(width: AppSpacing.sm),
              const Icon(Icons.people_outline, size: 14, color: AppColors.inkSoft),
              const SizedBox(width: 4),
              Text(
                '${request.applicationsCount} ${lang.t('applicants_section')}',
                style: AppTextStyles.caption,
              ),
              const SizedBox(width: 4),
              const Icon(Icons.chevron_right_rounded, size: 18, color: AppColors.inkMuted),
            ],
          ),
        ],
      ),
    );
  }
}

class BookingSummaryCard extends StatelessWidget {
  final BookingModel booking;
  final bool isSeeker;
  final LanguageProvider lang;
  final VoidCallback onTap;

  const BookingSummaryCard({
    super.key,
    required this.booking,
    required this.isSeeker,
    required this.lang,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final peerName = isSeeker ? booking.karigorName : booking.seekerName;
    final peerAvatar = isSeeker ? booking.karigorAvatarUrl : booking.seekerAvatarUrl;

    return AppSurfaceCard(
      margin: const EdgeInsets.only(bottom: AppSpacing.md),
      onTap: onTap,
      child: Row(
        children: [
          ProfileAvatar(
            imageUrl: peerAvatar,
            name: peerName,
            size: 48,
            borderRadius: AppRadius.md,
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        booking.serviceRequestTitle.isNotEmpty
                            ? booking.serviceRequestTitle
                            : peerName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.h3,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    AppStatusBadge.fromStatus(booking.status, lang),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  '$peerName · ৳${booking.agreedAmount.toStringAsFixed(0)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.bodyMuted,
                ),
                if (booking.location.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Row(
                    children: [
                      const Icon(Icons.location_on_outlined, size: 13, color: AppColors.inkSoft),
                      const SizedBox(width: 3),
                      Expanded(
                        child: Text(
                          booking.location,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTextStyles.caption,
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.xs),
          const Icon(Icons.chevron_right_rounded, color: AppColors.inkMuted),
        ],
      ),
    );
  }
}
