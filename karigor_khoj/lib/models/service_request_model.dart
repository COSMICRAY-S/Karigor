class ServiceRequestImageModel {
  final int id;
  final String imageUrl;
  final String caption;

  ServiceRequestImageModel({
    required this.id,
    required this.imageUrl,
    this.caption = '',
  });

  factory ServiceRequestImageModel.fromJson(Map<String, dynamic> json) {
    return ServiceRequestImageModel(
      id: json['id'] is int ? json['id'] : int.tryParse('${json['id']}') ?? 0,
      imageUrl: json['image_url']?.toString() ?? json['image']?.toString() ?? '',
      caption: json['caption']?.toString() ?? '',
    );
  }
}

class ServiceApplicationModel {
  final int id;
  final int serviceRequestId;
  final String serviceRequestTitle;
  final String serviceRequestStatus;
  final String serviceRequestLocation;
  final int seekerId;
  final String seekerName;
  final int karigorId;
  final String karigorName;
  final String? karigorAvatarUrl;
  final String karigorTitle;
  final String karigorCategory;
  final double karigorRating;
  final int karigorReviewCount;
  final int karigorExperienceYears;
  final bool karigorIsVerified;
  final double proposedAmount;
  final String message;
  final String estimatedDuration;
  final String status;
  final int? bookingId;
  final DateTime? createdAt;

  ServiceApplicationModel({
    required this.id,
    required this.serviceRequestId,
    this.serviceRequestTitle = '',
    this.serviceRequestStatus = '',
    this.serviceRequestLocation = '',
    this.seekerId = 0,
    this.seekerName = '',
    required this.karigorId,
    required this.karigorName,
    this.karigorAvatarUrl,
    this.karigorTitle = '',
    this.karigorCategory = '',
    this.karigorRating = 0.0,
    this.karigorReviewCount = 0,
    this.karigorExperienceYears = 0,
    this.karigorIsVerified = false,
    required this.proposedAmount,
    this.message = '',
    this.estimatedDuration = '',
    required this.status,
    this.bookingId,
    this.createdAt,
  });

  factory ServiceApplicationModel.fromJson(Map<String, dynamic> json) {
    return ServiceApplicationModel(
      id: json['id'] is int ? json['id'] : int.tryParse('${json['id']}') ?? 0,
      serviceRequestId: json['service_request'] is int
          ? json['service_request']
          : int.tryParse('${json['service_request']}') ?? 0,
      serviceRequestTitle: json['service_request_title']?.toString() ?? '',
      serviceRequestStatus: json['service_request_status']?.toString() ?? '',
      serviceRequestLocation: json['service_request_location']?.toString() ?? '',
      seekerId: json['seeker_id'] is int ? json['seeker_id'] : int.tryParse('${json['seeker_id']}') ?? 0,
      seekerName: json['seeker_name']?.toString() ?? '',
      karigorId: json['karigor'] is int ? json['karigor'] : int.tryParse('${json['karigor']}') ?? 0,
      karigorName: json['karigor_name']?.toString() ?? '',
      karigorAvatarUrl: json['karigor_avatar_url']?.toString(),
      karigorTitle: json['karigor_title']?.toString() ?? '',
      karigorCategory: json['karigor_category']?.toString() ?? '',
      karigorRating: double.tryParse('${json['karigor_rating']}') ?? 0.0,
      karigorReviewCount: json['karigor_review_count'] is int
          ? json['karigor_review_count']
          : int.tryParse('${json['karigor_review_count']}') ?? 0,
      karigorExperienceYears: json['karigor_experience_years'] is int
          ? json['karigor_experience_years']
          : int.tryParse('${json['karigor_experience_years']}') ?? 0,
      karigorIsVerified: json['karigor_is_verified'] == true,
      proposedAmount: double.tryParse('${json['proposed_amount']}') ?? 0.0,
      message: json['message']?.toString() ?? '',
      estimatedDuration: json['estimated_duration']?.toString() ?? '',
      status: json['status']?.toString().toLowerCase() ?? 'pending',
      bookingId: json['booking_id'] is int ? json['booking_id'] : int.tryParse('${json['booking_id']}'),
      createdAt: json['created_at'] != null ? DateTime.tryParse('${json['created_at']}') : null,
    );
  }
}

class ServiceRequestModel {
  final int id;
  final int seekerId;
  final String seekerName;
  final String? seekerAvatarUrl;
  final String seekerCity;
  final String seekerArea;
  final int? categoryId;
  final String categoryNameEn;
  final String categoryNameBn;
  final int? requiredSkillId;
  final String requiredSkillName;
  final String requiredSkillNameEn;
  final String requiredSkillNameBn;
  final int? selectedKarigorId;
  final String selectedKarigorName;
  final String? selectedKarigorAvatarUrl;
  final String title;
  final String description;
  final String address;
  final String division;
  final String district;
  final String upazila;
  final String city;
  final String area;
  final double? latitude;
  final double? longitude;
  final double? distance;
  final double budgetAmount;
  final String status;
  final bool isArchived;
  final List<ServiceRequestImageModel> images;
  final int applicationsCount;
  final Map<String, dynamic>? myApplication;
  final int? activeBookingId;
  final int? conversationId;
  final DateTime? createdAt;

