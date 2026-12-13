import 'package:flutter/material.dart';

import '../screens/admin/pending_requests_screen.dart';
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
  // Things the admin has to approve.
  if (type == 'leave_request' || type == 'face_pending' || type == 'weekly_off_request') {
    nav.push(MaterialPageRoute(builder: (_) => const PendingRequestsScreen()));
    return true;
  }
  return false; // e.g. check-in reminder: the Home tab is already the right place
}
