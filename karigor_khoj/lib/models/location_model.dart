class UserLocationModel {
  final int? id;
  final String division;
  final String district;
  final String upazila;
  final String city;
  final String area;
  final String address;
  final double? latitude;
  final double? longitude;
  final bool isGpsEnabled;
  final String locationSource;

  const UserLocationModel({
    this.id,
    this.division = '',
    this.district = '',
    this.upazila = '',
    this.city = '',
    this.area = '',
    this.address = '',
    this.latitude,
    this.longitude,
    this.isGpsEnabled = false,
    this.locationSource = 'manual',
  });

  factory UserLocationModel.fromJson(Map<String, dynamic> json) {
    return UserLocationModel(
      id: json['id'] is int ? json['id'] : int.tryParse('${json['id']}'),
      division: json['division']?.toString() ?? '',
      district: json['district']?.toString() ?? '',
      upazila: json['upazila']?.toString() ?? '',
      city: json['city']?.toString() ?? '',
      area: json['area']?.toString() ?? '',
      address: json['address']?.toString() ?? '',
      latitude: json['latitude'] != null ? double.tryParse('${json['latitude']}') : null,
      longitude: json['longitude'] != null ? double.tryParse('${json['longitude']}') : null,
      isGpsEnabled: json['is_gps_enabled'] == true ||
          (json['latitude'] != null && json['longitude'] != null),
      locationSource: json['location_source']?.toString() ?? 'manual',
    );
  }

  bool get hasCoordinates => latitude != null && longitude != null;

  bool get isEmpty =>
      division.trim().isEmpty &&
      district.trim().isEmpty &&
      upazila.trim().isEmpty &&
      city.trim().isEmpty &&
      area.trim().isEmpty &&
      address.trim().isEmpty &&
      !hasCoordinates;

  String get shortDisplay {
    final parts = <String>[
      if (area.trim().isNotEmpty) area.trim(),
      if (upazila.trim().isNotEmpty) upazila.trim(),
      if (district.trim().isNotEmpty)
        district.trim()
      else if (city.trim().isNotEmpty)
        city.trim(),
    ];
    final seen = <String>{};
    final unique = <String>[];
    for (final p in parts) {
      if (seen.add(p.toLowerCase())) unique.add(p);
    }
    return unique.join(', ');
  }

  String get fullDisplay {
    final parts = <String>[
      if (address.trim().isNotEmpty) address.trim(),
      if (area.trim().isNotEmpty) area.trim(),
      if (upazila.trim().isNotEmpty) upazila.trim(),
      if (district.trim().isNotEmpty)
        district.trim()
      else if (city.trim().isNotEmpty)
        city.trim(),
      if (division.trim().isNotEmpty) division.trim(),
    ];
    final seen = <String>{};
    final unique = <String>[];
    for (final p in parts) {
      if (seen.add(p.toLowerCase())) unique.add(p);
    }
    return unique.join(', ');
  }
}
