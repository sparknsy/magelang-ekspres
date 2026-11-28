class UserModel {
  final String id;
  final String email;
  final String fullName;
  final String photoUrl;
  final String role;
  final bool isSubscribed;
  final bool isVip;
  final String subscriptionStatus;
  final String authProvider;

  const UserModel({
    required this.id,
    required this.email,
    required this.fullName,
    this.photoUrl = '',
    this.role = 'reader',
    this.isSubscribed = false,
    this.isVip = false,
    this.subscriptionStatus = 'none',
    this.authProvider = 'google',
  });

  bool get isAdmin =>
      role == 'admin' || role == 'super_admin' || role == 'editor' || role == 'reporter';

  bool get hasVipAccess => isSubscribed || isVip || isAdmin;

  factory UserModel.fromJson(Map<String, dynamic> json) {
    final subVal = json['is_subscribed'];
    final isSub = subVal == true || subVal == 1 || subVal == '1' || subVal == 'true';
    final vipVal = json['is_vip'];
    final isVip = vipVal == true || vipVal == 1 || isSub;

    return UserModel(
      id: (json['id'] ?? json['uid'] ?? '').toString(),
      email: (json['email'] ?? '').toString(),
      fullName: (json['full_name'] ?? json['name'] ?? json['displayName'] ?? 'Pembaca ME').toString(),
      photoUrl: (json['photo_url'] ?? json['photoURL'] ?? '').toString(),
      role: (json['role'] ?? 'reader').toString(),
      isSubscribed: isSub,
      isVip: isVip,
      subscriptionStatus: (json['subscription_status'] ?? 'none').toString(),
      authProvider: (json['auth_provider'] ?? 'google').toString(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'email': email,
      'full_name': fullName,
      'photo_url': photoUrl,
      'role': role,
      'is_subscribed': isSubscribed,
      'is_vip': isVip,
      'subscription_status': subscriptionStatus,
      'auth_provider': authProvider,
    };
  }

  UserModel copyWith({
    String? id,
    String? email,
    String? fullName,
    String? photoUrl,
    String? role,
    bool? isSubscribed,
    bool? isVip,
    String? subscriptionStatus,
    String? authProvider,
  }) {
    return UserModel(
      id: id ?? this.id,
      email: email ?? this.email,
      fullName: fullName ?? this.fullName,
      photoUrl: photoUrl ?? this.photoUrl,
      role: role ?? this.role,
      isSubscribed: isSubscribed ?? this.isSubscribed,
      isVip: isVip ?? this.isVip,
      subscriptionStatus: subscriptionStatus ?? this.subscriptionStatus,
      authProvider: authProvider ?? this.authProvider,
    );
  }
}
