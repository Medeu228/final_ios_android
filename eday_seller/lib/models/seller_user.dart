import 'package:equatable/equatable.dart';

import '../utils/json_utils.dart';

/// The logged-in account ("user" in the /api/auth/login response).
class SellerUser extends Equatable {
  final int id;
  final String name;
  final String email;
  final String role; // 'seller' or 'buyer'

  const SellerUser({
    required this.id,
    required this.name,
    required this.email,
    required this.role,
  });

  bool get isSeller => role == 'seller';

  factory SellerUser.fromJson(Map<String, dynamic> json) => SellerUser(
    id: parseInt(json['id']),
    name: json['name'] as String? ?? '',
    email: json['email'] as String? ?? '',
    role: json['role'] as String? ?? '',
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'email': email,
    'role': role,
  };

  @override
  List<Object?> get props => [id, name, email, role];
}

/// JWT token + user. Saved on the phone so the seller stays logged in.
class Session {
  final String token;
  final SellerUser user;

  const Session({required this.token, required this.user});

  factory Session.fromJson(Map<String, dynamic> json) => Session(
    token: json['token'] as String? ?? '',
    user: SellerUser.fromJson(
      json['user'] is Map<String, dynamic>
          ? json['user'] as Map<String, dynamic>
          : const {},
    ),
  );

  Map<String, dynamic> toJson() => {'token': token, 'user': user.toJson()};
}
