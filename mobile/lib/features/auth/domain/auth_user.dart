class AuthUser {
  const AuthUser({
    required this.id,
    required this.name,
    required this.email,
    this.createdAt,
  });

  factory AuthUser.fromJson(Map<String, dynamic> json) {
    return AuthUser(
      id: (json['id'] as num).toInt(),
      name: json['name'] as String,
      email: json['email'] as String,
      createdAt: json['created_at'] is String
          ? DateTime.tryParse(json['created_at'] as String)
          : null,
    );
  }

  final int id;
  final String name;
  final String email;
  final DateTime? createdAt;

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is AuthUser &&
            other.id == id &&
            other.name == name &&
            other.email == email);
  }

  @override
  int get hashCode => Object.hash(id, name, email);
}
