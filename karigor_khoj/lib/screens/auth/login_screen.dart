import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../services/api_service.dart';
import '../../services/auth_provider.dart';
import '../../services/language_provider.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_components.dart';
import '../../widgets/language_switch_button.dart';
import 'otp_verification_screen.dart';

class LoginScreen extends StatefulWidget {
  final String role;
  const LoginScreen({super.key, required this.role});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _obscurePassword = true;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    final lang = context.read<LanguageProvider>();
    final email = _emailController.text.trim();
    final pass = _passwordController.text;

    if (email.isEmpty || pass.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(lang.t('enter_credentials_msg'))),
      );
      return;
    }

    final auth = context.read<AuthProvider>();
    final outcome = await auth.login(email, pass, role: widget.role);

    if (!mounted) return;
    if (outcome == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(auth.error ?? lang.t('error')),
          backgroundColor: AppColors.danger,
        ),
      );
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
            email: outcome.email ?? email,
            purpose: 'email_verification',
            role: widget.role,
          ),
        ),
      );
    } else if (outcome.status == LoginStatus.requiresDeviceVerification) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => OtpVerificationScreen(
            email: outcome.email ?? email,
            purpose: 'new_device_login',
            role: widget.role,
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LanguageProvider>();
    final isKarigor = widget.role == 'karigor';
    final primaryColor = isKarigor ? AppColors.terracotta : AppColors.slate;

    return Theme(
      data: AppTheme.themeForRole(widget.role),
      child: Scaffold(
        backgroundColor: AppColors.clayBg,
        appBar: AppBar(
          backgroundColor: primaryColor,
          foregroundColor: Colors.white,
          title: Text(
            isKarigor
                ? lang.t('karigor_login_title')
                : lang.t('seeker_login_title'),
          ),
          actions: [
            const Center(child: LanguageSwitchButton(isDark: true)),
            IconButton(
              icon: const Icon(Icons.settings_outlined, size: 20),
              tooltip: lang.t('settings'),
              onPressed: () => Navigator.pushNamed(
                context,
                '/settings',
                arguments: widget.role,
              ),
            ),
          ],
        ),
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.xxl),
            child: ResponsiveContentFrame(
              maxWidth: 460,
              child: AppSurfaceCard(
                padding: const EdgeInsets.all(AppSpacing.xxl),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Container(
                        width: 68,
                        height: 68,
                        decoration: BoxDecoration(
                          color: primaryColor.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(AppRadius.lg),
                        ),
                        alignment: Alignment.center,
                        child: Icon(
                          isKarigor
                              ? Icons.engineering_rounded
                              : Icons.person_search_rounded,
                          size: 36,
                          color: primaryColor,
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    Text(
                      isKarigor
                          ? lang.t('karigor_login_heading')
                          : lang.t('seeker_login_heading'),
                      textAlign: TextAlign.center,
                      style: AppTextStyles.h1.copyWith(color: primaryColor),
                    ),
                    const SizedBox(height: AppSpacing.xxl),
                    TextField(
                      controller: _emailController,
                      keyboardType: TextInputType.emailAddress,
                      textInputAction: TextInputAction.next,
                      decoration: InputDecoration(
                        labelText: lang.t('email_label'),
                        prefixIcon: const Icon(Icons.email_outlined),
                        hintText: lang.t('email_hint'),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    TextField(
                      controller: _passwordController,
                      obscureText: _obscurePassword,
                      textInputAction: TextInputAction.done,
                      onSubmitted: (_) => _login(),
                      decoration: InputDecoration(
                        labelText: lang.t('password_label'),
                        prefixIcon: const Icon(Icons.lock_outline),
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
                    const SizedBox(height: AppSpacing.xxl),
                    Consumer<AuthProvider>(
                      builder: (_, auth, __) {
                        return ElevatedButton(
                          style: ElevatedButton.styleFrom(
                              backgroundColor: primaryColor),
                          onPressed: auth.isLoading ? null : _login,
                          child: auth.isLoading
                              ? const SizedBox(
                                  width: 22,
                                  height: 22,
                                  child: CircularProgressIndicator(
                                    color: Colors.white,
                                    strokeWidth: 2,
                                  ),
                                )
                              : Text(lang.t('login_btn')),
                        );
                      },
                    ),
                    const SizedBox(height: AppSpacing.md),
                    TextButton(
                      onPressed: () => Navigator.pushNamed(
                        context,
                        '/forgot-password',
                        arguments: widget.role,
                      ),
                      child: Text(
                        lang.t('forgot_password_btn'),
                        style: TextStyle(
                            color: primaryColor.withValues(alpha: 0.85)),
                      ),
                    ),
                    TextButton(
                      onPressed: () => Navigator.pushReplacementNamed(
                        context,
                        '/register',
                        arguments: widget.role,
                      ),
                      child: Text(
                        lang.t('register_prompt'),
                        style: TextStyle(color: primaryColor),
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
}
