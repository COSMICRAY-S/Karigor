class UserModel {
  final int id;
  final String name;
  final String? phone;
  final String? email;
  final String role; // 'seeker' or 'karigor'
  final String preferredLanguage;
  final bool isEmailVerified;
  final bool hasSeekerProfile;
  final bool hasKarigorProfile;
  final String? primaryAvatarUrl;
  final Map<String, dynamic>? currentLocation;
  final String? token;
  final String? refreshToken;

  UserModel({
    required this.id,
    required this.name,
    this.phone,
    this.email,
    required this.role,
    this.preferredLanguage = 'en',
    this.isEmailVerified = false,
    this.hasSeekerProfile = false,
    this.hasKarigorProfile = false,
    this.primaryAvatarUrl,
    this.currentLocation,
    this.token,
    this.refreshToken,
  });

  factory UserModel.fromJson(
    Map<String, dynamic> json, {
    String? token,
    String? refreshToken,
  }) {
    return UserModel(
      id: json['id'] is int ? json['id'] : int.tryParse('${json['id']}') ?? 0,
      name: json['name']?.toString() ?? '',
      phone: json['phone']?.toString(),
      email: json['email']?.toString(),
      role: json['role']?.toString() ?? 'seeker',
      preferredLanguage: json['preferred_language']?.toString() ?? 'en',
      isEmailVerified: json['is_email_verified'] == true,
      hasSeekerProfile: json['has_seeker_profile'] == true,
      hasKarigorProfile: json['has_karigor_profile'] == true,
      primaryAvatarUrl: json['primary_avatar_url']?.toString(),
      currentLocation: json['current_location'] is Map<String, dynamic>
          ? json['current_location'] as Map<String, dynamic>
          : null,
      token: token ?? json['token']?.toString() ?? json['access']?.toString(),
      refreshToken: refreshToken ?? json['refresh']?.toString(),
    );
  }

  UserModel copyWith({
    String? name,
    String? phone,
    String? email,
    String? role,
    String? preferredLanguage,
    bool? isEmailVerified,
    bool? hasSeekerProfile,
    bool? hasKarigorProfile,
    String? primaryAvatarUrl,
    bool clearAvatar = false,
    Map<String, dynamic>? currentLocation,
    String? token,
    String? refreshToken,
  }) {
    return UserModel(
      id: id,
      name: name ?? this.name,
      phone: phone ?? this.phone,
      email: email ?? this.email,
      role: role ?? this.role,
      preferredLanguage: preferredLanguage ?? this.preferredLanguage,
      isEmailVerified: isEmailVerified ?? this.isEmailVerified,
      hasSeekerProfile: hasSeekerProfile ?? this.hasSeekerProfile,
      hasKarigorProfile: hasKarigorProfile ?? this.hasKarigorProfile,
      primaryAvatarUrl: clearAvatar ? null : (primaryAvatarUrl ?? this.primaryAvatarUrl),
      currentLocation: currentLocation ?? this.currentLocation,
      token: token ?? this.token,
      refreshToken: refreshToken ?? this.refreshToken,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'phone': phone,
        'email': email,
        'role': role,
        'preferred_language': preferredLanguage,
        'is_email_verified': isEmailVerified,
        'has_seeker_profile': hasSeekerProfile,
        'has_karigor_profile': hasKarigorProfile,
        'primary_avatar_url': primaryAvatarUrl,
        'current_location': currentLocation,
      };
}
