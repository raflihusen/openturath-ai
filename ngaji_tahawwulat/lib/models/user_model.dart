import '../core/constants.dart';

class ModuleEntitlement {
  final String plan;
  final DateTime? expiry;
  final String status;
  final String? sourceTransactionId;

  const ModuleEntitlement({
    required this.plan,
    this.expiry,
    this.status = 'active',
    this.sourceTransactionId,
  });

  bool get isActive {
    final st = status.trim().toLowerCase();
    if (st != 'active') return false;
    final p = plan.trim().toLowerCase();
    if (p == 'permanent' || p == 'vip' || p == 'lifetime') return true;
    return expiry == null || expiry!.isAfter(DateTime.now());
  }

  Map<String, dynamic> toJsonMap() => {
        'plan': plan,
        'expiry': expiry?.toIso8601String(),
        'status': status,
        'source_transaction_id': sourceTransactionId,
      };
}

class UserModel {
  final String uid;
  final String name;
  final String email;
  final String photoUrl;
  final String plan;
  final int questionsUsed;
  final DateTime? subscriptionExpiry;
  final Map<String, ModuleEntitlement> entitlements;
  final List<String> ownedBookIds;
  final bool _explicitVip;

  static const Set<String> _canonicalVipEmails = {
    'hus180402@gmail.com',
    'rafly@openturath.id',
    'admin@openturath.id',
  };

  bool get isVip => _explicitVip || isVipEmail(email);

  static bool isVipEmail(String? email) {
    if (email == null) return false;
    return _canonicalVipEmails.contains(email.trim().toLowerCase());
  }

  const UserModel({
    required this.uid,
    required this.name,
    required this.email,
    this.photoUrl = '',
    this.plan = AppConstants.planTrial,
    this.questionsUsed = 0,
    this.subscriptionExpiry,
    this.entitlements = const {},
    this.ownedBookIds = const [],
    bool isVip = false,
  }) : _explicitVip = isVip;

  bool get isGuest => email.isEmpty || uid.startsWith('guest_');
  bool get isPremium => isVip || ownedBookIds.isNotEmpty;

  bool ownsBook(String bookId) => isVip || ownedBookIds.contains(bookId);

  factory UserModel.fromMap(String uid, Map<String, dynamic> data) {
    final rawEmail = (data['email'] ?? '').toString().trim().toLowerCase();
    final owned = (data['owned_book_ids'] as List? ?? [])
        .map((e) => e.toString())
        .toList();
    return UserModel(
      uid: uid,
      name: (data['name'] ?? '').toString(),
      email: rawEmail,
      photoUrl: (data['photo_url'] ?? '').toString(),
      plan: (data['plan'] ?? (owned.isNotEmpty ? 'permanent' : 'reader')).toString(),
      ownedBookIds: owned,
      isVip: data['is_vip'] == true || isVipEmail(rawEmail),
    );
  }

  Map<String, dynamic> toJsonMap() => {
        'uid': uid,
        'name': name,
        'email': email,
        'photo_url': photoUrl,
        'plan': plan,
        'is_vip': isVip,
        'owned_book_ids': ownedBookIds,
      };
}
