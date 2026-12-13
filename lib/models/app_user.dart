/// The logged-in person, as returned by the backend (`/api/me`, login).
class AppUser {
  AppUser({
    required this.id,
    required this.name,
    required this.phone,
    required this.role,
    this.designation,
    this.department,
    this.weeklyOffDay,
    this.requestedWeeklyOffDay,
    this.faceStatus = 'none',
    this.facePhotoUrl,
    this.photoUrl,
    this.govIdLabel,
    this.govIdMasked,
    this.govIdPhotoLabel,
  });

  final String id;
  final String name;
  final String phone;
  final String role; // 'admin' | 'employee'
  final String? designation;
  final String? department;
  final int? weeklyOffDay; // 0 = Sunday ... 6 = Saturday
  final int? requestedWeeklyOffDay; // waiting for admin approval
  final String faceStatus; // none | pending | approved | rejected
  final String? facePhotoUrl;
  final String? photoUrl; // profile picture (falls back to the face photo on the server)
  final String? govIdLabel; // e.g. 'Aadhaar'
  final String? govIdMasked; // e.g. 'XXXX XXXX 1234' (older version only)
  final String? govIdPhotoLabel; // e.g. 'Aadhaar' when their ID photo is saved

  bool get hasGovIdPhoto => govIdPhotoLabel != null;

  bool get isAdmin => role == 'admin';

  String get initials {
    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.length == 1) return parts.first.substring(0, 1).toUpperCase();
    return (parts.first[0] + parts.last[0]).toUpperCase();
  }

  factory AppUser.fromJson(Map<String, dynamic> j) {
    final weeklyOff = (j['weeklyOff'] as Map?) ?? {};
    final face = (j['face'] as Map?) ?? {};
    return AppUser(
      id: j['id'].toString(),
      name: j['name'] as String,
      phone: j['phone'] as String,
      role: j['role'] as String,
      designation: j['designation'] as String?,
      department: j['department'] as String?,
      weeklyOffDay: weeklyOff['day'] as int?,
      requestedWeeklyOffDay: weeklyOff['requestedDay'] as int?,
      faceStatus: (face['status'] as String?) ?? 'none',
      facePhotoUrl: face['photoUrl'] as String?,
      photoUrl: j['photoUrl'] as String?,
      govIdLabel: (j['govId'] as Map?)?['label'] as String?,
      govIdMasked: (j['govId'] as Map?)?['masked'] as String?,
      govIdPhotoLabel: (j['govIdPhoto'] as Map?)?['label'] as String?,
    );
  }
}

const weekDays = ['Sunday', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday'];
