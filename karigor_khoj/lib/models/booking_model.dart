class BookingModel {
  final int id;
  final int? bookingRequestId;
  final int? applicationId;
  final int? serviceRequestId;
  final String serviceRequestTitle;
  final String serviceRequestDescription;
  final int seekerId;
  final String seekerName;
  final String seekerPhone;
  final String? seekerAvatarUrl;
  final int karigorId;
  final String karigorName;
  final String karigorPhone;
  final String? karigorAvatarUrl;
  final String karigorCategory;
  final double agreedAmount;
  final String location;
  final String status;
  final String notes;
  final int? conversationId;
  final bool hasReview;
  final DateTime? startedAt;
  final DateTime? completedAt;
  final DateTime? cancelledAt;
  final DateTime? createdAt;

  BookingModel({
    required this.id,
    this.bookingRequestId,
    this.applicationId,
    this.serviceRequestId,
    this.serviceRequestTitle = '',
    this.serviceRequestDescription = '',
    required this.seekerId,
    this.seekerName = '',
    this.seekerPhone = '',
    this.seekerAvatarUrl,
    required this.karigorId,
    this.karigorName = '',
    this.karigorPhone = '',
    this.karigorAvatarUrl,
    this.karigorCategory = '',
    this.agreedAmount = 0.0,
    this.location = '',
    required this.status,
    this.notes = '',
    this.conversationId,
    this.hasReview = false,
    this.startedAt,
    this.completedAt,
    this.cancelledAt,
    this.createdAt,
  });

  factory BookingModel.fromJson(Map<String, dynamic> json) {
    return BookingModel(
      id: json['id'] is int ? json['id'] : int.tryParse('${json['id']}') ?? 0,
      bookingRequestId: json['booking_request'] is int
          ? json['booking_request']
          : int.tryParse('${json['booking_request']}'),
      applicationId: json['application'] is int
          ? json['application']
          : int.tryParse('${json['application']}'),
      serviceRequestId: json['service_request'] is int
          ? json['service_request']
          : int.tryParse('${json['service_request']}'),
      serviceRequestTitle: json['service_request_title']?.toString() ?? '',
      serviceRequestDescription: json['service_request_description']?.toString() ?? '',
      seekerId: json['seeker'] is int ? json['seeker'] : int.tryParse('${json['seeker']}') ?? 0,
      seekerName: json['seeker_name']?.toString() ?? '',
      seekerPhone: json['seeker_phone']?.toString() ?? '',
      seekerAvatarUrl: json['seeker_avatar_url']?.toString(),
      karigorId: json['karigor'] is int ? json['karigor'] : int.tryParse('${json['karigor']}') ?? 0,
      karigorName: json['karigor_name']?.toString() ?? '',
      karigorPhone: json['karigor_phone']?.toString() ?? '',
      karigorAvatarUrl: json['karigor_avatar_url']?.toString(),
      karigorCategory: json['karigor_category']?.toString() ?? '',
      agreedAmount: double.tryParse('${json['agreed_amount']}') ?? 0.0,
      location: json['location']?.toString() ?? '',
      status: json['status']?.toString().toLowerCase() ?? 'confirmed',
      notes: json['notes']?.toString() ?? '',
      conversationId: json['conversation_id'] is int
          ? json['conversation_id']
          : int.tryParse('${json['conversation_id']}'),
      hasReview: json['has_review'] == true,
      startedAt: json['started_at'] != null ? DateTime.tryParse('${json['started_at']}') : null,
      completedAt: json['completed_at'] != null ? DateTime.tryParse('${json['completed_at']}') : null,
      cancelledAt: json['cancelled_at'] != null ? DateTime.tryParse('${json['cancelled_at']}') : null,
      createdAt: json['created_at'] != null ? DateTime.tryParse('${json['created_at']}') : null,
    );
  }
}

class DirectBookingRequestModel {
  final int id;
  final int seekerId;
  final int karigorId;
  final String seekerName;
  final String karigorName;
  final String description;
  final String location;
  final double amount;
  final String status;
  final int? bookingId;
  final DateTime? createdAt;

  DirectBookingRequestModel({
    required this.id,
    required this.seekerId,
    required this.karigorId,
    this.seekerName = '',
    this.karigorName = '',
    this.description = '',
    this.location = '',
    this.amount = 0.0,
    required this.status,
    this.bookingId,
    this.createdAt,
  });

  factory DirectBookingRequestModel.fromJson(Map<String, dynamic> json) {
    return DirectBookingRequestModel(
      id: json['id'] is int ? json['id'] : int.tryParse('${json['id']}') ?? 0,
      seekerId: json['seeker_id'] is int ? json['seeker_id'] : int.tryParse('${json['seeker_id']}') ?? 0,
      karigorId: json['karigor_id'] is int ? json['karigor_id'] : int.tryParse('${json['karigor_id']}') ?? 0,
      seekerName: json['seeker_name']?.toString() ?? '',
      karigorName: json['karigor_name']?.toString() ?? '',
      description: json['description']?.toString() ?? '',
      location: json['location']?.toString() ?? '',
      amount: double.tryParse('${json['proposed_amount'] ?? json['amount']}') ?? 0.0,
      status: json['status']?.toString().toLowerCase() ?? 'pending',
      bookingId: json['booking_id'] is int ? json['booking_id'] : int.tryParse('${json['booking_id']}'),
      createdAt: json['created_at'] != null ? DateTime.tryParse('${json['created_at']}') : null,
    );
  }
}
