import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../services/auth_provider.dart';
import '../services/language_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/app_components.dart';
import '../widgets/language_switch_button.dart';

class SettingsScreen extends StatefulWidget {
  final String? role;

  const SettingsScreen({super.key, this.role});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool _notificationsEnabled = true;

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final lang = context.watch<LanguageProvider>();
    final user = auth.currentUser;
    final role = user?.role ?? widget.role;
    final roleColor = role == 'seeker' ? AppColors.slate : AppColors.terracotta;
    final roleSoftColor =
        role == 'seeker' ? AppColors.sageBg : AppColors.terracottaSoft;

    return Theme(
      data: AppTheme.themeForRole(role),
      child: Scaffold(
        backgroundColor: AppColors.clayBg,
        appBar: AppBar(
          title: Text(lang.t('settings_title')),
          backgroundColor: AppColors.panel,
          foregroundColor: AppColors.ink,
          elevation: 0,
          actions: const [
            Padding(
              padding: EdgeInsets.only(right: 14),
              child: Center(
                child: LanguageSwitchButton(isDark: false),
              ),
            ),
          ],
        ),
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: ResponsiveContentFrame(
            maxWidth: 720,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // ─── SECTION 1: LANGUAGE SWITCH & PREFERENCES ───
                AppSectionHeader(
                  icon: Icons.language_rounded,
                  title: lang.t('language_section_title'),
                ),
                const SizedBox(height: AppSpacing.sm),
                const LanguageSettingsCard(),

                const SizedBox(height: AppSpacing.md),
                AppSurfaceCard(
                  padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.md, vertical: AppSpacing.sm),
                  backgroundColor: roleSoftColor,
                  borderColor: roleColor.withValues(alpha: 0.25),
                  child: Row(
                    children: [
                      Icon(Icons.account_circle_outlined,
                          size: 18, color: roleColor),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: Text(
                          user != null
                              ? '${lang.t('saved_for_user')}: ${user.name} (${user.role.toUpperCase()})'
                              : lang.t('guest_user'),
                          style: TextStyle(
                            fontSize: 12.5,
                            color: roleColor,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      AppStatusBadge(
                        label: lang.isEnglish ? 'EN' : 'বাং',
                        color: roleColor,
                        backgroundColor: roleSoftColor,
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: AppSpacing.xl),

                // ─── SECTION 2: GENERAL NOTIFICATIONS ───
                AppSectionHeader(
                  icon: Icons.tune_rounded,
                  title: lang.t('general_section_title'),
                ),
                const SizedBox(height: AppSpacing.sm),
                AppSurfaceCard(
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: [
                      SwitchListTile(
                        value: _notificationsEnabled,
                        activeThumbColor: roleColor,
                        title: Text(
                          lang.t('push_notifications'),
                          style: AppTextStyles.label.copyWith(fontSize: 14.5),
                        ),
                        subtitle: Text(
                          lang.t('push_notifications_sub'),
                          style: AppTextStyles.caption,
                        ),
                        secondary: const Icon(
                            Icons.notifications_active_outlined,
                            color: AppColors.brassDark),
                        onChanged: (val) =>
                            setState(() => _notificationsEnabled = val),
                      ),
                      if (user != null) ...[
                        const Divider(
                            height: 1, indent: 56, color: AppColors.line),
                        ListTile(
                          leading: Icon(Icons.location_on_outlined,
                              color: roleColor),
                          title: Text(
                            lang.t('location_settings_title'),
                            style: AppTextStyles.label.copyWith(fontSize: 14.5),
                          ),
                          subtitle: Text(
                            lang.t('manual_location_section_title'),
                            style: AppTextStyles.caption,
                          ),
                          trailing: const Icon(Icons.chevron_right_rounded,
                              color: AppColors.inkSoft),
                          onTap: () => Navigator.pushNamed(
                              context, '/location-settings'),
                        ),
                      ],
                    ],
                  ),
                ),

                const SizedBox(height: AppSpacing.xl),

                // ─── SECTION 3: ACCOUNT INFO ───
                AppSectionHeader(
                  icon: Icons.person_outline_rounded,
                  title: lang.t('account_section_title'),
                ),
                const SizedBox(height: AppSpacing.sm),
                AppSurfaceCard(
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: [
                      ListTile(
                        leading: Icon(Icons.badge_outlined, color: roleColor),
                        title: Text(
                          user?.name ?? lang.t('guest_user'),
                          style: AppTextStyles.label.copyWith(fontSize: 14.5),
                        ),
                        subtitle: Text(
                          user?.phone ??
                              user?.email ??
                              lang.t('no_contact_info'),
                          style: AppTextStyles.caption,
                        ),
                      ),
                      if (user != null) ...[
                        const Divider(
                            height: 1, indent: 56, color: AppColors.line),
                        ListTile(
                          leading: Icon(Icons.work_outline_rounded,
                              color: roleColor),
                          title: Text(
                            '${lang.t('user_role')}: ${user.role.toUpperCase()}',
                            style: AppTextStyles.body.copyWith(fontSize: 13.5),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),

                const SizedBox(height: AppSpacing.xl),

                // ─── SECTION 4: ABOUT APP ───
                AppSectionHeader(
                  icon: Icons.info_outline_rounded,
                  title: lang.t('about_section_title'),
                ),
                const SizedBox(height: AppSpacing.sm),
                AppSurfaceCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              color: AppColors.brassSoft,
                              borderRadius: BorderRadius.circular(AppRadius.md),
                              border: Border.all(
                                  color: AppColors.brassDark
                                      .withValues(alpha: 0.25)),
                            ),
                            alignment: Alignment.center,
                            child: const Icon(Icons.handyman_rounded,
                                color: AppColors.brassDark, size: 22),
                          ),
                          const SizedBox(width: AppSpacing.md),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  lang.t('about_app_name'),
                                  style: AppTextStyles.h3,
                                ),
                                Text(
                                  lang.t('app_version'),
                                  style: AppTextStyles.caption,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.md),
                      Text(
                        lang.t('app_desc'),
                        style: AppTextStyles.bodyMuted.copyWith(fontSize: 12.5),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: AppSpacing.xxl),

                if (user != null)
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.danger,
                      side: const BorderSide(color: AppColors.danger),
                      minimumSize: const Size.fromHeight(48),
                    ),
                    icon: const Icon(Icons.logout_rounded),
                    label: Text(lang.t('logout')),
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
                        Navigator.pushNamedAndRemoveUntil(
                            context, '/role-select', (r) => false);
                      }
                    },
                  ),

                const SizedBox(height: AppSpacing.xl),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
