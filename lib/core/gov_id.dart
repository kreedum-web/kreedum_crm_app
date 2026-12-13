/// Government ID types. The employee (or admin) photographs the card; no number is typed.
class GovIdType {
  const GovIdType(this.value, this.label);
  final String value;
  final String label;

  static const all = [
    GovIdType('aadhaar', 'Aadhaar'),
    GovIdType('pan', 'PAN card'),
    GovIdType('voter_id', 'Voter ID'),
    GovIdType('driving_licence', 'Driving licence'),
    GovIdType('passport', 'Passport'),
    GovIdType('other', 'Other government ID'),
  ];

  static String labelOf(String? v) {
    for (final t in all) {
      if (t.value == v) return t.label;
    }
    return 'Government ID';
  }
}
