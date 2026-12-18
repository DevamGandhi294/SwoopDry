enum UserRole { customer, laundry }

UserRole? roleFromString(String? s) => switch (s) {
      'customer' => UserRole.customer,
      'laundry' => UserRole.laundry,
      _ => null,
    };

class AppUser {
  AppUser({
    required this.id,
    required this.phone,
    this.role,
    this.name,
    this.email,
    this.referralCode,
    this.myReferralCode,
    this.ordersPlaced = 0,
    this.walletBalance = 0,
    this.whatsappUpdates = true,
    this.pushUpdates = true,
  });

  final String id;

  /// 10-digit Indian mobile, without +91.
  final String phone;
  UserRole? role;
  String? name;
  String? email;

  /// Code the user typed when signing up (someone else's).
  String? referralCode;

  /// The user's own code to share.
  String? myReferralCode;

  /// Paid orders so far; drives the intro delivery-fee rule.
  int ordersPlaced;
  int walletBalance;
  bool whatsappUpdates;
  bool pushUpdates;

  bool get hasProfile => (name ?? '').trim().isNotEmpty;

  String get initials {
    final parts = (name ?? '').trim().split(RegExp(r'\s+'));
    if (parts.isEmpty || parts.first.isEmpty) return 'S';
    final a = parts.first[0];
    final b = parts.length > 1 ? parts.last[0] : '';
    return (a + b).toUpperCase();
  }

  factory AppUser.fromJson(Map<String, dynamic> j) => AppUser(
        id: j['id'] as String,
        phone: j['phone'] as String,
        role: roleFromString(j['role'] as String?),
        name: j['name'] as String?,
        email: j['email'] as String?,
        referralCode: j['referralCode'] as String?,
        myReferralCode: j['myReferralCode'] as String?,
        ordersPlaced: (j['ordersPlaced'] as num?)?.toInt() ?? 0,
        walletBalance: (j['walletBalance'] as num?)?.toInt() ?? 0,
        whatsappUpdates: j['whatsappUpdates'] as bool? ?? true,
        pushUpdates: j['pushUpdates'] as bool? ?? true,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'phone': phone,
        'role': role?.name,
        'name': name,
        'email': email,
        'referralCode': referralCode,
        'myReferralCode': myReferralCode,
        'ordersPlaced': ordersPlaced,
        'walletBalance': walletBalance,
        'whatsappUpdates': whatsappUpdates,
        'pushUpdates': pushUpdates,
      };
}

/// Result of verifying the WhatsApp code.
class AuthResult {
  AuthResult({required this.token, required this.user});
  final String token;
  final AppUser user;

  bool get isNewUser => user.role == null;
}

class OtpRequestResult {
  OtpRequestResult({required this.sent, this.retryAfter, this.message});
  final bool sent;
  final Duration? retryAfter;
  final String? message;
}
