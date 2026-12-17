import 'package:flutter/material.dart';

import '../screens/admin/employee_profile_screen.dart';
import '../screens/admin/pending_requests_screen.dart';
import '../screens/admin/rings_screen.dart';
import '../screens/tickets/ticket_detail_screen.dart';

/// Lets code outside any screen (e.g. a tapped push notification) open screens.
final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

/// Opens the screen a notification is about, using the `data` the backend sends
/// with every push (`type`, `ticketId`, `leaveId`, `employeeId`, `screen`).
/// Returns false if there is nothing specific to open.
bool openFromNotificationData(Map<String, dynamic> data) {
  final nav = navigatorKey.currentState;
  if (nav == null) return false;
  final type = data['type']?.toString() ?? '';

  final ticketId = data['ticketId']?.toString();
  if (ticketId != null && ticketId.isNotEmpty) {
    nav.push(MaterialPageRoute(builder: (_) => TicketDetailScreen(ticketId: ticketId)));
    return true;
  }
  // Someone saw the admin's ring: who has seen it so far.
  final ringId = data['ringId']?.toString();
  if (data['screen'] == 'ring' && ringId != null) {
    nav.push(MaterialPageRoute(builder: (_) => RingStatusScreen(ringId: ringId)));
    return true;
  }
  // A night-locked employee asked to use the app: their profile has the Unlock buttons.
  final employeeId = data['employeeId']?.toString();
  // Night unlock request, or "Rishu checked in": open that employee's profile.
  if ((type == 'unlock_request' || type == 'check_in') && employeeId != null) {
    nav.push(MaterialPageRoute(builder: (_) => EmployeeProfileScreen(employeeId: employeeId)));
    return true;
  }
  // Things the admin has to approve.
  if (type == 'leave_request' || type == 'face_pending' || type == 'weekly_off_request') {
    nav.push(MaterialPageRoute(builder: (_) => const PendingRequestsScreen()));
    return true;
  }
  return false; // e.g. check-in reminder: the Home tab is already the right place
}
