import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../services/auth_provider.dart';
import '../../services/language_provider.dart';
import '../../theme/app_theme.dart';
import '../../widgets/profile_avatar.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final lang = context.watch<LanguageProvider>();
    final user = auth.currentUser;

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
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: AppColors.panel,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: AppColors.line),
                boxShadow: AppTheme.softShadow,
              ),
              child: Row(
                children: [
                  ProfileAvatar(
                    imageUrl: user.primaryAvatarUrl,
                    name: user.name,
                    size: 64,
                    borderRadius: 32,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          user.name,
                          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          user.email ?? '',
                          style: const TextStyle(fontSize: 12.5, color: AppColors.inkSoft),
                        ),
                        if (user.phone != null && user.phone!.isNotEmpty)
                          Text(
                            user.phone!,
                            style: const TextStyle(fontSize: 12.5, color: AppColors.inkSoft),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: () => Navigator.pushNamed(context, '/edit-profile'),
              icon: const Icon(Icons.edit),
              label: Text(lang.t('edit_profile_title')),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: () => Navigator.pushNamed(context, '/location-settings'),
              icon: const Icon(Icons.location_on_outlined),
              label: Text(lang.t('location_settings_title')),
            ),
            const SizedBox(height: 12),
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
              icon: const Icon(Icons.swap_horiz),
              label: Text('${lang.t('switch_role_btn')} (${targetRole.toUpperCase()})'),
            ),
            const SizedBox(height: 24),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.danger,
                side: const BorderSide(color: AppColors.danger),
              ),
              onPressed: () async {
                await auth.logout();
                if (context.mounted) {
                  Navigator.pushNamedAndRemoveUntil(context, '/role-select', (r) => false);
                }
              },
              icon: const Icon(Icons.logout),
              label: Text(lang.t('logout')),
            ),
          ],
        ),
      ),
    );
  }
}
