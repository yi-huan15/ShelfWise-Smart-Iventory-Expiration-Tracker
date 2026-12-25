/// An outlet. [myRole] is the signed-in user's role in it:
/// 'super_admin' | 'manager' | 'staff'.
class Store {
  final String id;
  final String name;
  final String address;
  final String? phone;
  final String myRole;

  Store({required this.id, required this.name, this.address = '', this.phone, this.myRole = 'staff'});

  String get roleLabel {
    switch (myRole) {
      case 'super_admin':
        return 'Super Admin';
      case 'manager':
        return 'Store Manager';
      default:
        return 'Staff';
    }
  }

  factory Store.fromJson(Map<String, dynamic> j) => Store(
        id: j['id'] as String,
        name: j['name'] as String,
        address: (j['address'] ?? '') as String,
        phone: j['phone'] as String?,
        myRole: (j['my_role'] ?? 'staff') as String,
      );
}

class Profile {
  final String id;
  final String email;
  final String fullName;
  final String phone;
  final String role; // member | super_admin

  Profile({required this.id, required this.email, required this.fullName, required this.phone, required this.role});

  bool get isSuperAdmin => role == 'super_admin';

  factory Profile.fromJson(Map<String, dynamic> j) => Profile(
        id: j['id'] as String,
        email: (j['email'] ?? '') as String,
        fullName: (j['full_name'] ?? '') as String,
        phone: (j['phone'] ?? '') as String,
        role: (j['role'] ?? 'member') as String,
      );
}

/// A person to contact for issues (Store Manager or Super Admin).
class Contact {
  final String fullName;
  final String email;
  final String phone;
  final String roleLabel;

  Contact({required this.fullName, required this.email, required this.phone, required this.roleLabel});

  factory Contact.fromJson(Map<String, dynamic> j) => Contact(
        fullName: (j['full_name'] ?? '') as String,
        email: (j['email'] ?? '') as String,
        phone: (j['phone'] ?? '') as String,
        roleLabel: (j['role_label'] ?? '') as String,
      );
}
