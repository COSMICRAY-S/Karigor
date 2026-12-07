import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../services/api_service.dart';
import '../services/auth_provider.dart';
import '../services/language_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/app_components.dart';
import '../widgets/language_switch_button.dart';
import 'auth/otp_verification_screen.dart';

class RoleSelectScreen extends StatefulWidget {
  const RoleSelectScreen({super.key});

  @override
  State<RoleSelectScreen> createState() => _RoleSelectScreenState();
}

class _RoleSelectScreenState extends State<RoleSelectScreen> {
  String _selectedRole = 'seeker';
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _obscurePassword = true;
  String? _errorMessage;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _handleLogin() async {
    final lang = context.read<LanguageProvider>();
    final input = _emailController.text.trim();
    final pass = _passwordController.text;

    if (input.isEmpty || pass.isEmpty) {
      setState(() => _errorMessage = lang.t('enter_credentials_msg'));
      return;
    }

    setState(() => _errorMessage = null);

    final auth = context.read<AuthProvider>();
    final outcome = await auth.login(input, pass, role: _selectedRole);

    if (!mounted) return;
    if (outcome == null) {
      setState(() => _errorMessage = auth.error ?? lang.t('error'));
      return;
    }

    if (outcome.status == LoginStatus.authenticated &&
        auth.currentUser != null) {
      final route = auth.currentUser!.role == 'karigor'
          ? '/karigor-home'
          : '/seeker-home';
      Navigator.pushNamedAndRemoveUntil(context, route, (r) => false);
    } else if (outcome.status == LoginStatus.requiresEmailVerification) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => OtpVerificationScreen(
            email: outcome.email ?? input,
            purpose: 'email_verification',
          ),
        ),
      );
    } else if (outcome.status == LoginStatus.requiresDeviceVerification) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => OtpVerificationScreen(
            email: outcome.email ?? input,
            purpose: 'new_device_login',
            role: _selectedRole,
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LanguageProvider>();
    final auth = context.watch<AuthProvider>();
    final disableAnimations = MediaQuery.disableAnimationsOf(context);

    return Theme(
      data: AppTheme.themeForRole(_selectedRole),
      child: Scaffold(
        body: Container(
          width: double.infinity,
          height: double.infinity,
          decoration: const BoxDecoration(
            gradient: AppColors.roleScreenGradient,
          ),
          child: SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.xl,
                vertical: AppSpacing.lg,
              ),
              child: ResponsiveContentFrame(
                maxWidth: 480,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const LanguageSwitchButton(isDark: true),
                        IconButton(
                          icon: Icon(
                            Icons.settings_outlined,
                            color: Colors.white.withValues(alpha: 0.85),
                            size: 22,
                          ),
                          tooltip: lang.t('settings'),
                          onPressed: () => Navigator.pushNamed(
                            context,
                            '/settings',
                            arguments: _selectedRole,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    Center(
                      child: Container(
                        width: 68,
                        height: 68,
                        decoration: BoxDecoration(
                          gradient: AppColors.brassGradient,
                          borderRadius: BorderRadius.circular(AppRadius.lg + 2),
                          boxShadow: AppTheme.liftShadow,
                        ),
                        alignment: Alignment.center,
                        child: const Icon(
                          Icons.handyman_rounded,
                          size: 34,
                          color: Colors.white,
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    Text(
                      lang.t('app_name'),
                      textAlign: TextAlign.center,
                      style: AppTextStyles.display.copyWith(
                        fontSize: 28,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xxs),
                    Text(
                      lang.t('tagline'),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 13.5,
                        color: Colors.white.withValues(alpha: 0.75),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xxl),
                    _buildRoleCard(
                      roleKey: 'seeker',
                      icon: Icons.person_search_rounded,
                      iconGradient: AppColors.slateGradient,
                      title: lang.t('seeker_card_title'),
                      subtitle: lang.t('seeker_card_subtitle'),
                      selectedColor: AppColors.slate,
                      disableAnimations: disableAnimations,
                    ),
                    const SizedBox(height: AppSpacing.md),
                    _buildRoleCard(
                      roleKey: 'karigor',
                      icon: Icons.engineering_rounded,
                      iconGradient: AppColors.terracottaGradient,
                      title: lang.t('karigor_card_title'),
                      subtitle: lang.t('karigor_card_subtitle'),
                      selectedColor: AppColors.terracotta,
                      disableAnimations: disableAnimations,
                    ),
                    const SizedBox(height: AppSpacing.xxl),
                    Container(
                      padding: const EdgeInsets.all(AppSpacing.xl),
                      decoration: BoxDecoration(
                        color: AppColors.panel,
                        borderRadius: BorderRadius.circular(AppRadius.xl),
                        boxShadow: AppTheme.liftShadow,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          TextField(
                            controller: _emailController,
                            keyboardType: TextInputType.emailAddress,
                            textInputAction: TextInputAction.next,
                            decoration: InputDecoration(
                              labelText: lang.t('email_label'),
                              hintText: lang.t('email_hint'),
                              prefixIcon:
                                  const Icon(Icons.mail_outline_rounded),
                            ),
                          ),
                          const SizedBox(height: AppSpacing.md),
                          TextField(
                            controller: _passwordController,
                            obscureText: _obscurePassword,
                            textInputAction: TextInputAction.done,
                            onSubmitted: (_) => _handleLogin(),
                            decoration: InputDecoration(
                              labelText: lang.t('password_label'),
                              hintText: lang.t('password_hint'),
                              prefixIcon:
                                  const Icon(Icons.lock_outline_rounded),
                              suffixIcon: IconButton(
                                icon: Icon(
                                  _obscurePassword
                                      ? Icons.visibility_outlined
                                      : Icons.visibility_off_outlined,
                                ),
                                onPressed: () => setState(
                                    () => _obscurePassword = !_obscurePassword),
                              ),
                            ),
                          ),
                          if (_errorMessage != null) ...[
                            const SizedBox(height: AppSpacing.md),
                            Container(
                              padding: const EdgeInsets.all(AppSpacing.sm + 2),
                              decoration: BoxDecoration(
                                color: AppColors.dangerSoft,
                                borderRadius:
                                    BorderRadius.circular(AppRadius.sm),
                                border: Border.all(
                                  color:
                                      AppColors.danger.withValues(alpha: 0.35),
                                ),
                              ),
                              child: Text(
                                _errorMessage!,
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  color: AppColors.danger,
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          ],
                          const SizedBox(height: AppSpacing.lg),
                          ElevatedButton(
                            onPressed: auth.isLoading ? null : _handleLogin,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: _selectedRole == 'karigor'
                                  ? AppColors.terracotta
                                  : AppColors.slate,
                            ),
                            child: auth.isLoading
                                ? const SizedBox(
                                    width: 22,
                                    height: 22,
                                    child: CircularProgressIndicator(
                                      color: Colors.white,
                                      strokeWidth: 2,
                                    ),
                                  )
                                : Text(lang.t('sign_in_btn')),
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          Wrap(
                            alignment: WrapAlignment.center,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: AppSpacing.xs,
                            children: [
                              TextButton(
                                onPressed: () => Navigator.pushNamed(
                                  context,
                                  '/register',
                                  arguments: _selectedRole,
                                ),
                                child: Text(lang.t('create_account_btn')),
                              ),
                              TextButton(
                                onPressed: () => Navigator.pushNamed(
                                  context,
                                  '/forgot-password',
                                  arguments: _selectedRole,
                                ),
                                child: Text(
                                  lang.t('forgot_password_btn'),
                                  style:
                                      const TextStyle(color: AppColors.inkSoft),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildRoleCard({
    required String roleKey,
    required IconData icon,
    required LinearGradient iconGradient,
    required String title,
    required String subtitle,
    required Color selectedColor,
    required bool disableAnimations,
  }) {
    final isSelected = _selectedRole == roleKey;

    return InkWell(
      onTap: () => setState(() => _selectedRole = roleKey),
      borderRadius: BorderRadius.circular(AppRadius.lg + 2),
      child: AnimatedContainer(
        duration: disableAnimations
            ? Duration.zero
            : const Duration(milliseconds: 180),
        padding: const EdgeInsets.all(AppSpacing.lg),
        decoration: BoxDecoration(
          color: isSelected
              ? selectedColor.withValues(alpha: 0.2)
              : Colors.white.withValues(alpha: 0.07),
          borderRadius: BorderRadius.circular(AppRadius.lg + 2),
          border: Border.all(
            color: isSelected
                ? selectedColor
                : Colors.white.withValues(alpha: 0.16),
            width: isSelected ? 1.6 : 1,
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                gradient: iconGradient,
                borderRadius: BorderRadius.circular(AppRadius.md),
              ),
              alignment: Alignment.center,
              child: Icon(icon, size: 24, color: Colors.white),
            ),
            const SizedBox(width: AppSpacing.md + 2),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: AppTextStyles.h3.copyWith(color: Colors.white),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: Colors.white.withValues(alpha: 0.72),
                      height: 1.35,
                    ),
                  ),
                ],
              ),
            ),
            Icon(
              isSelected
                  ? Icons.check_circle_rounded
                  : Icons.radio_button_unchecked_rounded,
              color: isSelected
                  ? selectedColor
                  : Colors.white.withValues(alpha: 0.45),
              size: 22,
            ),
          ],
        ),
      ),
    );
  }
}
