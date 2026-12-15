import 'package:flutter/services.dart';

/// A contact picked from the phone's contact list.
class PickedContact {
  PickedContact(this.name, this.phone);
  final String name;
  final String phone; // as saved, e.g. "+91 98765 43210"

  /// Last 10 digits for an Indian mobile ("+91 98765-43210" -> "9876543210").
  String get phone10 {
    final d = phone.replaceAll(RegExp(r'\D'), '');
    return d.length > 10 ? d.substring(d.length - 10) : d;
  }
}

/// Opens the phone's own contact picker (Android code in MainActivity.kt).
/// No contacts permission is needed: Android only shares the one contact chosen.
class ContactPicker {
  static const _channel = MethodChannel('kreedum/contacts');

  /// null if the person backed out (or picked a contact without a number).
  static Future<PickedContact?> pick() async {
    try {
      final m = await _channel.invokeMethod<Map>('pick');
      if (m == null) return null;
      final phone = (m['phone'] as String? ?? '').trim();
      if (phone.isEmpty) return null;
      return PickedContact((m['name'] as String? ?? '').trim(), phone);
    } on PlatformException {
      return null;
    }
  }
}
