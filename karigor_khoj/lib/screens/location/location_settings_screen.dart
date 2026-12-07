import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:provider/provider.dart';
import '../../data/bangladesh_locations.dart';
import '../../models/location_model.dart';
import '../../services/api_service.dart';
import '../../services/auth_provider.dart';
import '../../services/language_provider.dart';
import '../../services/location_helper.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_components.dart';
import '../../widgets/bangladesh_location_selector.dart';

class LocationSettingsScreen extends StatefulWidget {
  const LocationSettingsScreen({super.key});

  @override
  State<LocationSettingsScreen> createState() => _LocationSettingsScreenState();
}

class _LocationSettingsScreenState extends State<LocationSettingsScreen> {
  final _areaCtrl = TextEditingController();
  final _addressCtrl = TextEditingController();

  UserLocationModel? _savedLocation;
  String? _division;
  String? _district;
  String? _upazila;
  double? _lat;
  double? _lng;
  String _source = 'manual';

  bool _isLoading = true;
  bool _isDetecting = false;
  bool _isSaving = false;
  String? _detectError;
  LocationFailureType? _failureType;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadSavedLocation());
  }

  @override
  void dispose() {
    _areaCtrl.dispose();
    _addressCtrl.dispose();
    super.dispose();
  }

  void _populateFromModel(UserLocationModel? loc) {
    if (loc == null) return;
    _division = BangladeshLocations.findDivision(loc.division)?.nameEn ??
        BangladeshLocations.divisionForDistrict(loc.district);
    _district = BangladeshLocations.findDistrict(loc.district, divisionName: _division)?.nameEn;
    final ups = BangladeshLocations.upazilasForDistrict(_district, divisionName: _division);
    _upazila = ups.contains(loc.upazila) ? loc.upazila : null;
    _areaCtrl.text = loc.area;
    _addressCtrl.text = loc.address;
    _lat = loc.latitude;
    _lng = loc.longitude;
    _source = loc.locationSource;
  }

  Future<void> _loadSavedLocation() async {
    final fallback = context.read<AuthProvider>().currentUser?.currentLocation;
    setState(() => _isLoading = true);
    try {
      final current = await ApiService.getCurrentLocation();
      UserLocationModel? model;
      if (current != null) {
        model = UserLocationModel.fromJson(current);
      } else if (fallback != null) {
        model = UserLocationModel.fromJson(fallback);
      }
      if (!mounted) return;
      setState(() {
        _savedLocation = model;
        _populateFromModel(model);
        _isLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _savedLocation = fallback != null ? UserLocationModel.fromJson(fallback) : null;
        _populateFromModel(_savedLocation);
        _isLoading = false;
      });
    }
  }

  Future<void> _handleAutoDetect() async {
    final lang = context.read<LanguageProvider>();
    setState(() {
      _isDetecting = true;
      _detectError = null;
      _failureType = null;
    });

    try {
      final candidate = await LocationHelper.autoDetectCandidate(lang);
      if (!mounted) return;
      setState(() => _isDetecting = false);

      final decision = await LocationHelper.showConfirmLocationDialog(context, lang, candidate);
      if (!mounted) return;

      if (decision == DetectedLocationDecision.confirm) {
        await _persistLocation(
          division: candidate.division,
          district: candidate.district,
          upazila: candidate.upazila,
          area: candidate.area,
          address: candidate.address,
          latitude: candidate.latitude,
          longitude: candidate.longitude,
          source: 'gps',
        );
      } else if (decision == DetectedLocationDecision.editManually) {
        setState(() {
          _populateFromModel(candidate);
        });
      }
    } on LocationDetectException catch (e) {
      if (!mounted) return;
      setState(() {
        _isDetecting = false;
        _detectError = e.message;
        _failureType = e.type;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isDetecting = false;
        _detectError = e.toString().replaceAll('Exception: ', '');
        _failureType = LocationFailureType.unavailable;
      });
    }
  }

  Future<void> _saveManualLocation() async {
    final lang = context.read<LanguageProvider>();
    if (_division == null || _division!.isEmpty || _district == null || _district!.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(lang.t('location_select_division_district_err')),
          backgroundColor: AppColors.danger,
        ),
      );
      return;
    }

    await _persistLocation(
      division: _division!,
      district: _district!,
      upazila: _upazila ?? '',
      area: _areaCtrl.text.trim(),
      address: _addressCtrl.text.trim(),
      latitude: _lat,
      longitude: _lng,
      source: _source,
    );
  }

  Future<void> _persistLocation({
    required String division,
    required String district,
    required String upazila,
    required String area,
    required String address,
    double? latitude,
    double? longitude,
    required String source,
  }) async {
    final auth = context.read<AuthProvider>();
    final lang = context.read<LanguageProvider>();
    final user = auth.currentUser;
    if (user == null) return;

    setState(() => _isSaving = true);
    try {
      final res = await ApiService.updateUserLocation(
        division: division,
        district: district,
        upazila: upazila,
        city: district,
        area: area,
        address: address,
        latitude: latitude,
        longitude: longitude,
        roleContext: user.role,
        locationSource: source,
        isGpsEnabled: latitude != null && longitude != null,
      );
      await auth.refreshUser();
      if (!mounted) return;
      setState(() {
        _savedLocation = UserLocationModel.fromJson(res);
        _populateFromModel(_savedLocation);
        _isSaving = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(lang.t('location_saved_msg')),
          backgroundColor: AppColors.success,
        ),
      );
      Navigator.pop(context, _savedLocation);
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

  Future<void> _clearGps() async {
    final lang = context.read<LanguageProvider>();
    final auth = context.read<AuthProvider>();
    setState(() => _isSaving = true);
    try {
      final res = await ApiService.clearGpsCoordinates();
      await auth.refreshUser();
      if (!mounted) return;
      final locJson = res['location'] as Map<String, dynamic>?;
      setState(() {
        _lat = null;
        _lng = null;
        _source = 'manual';
        if (locJson != null) {
          _savedLocation = UserLocationModel.fromJson(locJson);
        }
        _isSaving = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(lang.t('gps_cleared_msg')),
          backgroundColor: AppColors.success,
        ),
      );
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
    final roleColor = Theme.of(context).colorScheme.primary;
    final roleSoftColor = Theme.of(context).colorScheme.primaryContainer;

    return Scaffold(
      backgroundColor: AppColors.clayBg,
      appBar: AppBar(
        backgroundColor: AppColors.panel,
        foregroundColor: AppColors.ink,
        title: Text(lang.t('location_settings_title')),
        elevation: 0,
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
                    // Current Saved Location Summary Card
                    AppSurfaceCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(Icons.location_on_rounded, color: roleColor),
                              const SizedBox(width: AppSpacing.sm),
                              Expanded(
                                child: Text(
                                  lang.t('saved_location_label'),
                                  style: AppTextStyles.h3,
                                ),
                              ),
                              AppStatusBadge(
                                label: _savedLocation?.hasCoordinates == true
                                    ? lang.t('gps_saved_badge')
                                    : lang.t('manual_location_badge'),
                                color: _savedLocation?.hasCoordinates == true ? AppColors.success : roleColor,
                                backgroundColor: _savedLocation?.hasCoordinates == true
                                    ? AppColors.successSoft
                                    : AppColors.infoSoft,
                              ),
                            ],
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          Text(
                            (_savedLocation != null && _savedLocation!.fullDisplay.isNotEmpty)
                                ? _savedLocation!.fullDisplay
                                : lang.t('no_saved_location'),
                            style: AppTextStyles.bodyMuted,
                          ),
                          if (_savedLocation?.hasCoordinates == true) ...[
                            const SizedBox(height: AppSpacing.sm),
                            TextButton.icon(
                              onPressed: _isSaving ? null : _clearGps,
                              icon: const Icon(Icons.location_off_outlined, size: 17, color: AppColors.danger),
                              label: Text(
                                lang.t('clear_gps_btn'),
                                style: const TextStyle(color: AppColors.danger, fontSize: 12.5),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),

                    const SizedBox(height: AppSpacing.md),

                    // Auto Detect Section
                    AppSurfaceCard(
                      backgroundColor: roleSoftColor,
                      borderColor: roleColor.withValues(alpha: 0.25),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          AppSectionHeader(
                            icon: Icons.my_location_rounded,
                            title: lang.t('auto_detect_section_title'),
                          ),
                          const SizedBox(height: AppSpacing.xs),
                          Text(
                            lang.t('auto_detect_privacy_note'),
                            style: AppTextStyles.caption,
                          ),
                          const SizedBox(height: AppSpacing.md),
                          ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(backgroundColor: roleColor),
                            onPressed: _isDetecting || _isSaving ? null : _handleAutoDetect,
                            icon: _isDetecting
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                                  )
                                : const Icon(Icons.my_location_rounded),
                            label: Text(
                              _isDetecting ? lang.t('detecting_location') : lang.t('auto_detect_btn'),
                            ),
                          ),
                          if (_detectError != null) ...[
                            const SizedBox(height: AppSpacing.sm),
                            Container(
                              padding: const EdgeInsets.all(AppSpacing.sm),
                              decoration: BoxDecoration(
                                color: AppColors.dangerSoft,
                                borderRadius: BorderRadius.circular(AppRadius.sm),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    _detectError!,
                                    style: const TextStyle(fontSize: 12.5, color: AppColors.danger),
                                  ),
                                  if (_failureType == LocationFailureType.gpsDisabled)
                                    TextButton(
                                      onPressed: Geolocator.openLocationSettings,
                                      child: Text(lang.t('open_location_settings_btn')),
                                    ),
                                  if (_failureType == LocationFailureType.permissionPermanentlyDenied)
                                    TextButton(
                                      onPressed: Geolocator.openAppSettings,
                                      child: Text(lang.t('open_app_settings_btn')),
                                    ),
                                ],
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),

                    const SizedBox(height: AppSpacing.md),

                    // Manual Location Selection Form
                    AppSurfaceCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          AppSectionHeader(
                            icon: Icons.map_outlined,
                            title: lang.t('manual_location_section_title'),
                          ),
                          const SizedBox(height: AppSpacing.md),
                          BangladeshLocationSelector(
                            division: _division,
                            district: _district,
                            upazila: _upazila,
                            areaController: _areaCtrl,
                            addressController: _addressCtrl,
                            onDivisionChanged: (v) => setState(() {
                              _division = v;
                              _source = 'manual';
                            }),
                            onDistrictChanged: (v) => setState(() {
                              _district = v;
                              _source = 'manual';
                            }),
                            onUpazilaChanged: (v) => setState(() {
                              _upazila = v;
                              _source = 'manual';
                            }),
                          ),
                          const SizedBox(height: AppSpacing.lg),
                          Row(
                            children: [
                              Expanded(
                                child: OutlinedButton(
                                  onPressed: _isSaving
                                      ? null
                                      : () {
                                          // Cancel preserves existing saved location cleanly
                                          Navigator.pop(context, null);
                                        },
                                  child: Text(lang.t('cancel')),
                                ),
                              ),
                              const SizedBox(width: AppSpacing.md),
                              Expanded(
                                flex: 2,
                                child: ElevatedButton(
                                  onPressed: _isSaving ? null : _saveManualLocation,
                                  child: _isSaving
                                      ? const SizedBox(
                                          width: 18,
                                          height: 18,
                                          child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                                        )
                                      : Text(lang.t('save_location_btn')),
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
    );
  }
}
