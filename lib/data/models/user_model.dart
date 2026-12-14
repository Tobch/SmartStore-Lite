class UserModel {
  static const String manager = 'Manager';
  static const String staff = 'Staff';

  final String id;
  final String name;
  final String email;
  final String role; // 'Manager' or 'Staff', as the DB CHECK expects
  final String? defaultLocationId;

  UserModel({
    required this.id,
    required this.name,
    required this.email,
    required String role,
    this.defaultLocationId,
  }) : role = normalizeRole(role);

  bool get isManager => role == manager;

  static String normalizeRole(String? role) =>
      role?.trim().toLowerCase() == 'manager' ? manager : staff;

  UserModel copyWith({String? name, String? defaultLocationId}) {
    return UserModel(
      id: id,
      name: name ?? this.name,
      email: email,
      role: role,
      defaultLocationId: defaultLocationId ?? this.defaultLocationId,
    );
  }

  factory UserModel.fromMap(Map<String, dynamic> map, String documentId) {
    return UserModel(
      id: documentId,
      name: map['name'] ?? '',
      email: map['email'] ?? '',
      role: map['role'] ?? staff,
      defaultLocationId: map['defaultLocationId'] ?? map['default_location_id'],
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'email': email,
      'role': role,
      'defaultLocationId': defaultLocationId,
    };
  }

  Map<String, dynamic> toDbMap() {
    return {
      'id': id,
      'name': name,
      'email': email,
      'role': role,
      'default_location_id': defaultLocationId,
    };
  }
}