  ServiceRequestModel({
    required this.id,
    required this.seekerId,
    this.seekerName = '',
    this.seekerAvatarUrl,
    this.seekerCity = '',
    this.seekerArea = '',
    this.categoryId,
    this.categoryNameEn = '',
    this.categoryNameBn = '',
    this.requiredSkillId,
    this.requiredSkillName = '',
    this.requiredSkillNameEn = '',
    this.requiredSkillNameBn = '',
    this.selectedKarigorId,
    this.selectedKarigorName = '',
    this.selectedKarigorAvatarUrl,
    required this.title,
    required this.description,
    this.address = '',
    this.division = '',
    this.district = '',
    this.upazila = '',
    this.city = '',
    this.area = '',
    this.latitude,
    this.longitude,
    this.distance,
    this.budgetAmount = 0.0,
    this.status = 'open',
    this.isArchived = false,
    this.images = const [],
    this.applicationsCount = 0,
    this.myApplication,
    this.activeBookingId,
    this.conversationId,
    this.createdAt,
  });

  factory ServiceRequestModel.fromJson(Map<String, dynamic> json) {
    final imgs = (json['images'] is List)
        ? (json['images'] as List)
            .whereType<Map<String, dynamic>>()
            .map(ServiceRequestImageModel.fromJson)
            .toList()
        : <ServiceRequestImageModel>[];

    return ServiceRequestModel(
      id: json['id'] is int ? json['id'] : int.tryParse('${json['id']}') ?? 0,
      seekerId: json['seeker'] is int ? json['seeker'] : int.tryParse('${json['seeker']}') ?? 0,
      seekerName: json['seeker_name']?.toString() ?? '',
      seekerAvatarUrl: json['seeker_avatar_url']?.toString(),
      seekerCity: json['seeker_city']?.toString() ?? '',
      seekerArea: json['seeker_area']?.toString() ?? '',
      categoryId: json['category'] is int ? json['category'] : int.tryParse('${json['category']}'),
      categoryNameEn: json['category_name_en']?.toString() ?? '',
      categoryNameBn: json['category_name_bn']?.toString() ?? '',
      requiredSkillId: json['required_skill'] is int
          ? json['required_skill']
          : int.tryParse('${json['required_skill']}'),
      requiredSkillName: json['required_skill_name']?.toString() ?? '',
      requiredSkillNameEn: json['required_skill_name_en']?.toString() ?? '',
      requiredSkillNameBn: json['required_skill_name_bn']?.toString() ?? '',
      selectedKarigorId: json['selected_karigor'] is int
          ? json['selected_karigor']
          : int.tryParse('${json['selected_karigor']}'),
      selectedKarigorName: json['selected_karigor_name']?.toString() ?? '',
      selectedKarigorAvatarUrl: json['selected_karigor_avatar_url']?.toString(),
      title: json['title']?.toString() ?? '',
      description: json['description']?.toString() ?? '',
      address: json['address']?.toString() ?? '',
      division: json['division']?.toString() ?? json['seeker_division']?.toString() ?? '',
      district: json['district']?.toString() ?? json['seeker_district']?.toString() ?? '',
      upazila: json['upazila']?.toString() ?? json['seeker_upazila']?.toString() ?? '',
      city: json['city']?.toString() ?? '',
      area: json['area']?.toString() ?? '',
      latitude: json['latitude'] != null ? double.tryParse('${json['latitude']}') : null,
      longitude: json['longitude'] != null ? double.tryParse('${json['longitude']}') : null,
      distance: json['distance'] != null ? double.tryParse('${json['distance']}') : null,
      budgetAmount: double.tryParse('${json['budget_amount']}') ?? 0.0,
      status: json['status']?.toString().toLowerCase() ?? 'open',
      isArchived: json['is_archived'] == true,
      images: imgs,
      applicationsCount: json['applications_count'] is int
          ? json['applications_count']
          : int.tryParse('${json['applications_count']}') ?? 0,
      myApplication: json['my_application'] is Map<String, dynamic>
          ? json['my_application'] as Map<String, dynamic>
          : null,
      activeBookingId: json['active_booking_id'] is int
          ? json['active_booking_id']
          : int.tryParse('${json['active_booking_id']}'),
      conversationId: json['conversation_id'] is int
          ? json['conversation_id']
          : int.tryParse('${json['conversation_id']}'),
      createdAt: json['created_at'] != null ? DateTime.tryParse('${json['created_at']}') : null,
    );
  }

  String displayCategory(bool isBengali) {
    if (isBengali && categoryNameBn.isNotEmpty) return categoryNameBn;
    if (categoryNameEn.isNotEmpty) return categoryNameEn;
    if (categoryNameBn.isNotEmpty) return categoryNameBn;
    return '';
  }

  String displaySkill(bool isBengali) {
    if (isBengali && requiredSkillNameBn.isNotEmpty) return requiredSkillNameBn;
    if (requiredSkillNameEn.isNotEmpty) return requiredSkillNameEn;
    if (requiredSkillName.isNotEmpty) return requiredSkillName;
    return '';
  }

  String get displayLocation {
    final raw = [
      address,
      area,
      upazila,
      district.isNotEmpty ? district : city,
      division,
    ].where((s) => s.trim().isNotEmpty).toList();
    if (raw.isEmpty) return '';
    final seen = <String>{};
    final parts = <String>[];
    for (final p in raw) {
      if (seen.add(p.trim().toLowerCase())) parts.add(p.trim());
    }
    return parts.join(', ');
  }
}
