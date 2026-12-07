import 'provider_model.dart';
import 'service_request_model.dart';

class ConversationModel {
  final int id;
  final int seekerId;
  final String seekerName;
  final String? seekerAvatarUrl;
  final int karigorId;
  final String karigorName;
  final String? karigorAvatarUrl;
  final int? serviceRequestId;
  final String serviceRequestTitle;
  final int? bookingId;
  final String lastMessageText;
  final DateTime? lastMessageAt;
  final int unreadCount;

  ConversationModel({
    required this.id,
    required this.seekerId,
    required this.seekerName,
    this.seekerAvatarUrl,
    required this.karigorId,
    required this.karigorName,
    this.karigorAvatarUrl,
    this.serviceRequestId,
    this.serviceRequestTitle = '',
    this.bookingId,
    this.lastMessageText = '',
    this.lastMessageAt,
    this.unreadCount = 0,
  });

  factory ConversationModel.fromJson(Map<String, dynamic> json) {
    return ConversationModel(
      id: json['id'] is int ? json['id'] : int.tryParse('${json['id']}') ?? 0,
      seekerId: json['seeker'] is int ? json['seeker'] : int.tryParse('${json['seeker']}') ?? 0,
      seekerName: json['seeker_name']?.toString() ?? '',
      seekerAvatarUrl: json['seeker_avatar_url']?.toString(),
      karigorId: json['karigor'] is int ? json['karigor'] : int.tryParse('${json['karigor']}') ?? 0,
      karigorName: json['karigor_name']?.toString() ?? '',
      karigorAvatarUrl: json['karigor_avatar_url']?.toString(),
      serviceRequestId: json['service_request'] is int
          ? json['service_request']
          : int.tryParse('${json['service_request']}'),
      serviceRequestTitle: json['service_request_title']?.toString() ?? '',
      bookingId: json['booking'] is int ? json['booking'] : int.tryParse('${json['booking']}'),
      lastMessageText: json['last_message_text']?.toString() ?? '',
      lastMessageAt: json['last_message_at'] != null
          ? DateTime.tryParse('${json['last_message_at']}')
          : null,
      unreadCount: json['unread_count'] is int
          ? json['unread_count']
          : int.tryParse('${json['unread_count']}') ?? 0,
    );
  }

  int peerId(int myUserId) => myUserId == seekerId ? karigorId : seekerId;
  String peerName(int myUserId) => myUserId == seekerId ? karigorName : seekerName;
  String? peerAvatarUrl(int myUserId) =>
      myUserId == seekerId ? karigorAvatarUrl : seekerAvatarUrl;
}

class DirectMessageModel {
  final int id;
  final int conversationId;
  final int senderId;
  final String senderName;
  final String? senderAvatarUrl;
  final String text;
  final String clientMessageId;
  final bool isRead;
  final DateTime? readAt;
  final DateTime? createdAt;
  final bool isSending;
  final bool isFailed;

  DirectMessageModel({
    required this.id,
    required this.conversationId,
    required this.senderId,
    this.senderName = '',
    this.senderAvatarUrl,
    required this.text,
    this.clientMessageId = '',
    this.isRead = false,
    this.readAt,
    this.createdAt,
    this.isSending = false,
    this.isFailed = false,
  });

  factory DirectMessageModel.fromJson(Map<String, dynamic> json) {
    return DirectMessageModel(
      id: json['id'] is int ? json['id'] : int.tryParse('${json['id']}') ?? 0,
      conversationId: json['conversation'] is int
          ? json['conversation']
          : int.tryParse('${json['conversation']}') ?? 0,
      senderId: json['sender'] is int ? json['sender'] : int.tryParse('${json['sender']}') ?? 0,
      senderName: json['sender_name']?.toString() ?? '',
      senderAvatarUrl: json['sender_avatar_url']?.toString(),
      text: json['text']?.toString() ?? '',
      clientMessageId: json['client_message_id']?.toString() ?? '',
      isRead: json['is_read'] == true,
      readAt: json['read_at'] != null ? DateTime.tryParse('${json['read_at']}') : null,
      createdAt: json['created_at'] != null ? DateTime.tryParse('${json['created_at']}') : null,
    );
  }

  DirectMessageModel copyWith({bool? isRead, DateTime? readAt, bool? isSending, bool? isFailed}) {
    return DirectMessageModel(
      id: id,
      conversationId: conversationId,
      senderId: senderId,
      senderName: senderName,
      senderAvatarUrl: senderAvatarUrl,
      text: text,
      clientMessageId: clientMessageId,
      isRead: isRead ?? this.isRead,
      readAt: readAt ?? this.readAt,
      createdAt: createdAt,
      isSending: isSending ?? this.isSending,
      isFailed: isFailed ?? this.isFailed,
    );
  }
}

