import 'package:flutter/material.dart';

import '../../widgets/coming_soon.dart';
import '../common/account_tab.dart';
import '../common/notifications_screen.dart';
import 'admin_home_tab.dart';

/// Admin app: 4 tabs at the bottom (Home, Employees, Tickets, Settings).
class AdminShell extends StatefulWidget {
  const AdminShell({super.key});

  @override
  State<AdminShell> createState() => _AdminShellState();
}

class _AdminShellState extends State<AdminShell> {
  int _tab = 0;

  static const _titles = ['Dashboard', 'Employees', 'Tickets', 'Settings'];

  @override
  Widget build(BuildContext context) {
    const pages = <Widget>[
      AdminHomeTab(),
      ComingSoon(icon: Icons.people_outline, title: 'Employees', note: 'Employee list and profiles come next.'),
      ComingSoon(icon: Icons.confirmation_number_outlined, title: 'Tickets', note: 'Coming soon.'),
      AccountTab(),
    ];

    return Scaffold(
      appBar: AppBar(title: Text(_titles[_tab]), actions: const [NotificationBell()]),
      body: IndexedStack(index: _tab, children: pages),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.dashboard_outlined), selectedIcon: Icon(Icons.dashboard), label: 'Home'),
          NavigationDestination(icon: Icon(Icons.people_outline), selectedIcon: Icon(Icons.people), label: 'Employees'),
          NavigationDestination(icon: Icon(Icons.confirmation_number_outlined), selectedIcon: Icon(Icons.confirmation_number), label: 'Tickets'),
          NavigationDestination(icon: Icon(Icons.settings_outlined), selectedIcon: Icon(Icons.settings), label: 'Settings'),
        ],
      ),
    );
  }
}
