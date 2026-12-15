import 'package:flutter/material.dart';

import '../tickets/tickets_list.dart';
import '../common/account_tab.dart';
import '../../widgets/app_logo.dart';
import '../common/notifications_screen.dart';
import 'employee_attendance_tab.dart';
import 'employee_home_tab.dart';

/// Employee app: 4 tabs at the bottom (Home, Attendance, Tickets, Me).
class EmployeeShell extends StatefulWidget {
  const EmployeeShell({super.key});

  @override
  State<EmployeeShell> createState() => _EmployeeShellState();
}

class _EmployeeShellState extends State<EmployeeShell> {
  int _tab = 0;

  static const _titles = ['Home', 'My attendance', 'My tickets', 'Me'];

  @override
  Widget build(BuildContext context) {
    final pages = <Widget>[
      const EmployeeHomeTab(),
      const EmployeeAttendanceTab(),
      const TicketsList(),
      const AccountTab(),
    ];

    return Scaffold(
      appBar: AppBar(
        // Logo and heading in one row so they line up.
        automaticallyImplyLeading: false,
        titleSpacing: 16,
        title: Row(children: [
          const AppLogo(size: 30),
          const SizedBox(width: 12),
          Expanded(child: Text(_titles[_tab], overflow: TextOverflow.ellipsis)),
        ]),
        actions: const [NotificationBell()],
      ),
      // IndexedStack keeps each tab's state when you switch between them.
      body: IndexedStack(index: _tab, children: pages),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: 'Home'),
          NavigationDestination(icon: Icon(Icons.calendar_month_outlined), selectedIcon: Icon(Icons.calendar_month), label: 'Attendance'),
          NavigationDestination(icon: Icon(Icons.confirmation_number_outlined), selectedIcon: Icon(Icons.confirmation_number), label: 'Tickets'),
          NavigationDestination(icon: Icon(Icons.person_outline), selectedIcon: Icon(Icons.person), label: 'Me'),
        ],
      ),
    );
  }
}