class AIConversationModel {
  final int id;
  final String title;
  final String language;
  final String modelName;
  final bool isArchived;
  final String lastMessagePreview;
  final int messageCount;
  final DateTime? updatedAt;

  AIConversationModel({
    required this.id,
    required this.title,
    this.language = 'en',
    this.modelName = '',
    this.isArchived = false,
    this.lastMessagePreview = '',
    this.messageCount = 0,
    this.updatedAt,
  });

  factory AIConversationModel.fromJson(Map<String, dynamic> json) {
    return AIConversationModel(
      id: json['id'] is int ? json['id'] : int.tryParse('${json['id']}') ?? 0,
      title: json['title']?.toString() ?? 'Karigor AI Chat',
      language: json['language']?.toString() ?? 'en',
      modelName: json['model_name']?.toString() ?? '',
      isArchived: json['is_archived'] == true,
      lastMessagePreview: json['last_message_preview']?.toString() ?? '',
      messageCount: json['message_count'] is int
          ? json['message_count']
          : int.tryParse('${json['message_count']}') ?? 0,
      updatedAt: json['updated_at'] != null ? DateTime.tryParse('${json['updated_at']}') : null,
    );
  }
}

class AIMessageModel {
  final int id;
  final int conversationId;
  final String senderType; // 'user' or 'assistant'
  final String content;
  final int? detectedCategoryId;
  final String? detectedCategorySlug;
  final String? detectedCategoryNameEn;
  final String? detectedCategoryNameBn;
  final double? extractedBudget;
  final String safetyTip;
  final String modelUsed;
  final String suggestedRequestTitle;
  final String suggestedRequestDescription;
  final List<ProviderModel> recommendedProviders;
  final List<ServiceRequestModel> matchedServiceRequests;
  final DateTime? createdAt;

  AIMessageModel({
    required this.id,
    required this.conversationId,
    required this.senderType,
    required this.content,
    this.detectedCategoryId,
    this.detectedCategorySlug,
    this.detectedCategoryNameEn,
    this.detectedCategoryNameBn,
    this.extractedBudget,
    this.safetyTip = '',
    this.modelUsed = '',
    this.suggestedRequestTitle = '',
    this.suggestedRequestDescription = '',
    this.recommendedProviders = const [],
    this.matchedServiceRequests = const [],
    this.createdAt,
  });

  bool get isUser => senderType == 'user';

  factory AIMessageModel.fromJson(Map<String, dynamic> json, {List<ProviderModel>? overrideProviders}) {
    final rawProviders = json['recommended_providers'];
    final parsedProviders = overrideProviders ??
        (rawProviders is List
            ? rawProviders
                .whereType<Map<String, dynamic>>()
                .map(ProviderModel.fromJson)
                .toList()
            : <ProviderModel>[]);
    final rawRequests = json['matched_service_requests'];
    final parsedRequests = rawRequests is List
        ? rawRequests
            .whereType<Map<String, dynamic>>()
            .map(ServiceRequestModel.fromJson)
            .toList()
        : <ServiceRequestModel>[];

    return AIMessageModel(
      id: json['id'] is int ? json['id'] : int.tryParse('${json['id']}') ?? 0,
      conversationId: json['conversation'] is int
          ? json['conversation']
          : int.tryParse('${json['conversation']}') ?? 0,
      senderType: json['sender_type']?.toString() ?? 'assistant',
      content: json['content']?.toString() ?? '',
      detectedCategoryId: json['detected_category'] is int
          ? json['detected_category']
          : int.tryParse('${json['detected_category']}'),
      detectedCategorySlug: json['detected_category_slug']?.toString(),
      detectedCategoryNameEn: json['detected_category_name_en']?.toString(),
      detectedCategoryNameBn: json['detected_category_name_bn']?.toString(),
      extractedBudget: json['extracted_budget'] != null
          ? double.tryParse('${json['extracted_budget']}')
          : null,
      safetyTip: json['safety_tip']?.toString() ?? '',
      modelUsed: json['model_used']?.toString() ?? '',
      suggestedRequestTitle: json['suggested_request_title']?.toString() ?? '',
      suggestedRequestDescription: json['suggested_request_description']?.toString() ?? '',
      recommendedProviders: parsedProviders,
      matchedServiceRequests: parsedRequests,
      createdAt: json['created_at'] != null ? DateTime.tryParse('${json['created_at']}') : null,
    );
  }
}
