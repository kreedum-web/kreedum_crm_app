/// Government ID types, matching the backend's rules (the server checks again).
class GovIdType {
  const GovIdType(this.value, this.label, this.hint, this.pattern, {this.numeric = false});
  final String value;
  final String label;
  final String hint;
  final RegExp pattern;
  final bool numeric;

  static final all = [
    GovIdType('aadhaar', 'Aadhaar', '12 digits, e.g. 2345 6789 0123', RegExp(r'^[2-9]\d{11}$'), numeric: true),
    GovIdType('pan', 'PAN card', 'e.g. ABCDE1234F', RegExp(r'^[A-Z]{5}\d{4}[A-Z]$')),
    GovIdType('voter_id', 'Voter ID', 'e.g. ABC1234567', RegExp(r'^[A-Z]{3}\d{7}$')),
    GovIdType('driving_licence', 'Driving licence', 'e.g. UP3220190012345', RegExp(r'^[A-Z]{2}[0-9A-Z]{9,18}$')),
    GovIdType('passport', 'Passport', 'e.g. A1234567', RegExp(r'^[A-Z]\d{7}$')),
  ];

  static GovIdType? byValue(String? v) {
    for (final t in all) {
      if (t.value == v) return t;
    }
    return null;
  }

  /// "2345 6789-0123" -> "234567890123"
  static String normalize(String s) => s.toUpperCase().replaceAll(RegExp(r'[\s-]'), '');

  /// Error message, or null if the number looks right.
  String? check(String raw) {
    final n = normalize(raw);
    if (n.isEmpty) return 'Enter the $label number';
    return pattern.hasMatch(n) ? null : '$label number looks wrong ($hint)';
  }
}
