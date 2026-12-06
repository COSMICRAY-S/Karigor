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

    return Scaffold(
      backgroundColor: AppColors.clayBg,
      appBar: AppBar(
        backgroundColor: AppColors.panel,
        foregroundColor: AppColors.ink,
        title: Text(lang.t('location_settings_title')),
        elevation: 0,
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: AppColors.terracotta))
          : SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Current Saved Location Summary Card
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppColors.panel,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: AppColors.line),
                      boxShadow: AppTheme.softShadow,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(Icons.location_on, color: AppColors.terracotta),
                            const SizedBox(width: 8),
                            Text(
                              lang.t('saved_location_label'),
                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                            ),
                            const Spacer(),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: (_savedLocation?.hasCoordinates == true
                                        ? AppColors.success
                                        : AppColors.slate)
                                    .withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(
                                _savedLocation?.hasCoordinates == true
                                    ? lang.t('gps_saved_badge')
                                    : lang.t('manual_location_badge'),
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: _savedLocation?.hasCoordinates == true
                                      ? AppColors.success
                                      : AppColors.slate,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          (_savedLocation != null && _savedLocation!.fullDisplay.isNotEmpty)
                              ? _savedLocation!.fullDisplay
                              : lang.t('no_saved_location'),
                          style: const TextStyle(fontSize: 13.5, color: AppColors.inkSoft),
                        ),
                        if (_savedLocation?.hasCoordinates == true) ...[
                          const SizedBox(height: 8),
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

                  const SizedBox(height: 16),

                  // Auto Detect Section
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppColors.sageBg,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: AppColors.slateLight.withValues(alpha: 0.3)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          lang.t('auto_detect_section_title'),
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14.5),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          lang.t('auto_detect_privacy_note'),
                          style: const TextStyle(fontSize: 12, color: AppColors.inkSoft),
                        ),
                        const SizedBox(height: 12),
                        ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(backgroundColor: AppColors.slate),
                          onPressed: _isDetecting || _isSaving ? null : _handleAutoDetect,
                          icon: _isDetecting
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                                )
                              : const Icon(Icons.my_location),
                          label: Text(
                            _isDetecting ? lang.t('detecting_location') : lang.t('auto_detect_btn'),
                          ),
                        ),
                        if (_detectError != null) ...[
                          const SizedBox(height: 10),
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: AppColors.danger.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(10),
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

                  const SizedBox(height: 20),

                  // Manual Location Selection Form
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppColors.panel,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: AppColors.line),
                      boxShadow: AppTheme.softShadow,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          lang.t('manual_location_section_title'),
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                        ),
                        const SizedBox(height: 14),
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
                        const SizedBox(height: 18),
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
                            const SizedBox(width: 12),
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
    );
  }
}
