import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/provider_model.dart';
import '../services/api_service.dart';
import '../services/auth_provider.dart';
import '../services/language_provider.dart';
import '../theme/app_theme.dart';

class RequestJobModal extends StatefulWidget {
  final ProviderModel? targetKarigor;
  final VoidCallback? onSuccess;

  const RequestJobModal({
    super.key,
    this.targetKarigor,
    this.onSuccess,
  });

  static Future<void> show(
    BuildContext context, {
    ProviderModel? karigor,
    VoidCallback? onSuccess,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => RequestJobModal(
        targetKarigor: karigor,
        onSuccess: onSuccess,
      ),
    );
  }

  @override
  State<RequestJobModal> createState() => _RequestJobModalState();
}

class _RequestJobModalState extends State<RequestJobModal> {
  final _descController = TextEditingController();
  final _locController = TextEditingController();
  final _budgetController = TextEditingController();
  String? _errorMessage;
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    final user = context.read<AuthProvider>().currentUser;
    if (user?.currentLocation != null) {
      final loc = user!.currentLocation!;
      final text = [loc['area'], loc['city'], loc['address']]
          .where((e) => e != null && e.toString().trim().isNotEmpty)
          .join(', ');
      if (text.isNotEmpty) _locController.text = text;
    }
  }

  @override
  void dispose() {
    _descController.dispose();
    _locController.dispose();
    _budgetController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final karigor = widget.targetKarigor;
    final auth = context.read<AuthProvider>();
    final lang = context.read<LanguageProvider>();

    if (auth.currentUser == null || !auth.isLoggedIn) {
      setState(() => _errorMessage = 'Please sign in first.');
      return;
    }
    if (karigor == null) {
      setState(() => _errorMessage = 'No provider selected.');
      return;
    }
    if (karigor.id == auth.currentUser!.id) {
      setState(() => _errorMessage = 'You cannot send a booking request to yourself.');
      return;
    }

    final desc = _descController.text.trim();
    final loc = _locController.text.trim();
    final budgetStr = _budgetController.text.trim();

    if (desc.isEmpty || loc.isEmpty || budgetStr.isEmpty) {
      setState(() => _errorMessage = lang.t('fill_all_fields'));
      return;
    }

    final amount = double.tryParse(budgetStr);
    if (amount == null || amount <= 0) {
      setState(() => _errorMessage = 'Please enter a valid positive budget.');
      return;
    }

    setState(() {
      _errorMessage = null;
      _isSubmitting = true;
    });

    try {
      await ApiService.sendDirectBookingRequest(
        karigorId: karigor.id,
        description: desc,
        location: loc,
        amount: amount,
      );
      if (!mounted) return;
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            lang.isEnglish
                ? 'Booking request sent to ${karigor.name}!'
                : '${karigor.name}-কে বুকিং অনুরোধ পাঠানো হয়েছে!',
          ),
          backgroundColor: AppColors.success,
          behavior: SnackBarBehavior.floating,
        ),
      );
      widget.onSuccess?.call();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _errorMessage = e.toString().replaceAll('Exception: ', '');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LanguageProvider>();

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: Container(
        decoration: const BoxDecoration(
          color: AppColors.panel,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        padding: const EdgeInsets.fromLTRB(22, 12, 22, 26),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.line,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                lang.isEnglish ? 'Send Booking Request' : 'কাজের অনুরোধ পাঠান',
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: AppColors.ink,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                widget.targetKarigor != null
                    ? '${widget.targetKarigor!.name} (${lang.trCategory(widget.targetKarigor!.category)})'
                    : '',
                style: const TextStyle(fontSize: 12.5, color: AppColors.inkSoft),
              ),
              const SizedBox(height: 16),
              Text(
                lang.t('request_desc_label'),
                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: AppColors.ink),
              ),
              const SizedBox(height: 6),
              TextField(
                controller: _descController,
                maxLines: 3,
                decoration: InputDecoration(
                  hintText: lang.isEnglish
                      ? 'Describe the issue or required service...'
                      : 'আপনার সমস্যাটি বিস্তারিত লিখুন...',
                ),
              ),
              const SizedBox(height: 14),
              Text(
                lang.t('location_address_label'),
                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: AppColors.ink),
              ),
              const SizedBox(height: 6),
              TextField(
                controller: _locController,
                decoration: InputDecoration(
                  prefixIcon: const Icon(Icons.location_on_outlined, color: AppColors.inkSoft),
                  hintText: lang.isEnglish ? 'e.g. Mirpur 10, Dhaka' : 'যেমন: মিরপুর ১০, ঢাকা',
                ),
              ),
              const SizedBox(height: 14),
              Text(
                lang.t('budget_label'),
                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: AppColors.ink),
              ),
              const SizedBox(height: 6),
              TextField(
                controller: _budgetController,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  prefixIcon: Padding(
                    padding: EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    child: Text('৳',
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppColors.inkSoft)),
                  ),
                  hintText: '500',
                ),
              ),
              if (_errorMessage != null) ...[
                const SizedBox(height: 8),
                Text(_errorMessage!, style: const TextStyle(color: AppColors.danger, fontSize: 12)),
              ],
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(context),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        backgroundColor: AppColors.clayBg,
                        side: const BorderSide(color: AppColors.line),
                      ),
                      child: Text(lang.t('cancel'), style: const TextStyle(color: AppColors.inkSoft)),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ElevatedButton(
                      onPressed: _isSubmitting ? null : _submit,
                      style: ElevatedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        backgroundColor: AppColors.terracotta,
                      ),
                      child: _isSubmitting
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                            )
                          : Text(lang.t('request_service_btn')),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
