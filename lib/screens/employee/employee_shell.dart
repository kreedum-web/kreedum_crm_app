import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../state/auth_provider.dart';
import '../../widgets/coming_soon.dart';
import '../common/account_tab.dart';
import '../common/notifications_screen.dart';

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
    final user = context.watch<AuthProvider>().user!;
    final pages = <Widget>[
      ComingSoon(
        icon: Icons.fingerprint,
        title: 'Hi ${user.name.split(' ').first}',
        note: 'Check-in and check-out with your face come in the next update.',
      ),
      const ComingSoon(icon: Icons.calendar_month_outlined, title: 'Attendance calendar', note: 'Coming in the next update.'),
      const ComingSoon(icon: Icons.confirmation_number_outlined, title: 'Tickets', note: 'Coming soon.'),
      const AccountTab(),
    ];

    return Scaffold(
      appBar: AppBar(title: Text(_titles[_tab]), actions: const [NotificationBell()]),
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
