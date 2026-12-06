import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../services/auth_provider.dart';
import '../../services/language_provider.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_components.dart';
import '../../widgets/language_switch_button.dart';

class OtpVerificationScreen extends StatefulWidget {
  final String email;
  final String purpose; // 'email_verification' or 'new_device_login'

  const OtpVerificationScreen({
    super.key,
    required this.email,
    required this.purpose,
  });

  @override
  State<OtpVerificationScreen> createState() => _OtpVerificationScreenState();
}

class _OtpVerificationScreenState extends State<OtpVerificationScreen> {
  final _otpController = TextEditingController();
  int _cooldownSeconds = 30;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _startCooldown();
  }

  void _startCooldown() {
    _timer?.cancel();
    setState(() => _cooldownSeconds = 30);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      if (_cooldownSeconds <= 1) {
        t.cancel();
        setState(() => _cooldownSeconds = 0);
      } else {
        setState(() => _cooldownSeconds--);
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _otpController.dispose();
    super.dispose();
  }

  Future<void> _verify() async {
    final otp = _otpController.text.trim();
    final lang = context.read<LanguageProvider>();
    if (otp.length < 4) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(lang.t('otp_label'))),
      );
      return;
    }

    final auth = context.read<AuthProvider>();
    final bool ok;
    if (widget.purpose == 'new_device_login') {
      ok = await auth.verifyDevice(email: widget.email, otp: otp);
    } else {
      ok = await auth.verifyEmail(email: widget.email, otp: otp);
    }

    if (!mounted) return;
    if (ok && auth.currentUser != null) {
      final route =
          auth.currentUser!.role == 'karigor' ? '/karigor-home' : '/seeker-home';
      Navigator.pushNamedAndRemoveUntil(context, route, (r) => false);
    } else if (auth.error != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(auth.error!), backgroundColor: AppColors.danger),
      );
    }
  }

  Future<void> _resend() async {
    if (_cooldownSeconds > 0) return;
    final auth = context.read<AuthProvider>();
    final lang = context.read<LanguageProvider>();
    final ok = await auth.resendOtp(email: widget.email, purpose: widget.purpose);
    if (!mounted) return;
    if (ok) {
      _startCooldown();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(lang.t('otp_resent_success')),
          backgroundColor: AppColors.success,
        ),
      );
    } else if (auth.error != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(auth.error!), backgroundColor: AppColors.danger),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LanguageProvider>();
    final auth = context.watch<AuthProvider>();
    final isNewDevice = widget.purpose == 'new_device_login';

    return Scaffold(
      backgroundColor: AppColors.clayBg,
      appBar: AppBar(
        backgroundColor: AppColors.slate,
        foregroundColor: Colors.white,
        title: Text(
          isNewDevice
              ? lang.t('device_verification_title')
              : lang.t('email_verification_title'),
        ),
        actions: const [
          Padding(
            padding: EdgeInsets.only(right: 12),
            child: Center(child: LanguageSwitchButton(isDark: true)),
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
                        color: AppColors.terracottaSoft,
                        borderRadius: BorderRadius.circular(AppRadius.lg),
                      ),
                      alignment: Alignment.center,
                      child: Icon(
                        isNewDevice
                            ? Icons.phonelink_lock_rounded
                            : Icons.mark_email_read_outlined,
                        size: 36,
                        color: AppColors.terracotta,
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  Text(
                    isNewDevice
                        ? lang.t('device_verification_title')
                        : lang.t('email_verification_title'),
                    textAlign: TextAlign.center,
                    style: AppTextStyles.h1,
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    '${lang.t('otp_sent_to')}\n${widget.email}',
                    textAlign: TextAlign.center,
                    style: AppTextStyles.bodyMuted.copyWith(height: 1.45),
                  ),
                  if (auth.pendingDebugOtp != null) ...[
                    const SizedBox(height: AppSpacing.md),
                    Container(
                      padding: const EdgeInsets.all(AppSpacing.sm + 2),
                      decoration: BoxDecoration(
                        color: AppColors.sageBg,
                        borderRadius: BorderRadius.circular(AppRadius.sm),
                        border: Border.all(
                          color: AppColors.slateLight.withValues(alpha: 0.4),
                        ),
                      ),
                      child: Text(
                        'Dev Console OTP: ${auth.pendingDebugOtp}',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          color: AppColors.slateDark,
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: AppSpacing.xxl),
                  TextField(
                    controller: _otpController,
                    keyboardType: TextInputType.number,
                    maxLength: 6,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 22,
                      letterSpacing: 8,
                      fontWeight: FontWeight.bold,
                    ),
                    decoration: InputDecoration(
                      labelText: lang.t('otp_label'),
                      counterText: '',
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xxl),
                  ElevatedButton(
                    onPressed: auth.isLoading ? null : _verify,
                    child: auth.isLoading
                        ? const SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(
                              color: Colors.white,
                              strokeWidth: 2,
                            ),
                          )
                        : Text(lang.t('verify_otp_btn')),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  TextButton(
                    onPressed:
                        (_cooldownSeconds > 0 || auth.isLoading) ? null : _resend,
                    child: Text(
                      _cooldownSeconds > 0
                          ? '${lang.t('resend_in')} ${_cooldownSeconds}s'
                          : lang.t('resend_otp_btn'),
                      style: TextStyle(
                        color: _cooldownSeconds > 0
                            ? AppColors.inkSoft
                            : AppColors.terracotta,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
