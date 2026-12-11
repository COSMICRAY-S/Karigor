import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../services/auth_provider.dart';
import '../../services/language_provider.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_components.dart';
import '../../widgets/language_switch_button.dart';
import 'otp_verification_screen.dart';

class RegisterScreen extends StatefulWidget {
  final String role;
  const RegisterScreen({super.key, required this.role});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  late String _selectedRole;
  bool _obscurePassword = true;
  bool _obscureConfirm = true;

  @override
  void initState() {
    super.initState();
    _selectedRole = widget.role == 'karigor' ? 'karigor' : 'seeker';
  }

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  Future<void> _register() async {
    final lang = context.read<LanguageProvider>();
    final name = _nameController.text.trim();
    final email = _emailController.text.trim();
    final password = _passwordController.text;
    final confirm = _confirmPasswordController.text;

    if (name.isEmpty || email.isEmpty || password.isEmpty || confirm.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(lang.t('fill_all_fields'))),
      );
      return;
    }
    if (!email.contains('@') || !email.contains('.')) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(lang.t('valid_email_required'))),
      );
      return;
    }
    if (password.length < 6) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(lang.t('password_min_length'))),
      );
      return;
    }
    if (password != confirm) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(lang.t('passwords_do_not_match'))),
      );
      return;
    }

    final auth = context.read<AuthProvider>();
    final ok = await auth.register(
      name: name,
      email: email,
      password: password,
      confirmPassword: confirm,
      role: _selectedRole,
    );

    if (!mounted) return;
    if (ok) {
      if (auth.currentUser != null) {
        final route = auth.currentUser!.role == 'karigor'
            ? '/karigor-home'
            : '/seeker-home';
        Navigator.pushNamedAndRemoveUntil(context, route, (route) => false);
        return;
      }
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => OtpVerificationScreen(
            email: auth.pendingEmail ?? email,
            purpose: 'email_verification',
            role: _selectedRole,
          ),
        ),
      );
    } else if (auth.error != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(auth.error!),
          backgroundColor: AppColors.danger,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LanguageProvider>();
    final isKarigor = _selectedRole == 'karigor';
    final primaryColor = isKarigor ? AppColors.terracotta : AppColors.slate;

    return Theme(
      data: AppTheme.themeForRole(_selectedRole),
      child: Scaffold(
        backgroundColor: AppColors.clayBg,
        appBar: AppBar(
          backgroundColor: primaryColor,
          foregroundColor: Colors.white,
          title: Text(lang.t('register_title')),
          actions: [
            const Center(child: LanguageSwitchButton(isDark: true)),
            IconButton(
              icon: const Icon(Icons.settings_outlined, size: 20),
              tooltip: lang.t('settings'),
              onPressed: () => Navigator.pushNamed(
                context,
                '/settings',
                arguments: _selectedRole,
              ),
            ),
          ],
        ),
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.xxl),
            child: ResponsiveContentFrame(
              maxWidth: 480,
              child: AppSurfaceCard(
                padding: const EdgeInsets.all(AppSpacing.xxl),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      isKarigor
                          ? lang.t('karigor_reg_heading')
                          : lang.t('seeker_reg_heading'),
                      textAlign: TextAlign.center,
                      style: AppTextStyles.h1.copyWith(color: primaryColor),
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    Text(
                      lang.t('account_type_label'),
                      style: AppTextStyles.body
                          .copyWith(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    SegmentedButton<String>(
                      style: ButtonStyle(
                        backgroundColor:
                            WidgetStateProperty.resolveWith((states) {
                          return states.contains(WidgetState.selected)
                              ? primaryColor
                              : AppColors.panel;
                        }),
                        foregroundColor:
                            WidgetStateProperty.resolveWith((states) {
                          return states.contains(WidgetState.selected)
                              ? Colors.white
                              : AppColors.ink;
                        }),
                      ),
                      segments: [
                        ButtonSegment(
                          value: 'seeker',
                          label: Text(
                            lang.t('seeker_card_title'),
                            overflow: TextOverflow.ellipsis,
                          ),
                          icon: const Icon(Icons.person_search_rounded),
                        ),
                        ButtonSegment(
                          value: 'karigor',
                          label: Text(
                            lang.t('karigor_card_title'),
                            overflow: TextOverflow.ellipsis,
                          ),
                          icon: const Icon(Icons.engineering_rounded),
                        ),
                      ],
                      selected: {_selectedRole},
                      onSelectionChanged: (set) =>
                          setState(() => _selectedRole = set.first),
                    ),
                    const SizedBox(height: AppSpacing.xl),
                    TextField(
                      controller: _nameController,
                      textInputAction: TextInputAction.next,
                      decoration: InputDecoration(
                        labelText: lang.t('full_name_label'),
                        prefixIcon: const Icon(Icons.person_outline_rounded),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md + 2),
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
                    const SizedBox(height: AppSpacing.md + 2),
                    TextField(
                      controller: _passwordController,
                      obscureText: _obscurePassword,
                      textInputAction: TextInputAction.next,
                      decoration: InputDecoration(
                        labelText: lang.t('password_label'),
                        prefixIcon: const Icon(Icons.lock_outline_rounded),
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
                    const SizedBox(height: AppSpacing.md + 2),
                    TextField(
                      controller: _confirmPasswordController,
                      obscureText: _obscureConfirm,
                      textInputAction: TextInputAction.done,
                      onSubmitted: (_) => _register(),
                      decoration: InputDecoration(
                        labelText: lang.t('confirm_password_label'),
                        prefixIcon: const Icon(Icons.lock_reset_outlined),
                        suffixIcon: IconButton(
                          icon: Icon(
                            _obscureConfirm
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                          ),
                          onPressed: () => setState(
                              () => _obscureConfirm = !_obscureConfirm),
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xxl),
                    Consumer<AuthProvider>(
                      builder: (_, auth, __) {
                        return ElevatedButton(
                          style: ElevatedButton.styleFrom(
                              backgroundColor: primaryColor),
                          onPressed: auth.isLoading ? null : _register,
                          child: auth.isLoading
                              ? const SizedBox(
                                  width: 22,
                                  height: 22,
                                  child: CircularProgressIndicator(
                                    color: Colors.white,
                                    strokeWidth: 2,
                                  ),
                                )
                              : Text(lang.t('register_btn')),
                        );
                      },
                    ),
                    const SizedBox(height: AppSpacing.md),
                    TextButton(
                      onPressed: () => Navigator.pushReplacementNamed(
                        context,
                        '/login',
                        arguments: _selectedRole,
                      ),
                      child: Text(
                        lang.t('already_have_account'),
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
