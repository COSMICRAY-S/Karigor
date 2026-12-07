import 'package:flutter/material.dart';
import 'package:geocoding/geocoding.dart';
import 'package:geolocator/geolocator.dart';
import '../data/bangladesh_locations.dart';
import '../models/location_model.dart';
import '../theme/app_theme.dart';
import 'api_service.dart';
import 'language_provider.dart';

enum LocationFailureType {
  gpsDisabled,
  permissionDenied,
  permissionPermanentlyDenied,
  unavailable,
  reverseGeocodeFailed,
}

class LocationDetectException implements Exception {
  final LocationFailureType type;
  final String message;

  LocationDetectException(this.type, this.message);

  @override
  String toString() => message;
}

enum DetectedLocationDecision {
  confirm,
  editManually,
  cancel,
}

class LocationHelper {
  /// One-shot user-initiated Auto Detect:
  /// checks service + permission, reads single GPS coordinate, and reverse-geocodes
  /// WITHOUT saving silently to backend.
  static Future<UserLocationModel> autoDetectCandidate(
    LanguageProvider lang, {
    Future<bool> Function()? checkServiceEnabled,
    Future<LocationPermission> Function()? checkPermission,
    Future<LocationPermission> Function()? requestPermission,
    Future<Position> Function()? getPosition,
    Future<Map<String, dynamic>> Function(double lat, double lng)? reverseGeocodeBackend,
    Future<List<Placemark>> Function(double lat, double lng)? reverseGeocodeDevice,
  }) async {
    final serviceEnabled = await (checkServiceEnabled ?? Geolocator.isLocationServiceEnabled)();
    if (!serviceEnabled) {
      throw LocationDetectException(
        LocationFailureType.gpsDisabled,
        lang.t('location_gps_disabled_msg'),
      );
    }

    var permission = await (checkPermission ?? Geolocator.checkPermission)();
    if (permission == LocationPermission.denied) {
      permission = await (requestPermission ?? Geolocator.requestPermission)();
    }

    if (permission == LocationPermission.denied) {
      throw LocationDetectException(
        LocationFailureType.permissionDenied,
        lang.t('location_permission_denied_msg'),
      );
    }
    if (permission == LocationPermission.deniedForever) {
      throw LocationDetectException(
        LocationFailureType.permissionPermanentlyDenied,
        lang.t('location_permission_forever_msg'),
      );
    }

    late final Position pos;
    try {
      pos = await (getPosition ??
          () => Geolocator.getCurrentPosition(
                desiredAccuracy: LocationAccuracy.high,
                timeLimit: const Duration(seconds: 12),
              ))();
    } catch (_) {
      throw LocationDetectException(
        LocationFailureType.unavailable,
        lang.t('location_unavailable_msg'),
      );
    }

    String division = '';
    String district = '';
    String upazila = '';
    String city = '';
    String area = '';
    String address = '';

    // 1. Try backend Nominatim + canonical Bangladesh mapping first
    try {
      final res = await (reverseGeocodeBackend ??
          (lat, lng) => ApiService.reverseGeocodeLocation(latitude: lat, longitude: lng))(
        pos.latitude,
        pos.longitude,
      );
      division = res['division']?.toString() ?? '';
      district = res['district']?.toString() ?? '';
      upazila = res['upazila']?.toString() ?? '';
      city = res['city']?.toString() ?? district;
      area = res['area']?.toString() ?? '';
      address = res['address']?.toString() ?? '';
    } catch (_) {
      // 2. Fallback to device geocoding (Android/iOS) if available
      try {
        final marks = await (reverseGeocodeDevice ??
            (lat, lng) => placemarkFromCoordinates(lat, lng))(
          pos.latitude,
          pos.longitude,
        );
        if (marks.isNotEmpty) {
          final m = marks.first;
          final admin = m.administrativeArea ?? '';
          final subAdmin = m.subAdministrativeArea ?? '';
          final locality = m.locality ?? '';
          final subLocality = m.subLocality ?? '';

          final divObj = BangladeshLocations.findDivision(admin);
          final distObj = BangladeshLocations.findDistrict(subAdmin, divisionName: divObj?.nameEn) ??
              BangladeshLocations.findDistrict(locality, divisionName: divObj?.nameEn);
          division = divObj?.nameEn ??
              (distObj != null ? BangladeshLocations.divisionForDistrict(distObj.nameEn) ?? '' : '');
          district = distObj?.nameEn ?? '';
          final possibleUps = BangladeshLocations.upazilasForDistrict(district, divisionName: division);
          for (final candidate in [locality, subLocality]) {
            final match = possibleUps.where((u) => u.toLowerCase() == candidate.trim().toLowerCase());
            if (match.isNotEmpty) {
              upazila = match.first;
              break;
            }
          }
          area = subLocality.isNotEmpty ? subLocality : locality;
          city = district.isNotEmpty ? district : locality;
          address = [m.street, subLocality, locality, subAdmin]
              .where((e) => e != null && e.trim().isNotEmpty)
              .map((e) => e!.trim())
              .toSet()
              .join(', ');
        }
      } catch (_) {
        throw LocationDetectException(
          LocationFailureType.reverseGeocodeFailed,
          lang.t('location_reverse_geocode_failed_msg'),
        );
      }
    }

    if (division.isEmpty && district.isEmpty && address.isEmpty && area.isEmpty) {
      throw LocationDetectException(
        LocationFailureType.reverseGeocodeFailed,
        lang.t('location_reverse_geocode_failed_msg'),
      );
    }

    return UserLocationModel(
      division: division,
      district: district,
      upazila: upazila,
      city: city.isNotEmpty ? city : district,
      area: area,
      address: address,
      latitude: pos.latitude,
      longitude: pos.longitude,
      isGpsEnabled: true,
      locationSource: 'gps',
    );
  }

  static Future<DetectedLocationDecision> showConfirmLocationDialog(
    BuildContext context,
    LanguageProvider lang,
    UserLocationModel detected,
  ) async {
    final res = await showDialog<DetectedLocationDecision>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(lang.t('confirm_detected_location_title')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (detected.division.isNotEmpty)
              _row(lang.t('division_label'), detected.division),
            if (detected.district.isNotEmpty)
              _row(lang.t('district_label'), detected.district),
            if (detected.upazila.isNotEmpty)
              _row(lang.t('upazila_label'), detected.upazila),
            if (detected.area.isNotEmpty) _row(lang.t('area_label'), detected.area),
            if (detected.address.isNotEmpty) _row(lang.t('address_label'), detected.address),
            if (detected.hasCoordinates)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  'GPS: ${detected.latitude!.toStringAsFixed(4)}, ${detected.longitude!.toStringAsFixed(4)}',
                  style: const TextStyle(fontSize: 11.5, color: AppColors.inkSoft),
                ),
              ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, DetectedLocationDecision.cancel),
            child: Text(lang.t('cancel')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, DetectedLocationDecision.editManually),
            child: Text(lang.t('edit_manually_btn')),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.primary,
            ),
            onPressed: () => Navigator.pop(ctx, DetectedLocationDecision.confirm),
            child: Text(lang.t('confirm_save_location_btn')),
          ),
        ],
      ),
    );
    return res ?? DetectedLocationDecision.cancel;
  }

  static Widget _row(String label, String val) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: RichText(
        text: TextSpan(
          style: const TextStyle(color: AppColors.ink, fontSize: 13.5),
          children: [
            TextSpan(text: '$label: ', style: const TextStyle(fontWeight: FontWeight.bold)),
            TextSpan(text: val),
          ],
        ),
      ),
    );
  }
}
