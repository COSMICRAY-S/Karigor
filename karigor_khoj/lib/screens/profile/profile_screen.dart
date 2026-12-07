import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../services/auth_provider.dart';
import '../../services/language_provider.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_components.dart';
import '../../widgets/profile_avatar.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final lang = context.watch<LanguageProvider>();
    final user = auth.currentUser;
    final roleColor = Theme.of(context).colorScheme.primary;
    final roleSoftColor = Theme.of(context).colorScheme.primaryContainer;

    if (user == null) {
      return Scaffold(
        backgroundColor: AppColors.clayBg,
        appBar: AppBar(title: Text(lang.t('profile_title'))),
        body: Center(
          child: ElevatedButton(
            onPressed: () => Navigator.pushNamedAndRemoveUntil(context, '/role-select', (r) => false),
            child: Text(lang.t('sign_in_btn')),
          ),
        ),
      );
    }

    final targetRole = user.role == 'karigor' ? 'seeker' : 'karigor';

    return Scaffold(
      backgroundColor: AppColors.clayBg,
      appBar: AppBar(
        title: Text(lang.t('profile_title')),
        actions: [
          IconButton(
            icon: const Icon(Icons.edit_outlined),
            onPressed: () => Navigator.pushNamed(context, '/edit-profile'),
          ),
          IconButton(
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => Navigator.pushNamed(context, '/settings'),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: ResponsiveContentFrame(
          maxWidth: 680,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AppSurfaceCard(
                child: Row(
                  children: [
                    ProfileAvatar(
                      imageUrl: user.primaryAvatarUrl,
                      name: user.name,
                      size: 64,
                      borderRadius: 32,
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
                                  user.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTextStyles.h2,
                                ),
                              ),
                              AppStatusBadge(
                                label: user.role.toUpperCase(),
                                color: roleColor,
                                backgroundColor: roleSoftColor,
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          if (user.email != null && user.email!.isNotEmpty)
                            Text(
                              user.email!,
                              style: AppTextStyles.bodyMuted.copyWith(fontSize: 12.5),
                            ),
                          if (user.phone != null && user.phone!.isNotEmpty)
                            Text(
                              user.phone!,
                              style: AppTextStyles.bodyMuted.copyWith(fontSize: 12.5),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              ElevatedButton.icon(
                onPressed: () => Navigator.pushNamed(context, '/edit-profile'),
                icon: const Icon(Icons.edit_outlined),
                label: Text(lang.t('edit_profile_title')),
              ),
              const SizedBox(height: AppSpacing.md),
              OutlinedButton.icon(
                onPressed: () => Navigator.pushNamed(context, '/location-settings'),
                icon: const Icon(Icons.location_on_outlined),
                label: Text(lang.t('location_settings_title')),
              ),
              const SizedBox(height: AppSpacing.md),
              OutlinedButton.icon(
                onPressed: auth.isLoading
                    ? null
                    : () async {
                        final ok = await auth.switchRole(targetRole);
                        if (ok && context.mounted) {
                          final route = targetRole == 'karigor' ? '/karigor-home' : '/seeker-home';
                          Navigator.pushNamedAndRemoveUntil(context, route, (r) => false);
                        }
                      },
                icon: const Icon(Icons.swap_horiz_rounded),
                label: Text('${lang.t('switch_role_btn')} (${targetRole.toUpperCase()})'),
              ),
              const SizedBox(height: AppSpacing.xl),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.danger,
                  side: const BorderSide(color: AppColors.danger),
                ),
                onPressed: () async {
                  final ok = await showAppConfirmDialog(
                    context,
                    title: lang.t('logout'),
                    message: lang.t('logout_confirm_msg'),
                    cancelLabel: lang.t('cancel'),
                    confirmLabel: lang.t('logout'),
                    isDestructive: true,
                  );
                  if (!ok) return;
                  await auth.logout();
                  if (context.mounted) {
                    Navigator.pushNamedAndRemoveUntil(context, '/role-select', (r) => false);
                  }
                },
                icon: const Icon(Icons.logout_rounded),
                label: Text(lang.t('logout')),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
