import 'dart:io';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import '../../data/bangladesh_locations.dart';
import '../../models/service_request_model.dart';
import '../../services/api_service.dart';
import '../../services/auth_provider.dart';
import '../../services/language_provider.dart';
import '../../services/location_helper.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_components.dart';
import '../../widgets/bangladesh_location_selector.dart';

class ServiceRequestFormScreen extends StatefulWidget {
  final ServiceRequestModel? existing;

  const ServiceRequestFormScreen({super.key, this.existing});

  @override
  State<ServiceRequestFormScreen> createState() =>
      _ServiceRequestFormScreenState();
}

class _ServiceRequestFormScreenState extends State<ServiceRequestFormScreen> {
  final _titleCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  final _skillTextCtrl = TextEditingController();
  final _addressCtrl = TextEditingController();
  final _cityCtrl = TextEditingController();
  final _areaCtrl = TextEditingController();
  final _budgetCtrl = TextEditingController();

  List<Map<String, dynamic>> _categories = [];
  List<Map<String, dynamic>> _skills = [];
  int? _categoryId;
  int? _skillId;
  String? _division;
  String? _district;
  String? _upazila;
  double? _lat;
  double? _lng;

  final List<XFile> _pendingImages = [];
  List<ServiceRequestImageModel> _existingImages = [];
  bool _isLoadingMeta = true;
  bool _isSaving = false;
  bool _isDetectingGps = false;
  String? _error;

  bool get _isEdit => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final ex = widget.existing;
    if (ex != null) {
      _titleCtrl.text = ex.title;
      _descCtrl.text = ex.description;
      _skillTextCtrl.text = ex.requiredSkillName;
      _addressCtrl.text = ex.address;
      _division = BangladeshLocations.findDivision(ex.division)?.nameEn ??
          BangladeshLocations.divisionForDistrict(ex.district);
      _district = BangladeshLocations.findDistrict(
            ex.district,
            divisionName: _division,
          )?.nameEn ??
          BangladeshLocations.findDistrict(ex.city)?.nameEn;
      _upazila = ex.upazila.isNotEmpty ? ex.upazila : null;
      _cityCtrl.text = ex.city;
      _areaCtrl.text = ex.area;
      _lat = ex.latitude;
      _lng = ex.longitude;
      if (ex.budgetAmount > 0) {
        _budgetCtrl.text = ex.budgetAmount.toStringAsFixed(0);
      }
      _categoryId = ex.categoryId;
      _skillId = ex.requiredSkillId;
      _existingImages = List.of(ex.images);
    } else {
      final loc = context.read<AuthProvider>().currentUser?.currentLocation;
      if (loc != null) {
        _addressCtrl.text = loc['address']?.toString() ?? '';
        _division =
            BangladeshLocations.findDivision(loc['division']?.toString())
                    ?.nameEn ??
                BangladeshLocations.divisionForDistrict(
                  loc['district']?.toString(),
                );
        _district = BangladeshLocations.findDistrict(
              loc['district']?.toString(),
              divisionName: _division,
            )?.nameEn ??
            BangladeshLocations.findDistrict(loc['city']?.toString())?.nameEn;
        _upazila = loc['upazila']?.toString().isNotEmpty == true
            ? loc['upazila']?.toString()
            : null;
        _cityCtrl.text = loc['city']?.toString() ?? '';
        _areaCtrl.text = loc['area']?.toString() ?? '';
        _lat = double.tryParse('${loc['latitude']}');
        _lng = double.tryParse('${loc['longitude']}');
      }
    }
    _loadMeta();
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _descCtrl.dispose();
    _skillTextCtrl.dispose();
    _addressCtrl.dispose();
    _cityCtrl.dispose();
    _areaCtrl.dispose();
    _budgetCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadMeta() async {
    try {
      final cats = await ApiService.getCategories();
      final skills = await ApiService.getSkills(categoryId: _categoryId);
      if (!mounted) return;
      setState(() {
        _categories = cats;
        _skills = skills;
        _isLoadingMeta = false;
      });
    } catch (_) {
      if (mounted) setState(() => _isLoadingMeta = false);
    }
  }

  Future<void> _onCategoryChanged(int? catId) async {
    setState(() {
      _categoryId = catId;
      _skillId = null;
    });
    final skills = await ApiService.getSkills(categoryId: catId);
    if (mounted) setState(() => _skills = skills);
  }

