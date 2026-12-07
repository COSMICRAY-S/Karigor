class ProviderModel {
  final int id;
  final String name;
  final String displayName;
  final String professionalTitle;
  final String category;
  final double rating;
  final int reviewCount;
  final bool isOnline;
  final bool isVerified;
  final String phone;
  final String bio;
  final double? distance;
  final bool hasCoordinates;
  final int experienceYears;
  final double hourlyRate;
  final double serviceRadiusKm;
  final String division;
  final String district;
  final String upazila;
  final String city;
  final String area;
  final String? avatarUrl;
  final List<Map<String, dynamic>> skills;
  final List<Map<String, dynamic>> portfolioImages;

  ProviderModel({
    required this.id,
    required this.name,
    this.displayName = '',
    this.professionalTitle = '',
    required this.category,
    required this.rating,
    required this.reviewCount,
    required this.isOnline,
    required this.isVerified,
    required this.phone,
    required this.bio,
    this.distance,
    this.hasCoordinates = false,
    this.experienceYears = 0,
    this.hourlyRate = 0.0,
    this.serviceRadiusKm = 0.0,
    this.division = '',
    this.district = '',
    this.upazila = '',
    this.city = '',
    this.area = '',
    this.avatarUrl,
    this.skills = const [],
    this.portfolioImages = const [],
  });

  factory ProviderModel.fromJson(Map<String, dynamic> json) {
    return ProviderModel(
      id: json['id'] is int ? json['id'] : int.tryParse('${json['id']}') ?? 0,
      name: json['name']?.toString() ?? '',
      displayName: json['display_name']?.toString() ?? '',
      professionalTitle: json['professional_title']?.toString() ?? '',
      category: json['service_category']?.toString() ??
          json['category']?.toString() ??
          '',
      rating: double.tryParse('${json['rating']}') ?? 0.0,
      reviewCount: json['review_count'] is int
          ? json['review_count']
          : int.tryParse('${json['review_count']}') ?? 0,
      isOnline: json['is_online'] == true || json['is_online'] == 'true',
      isVerified: json['is_verified'] == true || json['is_verified'] == 'true',
      phone: json['phone']?.toString() ?? '',
      bio: json['bio']?.toString() ?? '',
      distance: json['distance'] != null
          ? double.tryParse('${json['distance']}')
          : null,
      hasCoordinates: json['has_coordinates'] == true,
      experienceYears: json['experience_years'] is int
          ? json['experience_years']
          : int.tryParse('${json['experience_years']}') ?? 0,
      hourlyRate: double.tryParse('${json['hourly_rate']}') ?? 0.0,
      serviceRadiusKm: double.tryParse('${json['service_radius_km']}') ?? 0.0,
      division: json['division']?.toString() ?? '',
      district: json['district']?.toString() ?? '',
      upazila: json['upazila']?.toString() ?? '',
      city: json['city']?.toString() ?? '',
      area: json['area']?.toString() ?? '',
      avatarUrl: json['avatar_url']?.toString(),
      skills: (json['skills_detail'] is List)
          ? List<Map<String, dynamic>>.from(
              (json['skills_detail'] as List).whereType<Map<String, dynamic>>())
          : const [],
      portfolioImages: (json['portfolio_images'] is List)
          ? List<Map<String, dynamic>>.from((json['portfolio_images'] as List)
              .whereType<Map<String, dynamic>>())
          : const [],
    );
  }

  String get initial {
    if (name.trim().isEmpty) return 'K';
    final parts = name.trim().split(RegExp(r'\s+'));
    for (final p in parts) {
      if (p.startsWith('মোঃ') || p.startsWith('মো:')) continue;
      if (p.isNotEmpty) {
        return p.substring(0, 1).toUpperCase();
      }
    }
    return name.trim().substring(0, 1).toUpperCase();
  }

  String get displayTag {
    if (professionalTitle.isNotEmpty) return professionalTitle;
    if (category.isNotEmpty) return category;
    return 'Karigor';
  }

  String get publicLocation {
    final raw = <String>[
      if (area.trim().isNotEmpty) area.trim(),
      if (upazila.trim().isNotEmpty) upazila.trim(),
      if (district.trim().isNotEmpty)
        district.trim()
      else if (city.trim().isNotEmpty)
        city.trim(),
      if (division.trim().isNotEmpty) division.trim(),
    ];
    final seen = <String>{};
    final parts = <String>[];
    for (final p in raw) {
      if (seen.add(p.toLowerCase())) parts.add(p);
    }
    return parts.join(', ');
  }
}
