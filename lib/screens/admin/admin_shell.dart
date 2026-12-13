import 'package:flutter/material.dart';

import '../tickets/tickets_list.dart';
import '../common/account_tab.dart';
import '../../widgets/app_logo.dart';
import '../common/notifications_screen.dart';
import 'admin_home_tab.dart';
import 'attendance_settings_screen.dart';
import 'holidays_screen.dart';
import 'departments_screen.dart';
import '../common/library_screen.dart';
import 'employees_tab.dart';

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
      EmployeesTab(),
      TicketsList(),
      AccountTab(extra: [_AdminSettingsTiles()]),
    ];

    return Scaffold(
      appBar: AppBar(
        leading: const Padding(padding: EdgeInsets.all(10), child: AppLogo(size: 36)),
        title: Text(_titles[_tab]),
        actions: const [NotificationBell()],
      ),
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

/// Extra settings for the admin, shown above the account section.
class _AdminSettingsTiles extends StatelessWidget {
  const _AdminSettingsTiles();

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Column(children: [
        ListTile(
          leading: const Icon(Icons.schedule),
          title: const Text('Attendance settings'),
          subtitle: const Text('Timings, shop location, face strictness, reminders'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AttendanceSettingsScreen())),
        ),
        ListTile(
          leading: const Icon(Icons.celebration_outlined),
          title: const Text('Holidays'),
          subtitle: const Text('Company holidays: nobody is marked absent'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const HolidaysScreen())),
        ),
        ListTile(
          leading: const Icon(Icons.apartment_outlined),
          title: const Text('Departments'),
          subtitle: const Text('The list shown when adding employees'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const DepartmentsScreen())),
        ),
        ListTile(
          leading: const Icon(Icons.collections_bookmark_outlined),
          title: const Text('Quick links & files'),
          subtitle: const Text('Links, QR codes, equipment photos, PDFs for staff'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const LibraryScreen())),
        ),
      ]),
    );
  }
}