  Future<void> _detectGps() async {
    final lang = context.read<LanguageProvider>();
    setState(() => _isDetectingGps = true);
    try {
      final candidate = await LocationHelper.autoDetectCandidate(lang);
      if (!mounted) return;
      setState(() => _isDetectingGps = false);

      final decision =
          await LocationHelper.showConfirmLocationDialog(context, lang, candidate);
      if (!mounted || decision == DetectedLocationDecision.cancel) return;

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

  Future<void> _pickImages() async {
    final picker = ImagePicker();
    final picked =
        await picker.pickMultiImage(imageQuality: 85, maxWidth: 1280);
    if (picked.isNotEmpty && mounted) {
      setState(() => _pendingImages.addAll(picked));
    }
  }

  Future<void> _removeExistingImage(ServiceRequestImageModel img) async {
    if (widget.existing == null) return;
    try {
      await ApiService.deleteServiceRequestImage(widget.existing!.id, img.id);
      if (mounted) {
        setState(() => _existingImages.removeWhere((x) => x.id == img.id));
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
    }
  }

  Future<void> _submit() async {
    final lang = context.read<LanguageProvider>();
    final title = _titleCtrl.text.trim();
    final desc = _descCtrl.text.trim();
    final address = _addressCtrl.text.trim();
    final division = _division ?? '';
    final district = _district ?? '';
    final upazila = _upazila ?? '';
    final city =
        _cityCtrl.text.trim().isNotEmpty ? _cityCtrl.text.trim() : district;
    final area = _areaCtrl.text.trim();

    if (title.isEmpty ||
        desc.isEmpty ||
        (address.isEmpty && district.isEmpty && city.isEmpty && area.isEmpty)) {
      setState(() => _error = lang.t('request_validation_required'));
      return;
    }

    double budget = 0.0;
    if (_budgetCtrl.text.trim().isNotEmpty) {
      final parsed = double.tryParse(_budgetCtrl.text.trim());
      if (parsed == null || parsed < 0) {
        setState(() => _error = lang.t('invalid_budget_msg'));
        return;
      }
      budget = parsed;
    }

    setState(() {
      _error = null;
      _isSaving = true;
    });

    try {
      ServiceRequestModel saved;
      if (_isEdit) {
        saved = await ApiService.updateServiceRequest(
          widget.existing!.id,
          title: title,
          description: desc,
          categoryId: _categoryId,
          requiredSkillId: _skillId,
          requiredSkillName: _skillTextCtrl.text,
          address: address,
          division: division,
          district: district,
          upazila: upazila,
          city: city,
          area: area,
          latitude: _lat,
          longitude: _lng,
          budgetAmount: budget,
        );
      } else {
        saved = await ApiService.createServiceRequest(
          title: title,
          description: desc,
          categoryId: _categoryId,
          requiredSkillId: _skillId,
          requiredSkillName: _skillTextCtrl.text,
          address: address,
          division: division,
          district: district,
          upazila: upazila,
          city: city,
          area: area,
          latitude: _lat,
          longitude: _lng,
          budgetAmount: budget,
        );
      }

      for (final file in _pendingImages) {
        await ApiService.uploadServiceRequestImage(saved.id, file.path);
      }

      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isSaving = false;
        _error = e.toString().replaceAll('Exception: ', '');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LanguageProvider>();

    return Scaffold(
      backgroundColor: AppColors.clayBg,
      appBar: AppBar(
        backgroundColor: AppColors.panel,
        foregroundColor: AppColors.ink,
        title: Text(
          _isEdit ? lang.t('edit_request_title') : lang.t('post_request_title'),
        ),
        elevation: 0,
      ),
      body: _isLoadingMeta
          ? const AppLoadingState()
          : SingleChildScrollView(
              padding: const EdgeInsets.all(AppSpacing.xl),
              child: ResponsiveContentFrame(
                maxWidth: 680,
                child: AppSurfaceCard(
                  padding: const EdgeInsets.all(AppSpacing.xl),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      TextField(
                        controller: _titleCtrl,
                        decoration: InputDecoration(
                          labelText: '${lang.t('request_title_label')} *',
                        ),
                      ),
                      const SizedBox(height: AppSpacing.md),
                      DropdownButtonFormField<int>(
                        initialValue: _categories.any((c) => c['id'] == _categoryId)
                            ? _categoryId
                            : null,
                        decoration: InputDecoration(
                          labelText: lang.t('select_profession'),
                        ),
                        items: _categories
                            .map(
                              (c) => DropdownMenuItem<int>(
                                value: c['id'] as int,
                                child: Text(
                                  lang.isBengali
                                      ? '${c['name_bn']}'
                                      : '${c['name_en']}',
                                ),
                              ),
                            )
                            .toList(),
                        onChanged: _onCategoryChanged,
                      ),
                      const SizedBox(height: AppSpacing.md),
                      if (_skills.isNotEmpty) ...[
                        DropdownButtonFormField<int>(
                          initialValue: _skills.any((s) => s['id'] == _skillId)
                              ? _skillId
                              : null,
                          decoration: InputDecoration(
                            labelText: lang.t('required_skill_label'),
                          ),
                          items: _skills
                              .map(
                                (s) => DropdownMenuItem<int>(
                                  value: s['id'] as int,
                                  child: Text(
                                    lang.isBengali
                                        ? '${s['name_bn']}'
                                        : '${s['name_en']}',
                                  ),
                                ),
                              )
                              .toList(),
                          onChanged: (v) => setState(() => _skillId = v),
                        ),
                        const SizedBox(height: AppSpacing.md),
                      ] else ...[
                        TextField(
                          controller: _skillTextCtrl,
                          decoration: InputDecoration(
                            labelText: lang.t('required_skill_label'),
                          ),
                        ),
                        const SizedBox(height: AppSpacing.md),
                      ],
                      TextField(
                        controller: _descCtrl,
                        maxLines: 4,
                        decoration: InputDecoration(
                          labelText: '${lang.t('request_desc_label')} *',
                        ),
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
                      const SizedBox(height: AppSpacing.sm),
                      OutlinedButton.icon(
                        onPressed: _isDetectingGps ? null : _detectGps,
                        icon: _isDetectingGps
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.my_location_rounded),
                        label: Text(
                          _lat != null
                              ? 'GPS: ${_lat!.toStringAsFixed(4)}, ${_lng!.toStringAsFixed(4)}'
                              : lang.t('auto_detect_btn'),
                        ),
                      ),
                      const SizedBox(height: AppSpacing.md),
                      TextField(
                        controller: _budgetCtrl,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(
                          labelText: lang.t('budget_label'),
                          prefixText: '৳ ',
                        ),
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            lang.t('request_images_label'),
                            style: AppTextStyles.h3.copyWith(fontSize: 13.5),
                          ),
                          TextButton.icon(
                            onPressed: _pickImages,
                            icon: const Icon(Icons.add_photo_alternate_outlined),
                            label: Text(lang.t('add_portfolio_btn')),
                          ),
                        ],
                      ),
                      if (_existingImages.isNotEmpty || _pendingImages.isNotEmpty)
                        SizedBox(
                          height: 92,
                          child: ListView(
                            scrollDirection: Axis.horizontal,
                            children: [
                              ..._existingImages.map(
                                (img) => Padding(
                                  padding: const EdgeInsets.only(right: AppSpacing.sm),
                                  child: Stack(
                                    children: [
                                      ClipRRect(
                                        borderRadius:
                                            BorderRadius.circular(AppRadius.md),
                                        child: CachedNetworkImage(
                                          imageUrl: img.imageUrl,
                                          width: 90,
                                          height: 90,
                                          fit: BoxFit.cover,
                                        ),
                                      ),
                                      Positioned(
                                        top: 2,
                                        right: 2,
                                        child: InkWell(
                                          onTap: () => _removeExistingImage(img),
                                          child: const CircleAvatar(
                                            radius: 11,
                                            backgroundColor: Colors.black54,
                                            child: Icon(
                                              Icons.close,
                                              size: 14,
                                              color: Colors.white,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              ..._pendingImages.asMap().entries.map(
                                (entry) => Padding(
                                  padding: const EdgeInsets.only(right: AppSpacing.sm),
                                  child: Stack(
                                    children: [
                                      ClipRRect(
                                        borderRadius:
                                            BorderRadius.circular(AppRadius.md),
                                        child: Image.file(
                                          File(entry.value.path),
                                          width: 90,
                                          height: 90,
                                          fit: BoxFit.cover,
                                        ),
                                      ),
                                      Positioned(
                                        top: 2,
                                        right: 2,
                                        child: InkWell(
                                          onTap: () => setState(
                                            () => _pendingImages.removeAt(entry.key),
                                          ),
                                          child: const CircleAvatar(
                                            radius: 11,
                                            backgroundColor: Colors.black54,
                                            child: Icon(
                                              Icons.close,
                                              size: 14,
                                              color: Colors.white,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      if (_error != null) ...[
                        const SizedBox(height: AppSpacing.md),
                        Container(
                          padding: const EdgeInsets.all(AppSpacing.sm + 2),
                          decoration: BoxDecoration(
                            color: AppColors.dangerSoft,
                            borderRadius: BorderRadius.circular(AppRadius.sm),
                          ),
                          child: Text(
                            _error!,
                            style: const TextStyle(
                              color: AppColors.danger,
                              fontSize: 13,
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: AppSpacing.xl),
                      ElevatedButton(
                        onPressed: _isSaving ? null : _submit,
                        child: _isSaving
                            ? const SizedBox(
                                width: 22,
                                height: 22,
                                child: CircularProgressIndicator(
                                  color: Colors.white,
                                  strokeWidth: 2,
                                ),
                              )
                            : Text(
                                _isEdit
                                    ? lang.t('save_changes_btn')
                                    : lang.t('publish_request_btn'),
                              ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
    );
  }
}
