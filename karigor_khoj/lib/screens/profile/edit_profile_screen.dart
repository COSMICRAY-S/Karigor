import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import '../../data/bangladesh_locations.dart';
import '../../services/api_service.dart';
import '../../services/auth_provider.dart';
import '../../services/language_provider.dart';
import '../../services/location_helper.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_components.dart';
import '../../widgets/bangladesh_location_selector.dart';
import '../../widgets/profile_avatar.dart';

class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({super.key});

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  final _nameCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _titleCtrl = TextEditingController();
  final _addressCtrl = TextEditingController();
  final _cityCtrl = TextEditingController();
  final _areaCtrl = TextEditingController();
  final _bioCtrl = TextEditingController();
  final _expCtrl = TextEditingController();
  final _rateCtrl = TextEditingController();

  bool _isLoading = true;
  bool _isSaving = false;
  bool _isUploadingImage = false;
  bool _isOnline = true;
  String? _avatarUrl;

  List<Map<String, dynamic>> _categories = [];
  List<Map<String, dynamic>> _skills = [];
  int? _selectedCategoryId;
  final Set<int> _selectedSkillIds = {};
  List<Map<String, dynamic>> _portfolioImages = [];
  String? _division;
  String? _district;
  String? _upazila;
  double? _lat;
  double? _lng;
  bool _isDetectingGps = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadProfile());
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _titleCtrl.dispose();
    _addressCtrl.dispose();
    _cityCtrl.dispose();
    _areaCtrl.dispose();
    _bioCtrl.dispose();
    _expCtrl.dispose();
    _rateCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadProfile() async {
    final auth = context.read<AuthProvider>();
    final user = auth.currentUser;
    if (user == null) {
      if (mounted) setState(() => _isLoading = false);
      return;
    }

    try {
      if (user.role == 'karigor') {
        final results = await Future.wait([
          ApiService.getKarigorProfile(),
          ApiService.getCategories(),
          ApiService.getSkills(),
        ]);
        final data = results[0] as Map<String, dynamic>;
        final cats = results[1] as List<Map<String, dynamic>>;
        final skills = results[2] as List<Map<String, dynamic>>;

        if (!mounted) return;
        _nameCtrl.text = data['name']?.toString() ?? user.name;
        _phoneCtrl.text = data['phone']?.toString() ?? user.phone ?? '';
        _titleCtrl.text = data['professional_title']?.toString() ?? '';
        _addressCtrl.text = data['address_line']?.toString() ?? '';
        _division = BangladeshLocations.findDivision(data['division']?.toString())?.nameEn ??
            BangladeshLocations.divisionForDistrict(data['district']?.toString());
        _district = BangladeshLocations.findDistrict(
              data['district']?.toString(),
              divisionName: _division,
            )?.nameEn ??
            BangladeshLocations.findDistrict(data['city']?.toString())?.nameEn;
        _upazila = data['upazila']?.toString();
        _cityCtrl.text = data['city']?.toString() ?? '';
        _areaCtrl.text = data['area']?.toString() ?? '';
        _lat = data['latitude'] != null ? double.tryParse('${data['latitude']}') : null;
        _lng = data['longitude'] != null ? double.tryParse('${data['longitude']}') : null;
        _bioCtrl.text = data['bio']?.toString() ?? '';
        _expCtrl.text = '${data['experience_years'] ?? 0}';
        _rateCtrl.text = '${data['hourly_rate'] ?? 0}';
        _isOnline = data['is_online'] == true;
        _avatarUrl = data['avatar_url']?.toString() ?? user.primaryAvatarUrl;
        _categories = cats;
        _skills = skills;
        _selectedCategoryId = data['primary_category'] is int
            ? data['primary_category'] as int
            : int.tryParse('${data['primary_category']}');
        _selectedSkillIds.clear();
        if (data['skills_detail'] is List) {
          for (final item in data['skills_detail'] as List) {
            if (item is Map && item['skill'] != null) {
              final sid = int.tryParse('${item['skill']}');
              if (sid != null) _selectedSkillIds.add(sid);
            }
          }
        }
        _portfolioImages = (data['portfolio_images'] is List)
            ? List<Map<String, dynamic>>.from(
                (data['portfolio_images'] as List).whereType<Map<String, dynamic>>())
            : [];
      } else {
        final data = await ApiService.getSeekerProfile();
        if (!mounted) return;
        _nameCtrl.text = data['name']?.toString() ?? user.name;
        _phoneCtrl.text = data['phone']?.toString() ?? user.phone ?? '';
        _addressCtrl.text = data['address_line']?.toString() ?? '';
        _division = BangladeshLocations.findDivision(data['division']?.toString())?.nameEn ??
            BangladeshLocations.divisionForDistrict(data['district']?.toString());
        _district = BangladeshLocations.findDistrict(
              data['district']?.toString(),
              divisionName: _division,
            )?.nameEn ??
            BangladeshLocations.findDistrict(data['city']?.toString())?.nameEn;
        _upazila = data['upazila']?.toString();
        _cityCtrl.text = data['city']?.toString() ?? '';
        _areaCtrl.text = data['area']?.toString() ?? '';
        _lat = data['latitude'] != null ? double.tryParse('${data['latitude']}') : null;
        _lng = data['longitude'] != null ? double.tryParse('${data['longitude']}') : null;
        _bioCtrl.text = data['bio']?.toString() ?? '';
        _avatarUrl = data['avatar_url']?.toString() ?? user.primaryAvatarUrl;
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(e.toString().replaceAll('Exception: ', '')),
            backgroundColor: AppColors.danger,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _pickAndUploadAvatar() async {
    final user = context.read<AuthProvider>().currentUser;
    if (user == null) return;
    final profileType = user.role == 'karigor' ? 'karigor' : 'seeker';

    await ProfileImagePickerSheet.show(
      context,
      hasExistingImage: _avatarUrl != null && _avatarUrl!.isNotEmpty,
      onPicked: (file) async {
        final auth = context.read<AuthProvider>();
        setState(() => _isUploadingImage = true);
        try {
          final res = await ApiService.uploadProfileImage(
            filePath: file.path,
            profileType: profileType,
            isPrimary: true,
          );
          await auth.refreshUser();
          if (!mounted) return;
          setState(() {
            _avatarUrl = res['image_url']?.toString();
            _isUploadingImage = false;
          });
        } catch (e) {
          if (!mounted) return;
          setState(() => _isUploadingImage = false);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(e.toString().replaceAll('Exception: ', '')),
              backgroundColor: AppColors.danger,
            ),
          );
        }
      },
      onRemove: () async {
        final auth = context.read<AuthProvider>();
        setState(() => _isUploadingImage = true);
        try {
          await ApiService.removePrimaryProfileImage(profileType: profileType);
          await auth.refreshUser();
          if (!mounted) return;
          setState(() {
            _avatarUrl = null;
            _isUploadingImage = false;
          });
        } catch (e) {
          if (!mounted) return;
          setState(() => _isUploadingImage = false);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(e.toString().replaceAll('Exception: ', '')),
              backgroundColor: AppColors.danger,
            ),
          );
        }
      },
    );
  }

  Future<void> _addPortfolioImage() async {
    await ProfileImagePickerSheet.show(
      context,
      hasExistingImage: false,
      onPicked: (XFile file) async {
        setState(() => _isUploadingImage = true);
        try {
          await ApiService.uploadProfileImage(
            filePath: file.path,
            profileType: 'karigor_portfolio',
            isPrimary: false,
          );
          await _loadProfile();
        } catch (e) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(e.toString().replaceAll('Exception: ', '')),
                backgroundColor: AppColors.danger,
              ),
            );
          }
        } finally {
          if (mounted) setState(() => _isUploadingImage = false);
        }
      },
    );
  }

  Future<void> _updateGpsLocation() async {
    final auth = context.read<AuthProvider>();
    final lang = context.read<LanguageProvider>();
    final user = auth.currentUser;
    if (user == null) return;
    setState(() => _isDetectingGps = true);
    try {
      final candidate = await LocationHelper.autoDetectCandidate(lang);
      if (!mounted) return;
      setState(() => _isDetectingGps = false);

      final decision = await LocationHelper.showConfirmLocationDialog(context, lang, candidate);
      if (!mounted) return;

      if (decision == DetectedLocationDecision.confirm) {
        await ApiService.updateUserLocation(
          division: candidate.division,
          district: candidate.district,
          upazila: candidate.upazila,
          city: candidate.district,
          area: candidate.area,
          address: candidate.address,
          latitude: candidate.latitude,
          longitude: candidate.longitude,
          roleContext: user.role,
          locationSource: 'gps',
        );
        await auth.refreshUser();
        if (!mounted) return;
        setState(() {
          if (candidate.division.isNotEmpty) _division = candidate.division;
          if (candidate.district.isNotEmpty) {
            _district = candidate.district;
            _cityCtrl.text = candidate.district;
          }
          if (candidate.upazila.isNotEmpty) _upazila = candidate.upazila;
          if (candidate.area.isNotEmpty) _areaCtrl.text = candidate.area;
          if (candidate.address.isNotEmpty) _addressCtrl.text = candidate.address;
          _lat = candidate.latitude;
          _lng = candidate.longitude;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(lang.t('location_saved_msg')),
            backgroundColor: AppColors.success,
          ),
        );
      } else if (decision == DetectedLocationDecision.editManually) {
        setState(() {
          if (candidate.division.isNotEmpty) _division = candidate.division;
          if (candidate.district.isNotEmpty) {
            _district = candidate.district;
            _cityCtrl.text = candidate.district;
          }
          if (candidate.upazila.isNotEmpty) _upazila = candidate.upazila;
          if (candidate.area.isNotEmpty) _areaCtrl.text = candidate.area;
          if (candidate.address.isNotEmpty) _addressCtrl.text = candidate.address;
          _lat = candidate.latitude;
          _lng = candidate.longitude;
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _isDetectingGps = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.toString().replaceAll('Exception: ', '')),
          backgroundColor: AppColors.danger,
        ),
      );
    }
  }

  Future<void> _save() async {
    final auth = context.read<AuthProvider>();
    final lang = context.read<LanguageProvider>();
    final user = auth.currentUser;
    if (user == null) return;

    setState(() => _isSaving = true);
    try {
      if (user.role == 'karigor') {
        await ApiService.updateKarigorProfile({
          'name': _nameCtrl.text.trim(),
          'phone': _phoneCtrl.text.trim(),
          'professional_title': _titleCtrl.text.trim(),
          if (_selectedCategoryId != null) 'primary_category': _selectedCategoryId,
          'bio': _bioCtrl.text.trim(),
          'address_line': _addressCtrl.text.trim(),
          'division': _division ?? '',
          'district': _district ?? '',
          'upazila': _upazila ?? '',
          'city': _cityCtrl.text.trim().isNotEmpty ? _cityCtrl.text.trim() : (_district ?? ''),
          'area': _areaCtrl.text.trim(),
          'experience_years': int.tryParse(_expCtrl.text.trim()) ?? 0,
          'hourly_rate': double.tryParse(_rateCtrl.text.trim()) ?? 0.0,
          'is_online': _isOnline,
          'skill_ids': _selectedSkillIds.toList(),
          'is_profile_complete': true,
        });
      } else {
        await ApiService.updateSeekerProfile({
          'name': _nameCtrl.text.trim(),
          'phone': _phoneCtrl.text.trim(),
          'bio': _bioCtrl.text.trim(),
          'address_line': _addressCtrl.text.trim(),
          'division': _division ?? '',
          'district': _district ?? '',
          'upazila': _upazila ?? '',
          'city': _cityCtrl.text.trim().isNotEmpty ? _cityCtrl.text.trim() : (_district ?? ''),
          'area': _areaCtrl.text.trim(),
          'is_profile_complete': true,
        });
      }

      if ((_division ?? '').isNotEmpty || (_district ?? '').isNotEmpty || (_lat != null && _lng != null)) {
        await ApiService.updateUserLocation(
          division: _division ?? '',
          district: _district ?? '',
          upazila: _upazila ?? '',
          city: _cityCtrl.text.trim().isNotEmpty ? _cityCtrl.text.trim() : (_district ?? ''),
          area: _areaCtrl.text.trim(),
          address: _addressCtrl.text.trim(),
          latitude: _lat,
          longitude: _lng,
          roleContext: user.role,
          locationSource: _lat != null ? 'gps' : 'manual',
        );
      }

      await auth.refreshUser();
      if (!mounted) return;
      setState(() => _isSaving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(lang.t('profile_updated_msg')),
          backgroundColor: AppColors.success,
        ),
      );
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.toString().replaceAll('Exception: ', '')),
          backgroundColor: AppColors.danger,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LanguageProvider>();
    final user = context.watch<AuthProvider>().currentUser;
    final isKarigor = user?.role == 'karigor';
    final theme = Theme.of(context);
    final inputTheme = theme.inputDecorationTheme;
    final roleColor = theme.colorScheme.primary;
    final roleSoftColor = theme.colorScheme.primaryContainer;

    return Theme(
      data: theme.copyWith(
        textTheme: theme.textTheme.copyWith(
          bodyLarge: theme.textTheme.bodyLarge?.copyWith(fontSize: 17),
          bodyMedium: theme.textTheme.bodyMedium?.copyWith(fontSize: 15),
        ),
        inputDecorationTheme: inputTheme.copyWith(
          labelStyle: inputTheme.labelStyle?.copyWith(fontSize: 15),
          floatingLabelStyle:
              (inputTheme.floatingLabelStyle ?? inputTheme.labelStyle)
                  ?.copyWith(fontSize: 14.5),
          hintStyle: inputTheme.hintStyle?.copyWith(fontSize: 15),
        ),
      ),
      child: Scaffold(
        backgroundColor: AppColors.clayBg,
        appBar: AppBar(
          backgroundColor: isKarigor ? AppColors.terracotta : AppColors.panel,
          foregroundColor: isKarigor ? Colors.white : AppColors.ink,
          title: Text(
            lang.t('edit_profile_title'),
            style: TextStyle(color: isKarigor ? Colors.white : null),
          ),
          actions: [
            TextButton(
              onPressed: (_isSaving || _isLoading) ? null : _save,
              child: Text(
                lang.t('save'),
                style: TextStyle(
                  color: isKarigor ? Colors.white : roleColor,
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
        body: _isLoading
            ? const AppLoadingState()
            : SingleChildScrollView(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: ResponsiveContentFrame(
                maxWidth: 720,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Stack(
                        children: [
                          ProfileAvatar(
                            imageUrl: _avatarUrl,
                            name: _nameCtrl.text.isNotEmpty ? _nameCtrl.text : (user?.name ?? 'K'),
                            size: 92,
                            borderRadius: 46,
                          ),
                          Positioned(
                            right: 0,
                            bottom: 0,
                            child: InkWell(
                              onTap: _isUploadingImage ? null : _pickAndUploadAvatar,
                              borderRadius: BorderRadius.circular(20),
                              child: Container(
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(
                                  color: roleColor,
                                  shape: BoxShape.circle,
                                ),
                                child: _isUploadingImage
                                    ? const SizedBox(
                                        width: 16,
                                        height: 16,
                                        child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                                      )
                                    : const Icon(Icons.camera_alt_rounded, color: Colors.white, size: 16),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    AppSurfaceCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          AppSectionHeader(
                            icon: Icons.person_outline_rounded,
                            title: lang.t('basic_info_section'),
                          ),
                          const SizedBox(height: AppSpacing.md),
                          TextField(
                            controller: _nameCtrl,
                            decoration: InputDecoration(labelText: lang.t('full_name_label')),
                          ),
                          const SizedBox(height: AppSpacing.md),
                          TextField(
                            controller: _phoneCtrl,
                            keyboardType: TextInputType.phone,
                            decoration: InputDecoration(labelText: lang.t('phone_label')),
                          ),
                          const SizedBox(height: AppSpacing.md),
                          TextField(
                            controller: _bioCtrl,
                            maxLines: 3,
                            decoration: InputDecoration(labelText: lang.t('bio_label')),
                          ),
                        ],
                      ),
                    ),
                    if (isKarigor) ...[
                      const SizedBox(height: AppSpacing.md),
                      AppSurfaceCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            AppSectionHeader(
                              icon: Icons.work_outline_rounded,
                              title: lang.t('professional_details_section'),
                            ),
                            const SizedBox(height: AppSpacing.md),
                            TextField(
                              controller: _titleCtrl,
                              decoration: InputDecoration(labelText: lang.t('professional_title_label')),
                            ),
                            const SizedBox(height: AppSpacing.md),
                            DropdownButtonFormField<int>(
                              initialValue: _categories.any((c) => c['id'] == _selectedCategoryId)
                                  ? _selectedCategoryId
                                  : null,
                              isExpanded: true,
                              decoration: InputDecoration(labelText: lang.t('select_profession')),
                              items: _categories
                                  .map((c) => DropdownMenuItem<int>(
                                        value: c['id'] as int,
                                        child: Text(
                                          lang.isBengali
                                              ? '${c['name_bn']}'
                                              : '${c['name_en']}',
                                        ),
                                      ))
                                  .toList(),
                              onChanged: (val) => setState(() => _selectedCategoryId = val),
                            ),
                            const SizedBox(height: AppSpacing.md),
                            Row(
                              children: [
                                Expanded(
                                  child: TextField(
                                    controller: _expCtrl,
                                    keyboardType: TextInputType.number,
                                    decoration: InputDecoration(labelText: lang.t('experience_years_label')),
                                  ),
                                ),
                                const SizedBox(width: AppSpacing.md),
                                Expanded(
                                  child: TextField(
                                    controller: _rateCtrl,
                                    keyboardType: TextInputType.number,
                                    decoration: InputDecoration(labelText: lang.t('hourly_rate_label')),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: AppSpacing.sm),
                            SwitchListTile(
                              contentPadding: EdgeInsets.zero,
                              title: Text(lang.t('toggle_online')),
                              value: _isOnline,
                              activeThumbColor: AppColors.success,
                              onChanged: (v) => setState(() => _isOnline = v),
                            ),
                            const SizedBox(height: AppSpacing.sm),
                            Text(
                              lang.t('skills_label'),
                              style: AppTextStyles.label,
                            ),
                            const SizedBox(height: AppSpacing.sm),
                            Wrap(
                              spacing: AppSpacing.sm,
                              runSpacing: AppSpacing.xs,
                              children: _skills.map((s) {
                                final id = s['id'] as int;
                                final selected = _selectedSkillIds.contains(id);
                                return FilterChip(
                                  label: Text(lang.isBengali ? '${s['name_bn']}' : '${s['name_en']}'),
                                  selected: selected,
                                  selectedColor: roleSoftColor,
                                  onSelected: (val) {
                                    setState(() {
                                      if (val) {
                                        _selectedSkillIds.add(id);
                                      } else {
                                        _selectedSkillIds.remove(id);
                                      }
                                    });
                                  },
                                );
                              }).toList(),
                            ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: AppSpacing.md),
                    AppSurfaceCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          AppSectionHeader(
                            icon: Icons.location_on_outlined,
                            title: lang.t('location_section_label'),
                          ),
                          const SizedBox(height: AppSpacing.md),
                          BangladeshLocationSelector(
                            division: _division,
                            district: _district,
                            upazila: _upazila,
                            areaController: _areaCtrl,
                            addressController: _addressCtrl,
                            onDivisionChanged: (v) => setState(() => _division = v),
                            onDistrictChanged: (v) => setState(() {
                              _district = v;
                              if (v != null && v.isNotEmpty) _cityCtrl.text = v;
                            }),
                            onUpazilaChanged: (v) => setState(() => _upazila = v),
                          ),
                          const SizedBox(height: AppSpacing.md),
                          Row(
                            children: [
                              Expanded(
                                child: OutlinedButton.icon(
                                  onPressed: _isDetectingGps ? null : _updateGpsLocation,
                                  icon: _isDetectingGps
                                      ? const SizedBox(
                                          width: 16,
                                          height: 16,
                                          child: CircularProgressIndicator(strokeWidth: 2),
                                        )
                                      : const Icon(Icons.my_location_rounded, size: 18),
                                  label: Text(
                                    lang.t('auto_detect_btn'),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ),
                              const SizedBox(width: AppSpacing.sm),
                              Expanded(
                                child: OutlinedButton.icon(
                                  onPressed: () async {
                                    await Navigator.pushNamed(context, '/location-settings');
                                    await _loadProfile();
                                  },
                                  icon: const Icon(Icons.tune_rounded, size: 18),
                                  label: Text(
                                    lang.t('location_settings_title'),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    if (isKarigor) ...[
                      const SizedBox(height: AppSpacing.md),
                      AppSurfaceCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            AppSectionHeader(
                              icon: Icons.photo_library_outlined,
                              title: lang.t('portfolio_images_label'),
                              actionLabel: lang.t('add_portfolio_btn'),
                              onAction: _isUploadingImage ? null : _addPortfolioImage,
                            ),
                            if (_portfolioImages.isNotEmpty) ...[
                              const SizedBox(height: AppSpacing.md),
                              SizedBox(
                                height: 96,
                                child: ListView.separated(
                                  scrollDirection: Axis.horizontal,
                                  itemCount: _portfolioImages.length,
                                  separatorBuilder: (_, __) => const SizedBox(width: AppSpacing.sm),
                                  itemBuilder: (_, i) {
                                    final item = _portfolioImages[i];
                                    final imgUrl = item['image_url']?.toString() ?? '';
                                    final imgId = item['id'] as int;
                                    return Stack(
                                      children: [
                                        ClipRRect(
                                          borderRadius: BorderRadius.circular(AppRadius.md),
                                          child: CachedNetworkImage(
                                            imageUrl: imgUrl,
                                            width: 96,
                                            height: 96,
                                            fit: BoxFit.cover,
                                          ),
                                        ),
                                        Positioned(
                                          top: 4,
                                          right: 4,
                                          child: InkWell(
                                            onTap: () async {
                                              await ApiService.deleteProfileImage(imgId);
                                              await _loadProfile();
                                            },
                                            child: Container(
                                              padding: const EdgeInsets.all(4),
                                              decoration: const BoxDecoration(
                                                color: Colors.black54,
                                                shape: BoxShape.circle,
                                              ),
                                              child: const Icon(Icons.close, color: Colors.white, size: 14),
                                            ),
                                          ),
                                        ),
                                      ],
                                    );
                                  },
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: AppSpacing.xl),
                    ElevatedButton(
                      onPressed: _isSaving ? null : _save,
                      child: _isSaving
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                            )
                          : Text(lang.t('save')),
                    ),
                  ],
                ),
              ),
              ),
      ),
    );
  }
}
