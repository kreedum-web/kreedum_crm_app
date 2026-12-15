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
import 'categories_screen.dart';
import 'rings_screen.dart';
import 'trash_screen.dart';
import '../../services/categories.dart';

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
          leading: const Icon(Icons.notifications_active_outlined),
          title: const Text('Ring'),
          subtitle: const Text('Ring everyone\'s phone, see who has seen your rings'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const RingsScreen())),
        ),
        ListTile(
          leading: const Icon(Icons.schedule),
          title: const Text('Attendance settings'),
          subtitle: const Text('Timings, shop location, night lock, alarms, reminders'),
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
          leading: const Icon(Icons.label_outline),
          title: const Text('Ticket types'),
          subtitle: const Text('Task, Lead, Complaint… add your own'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => const CategoriesScreen(group: Categories.ticketTypes, title: 'Ticket types', itemWord: 'ticket type', icon: Icons.label_outline),
            ),
          ),
        ),
        ListTile(
          leading: const Icon(Icons.collections_bookmark_outlined),
          title: const Text('Quick links & files'),
          subtitle: const Text('Links, QR codes, equipment photos, PDFs for staff'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const LibraryScreen())),
        ),
        ListTile(
          leading: const Icon(Icons.delete_outline),
          title: const Text('Trash'),
          subtitle: const Text('Deleted tickets: restore or delete for good'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const TrashScreen())),
        ),
        ListTile(
          leading: const Icon(Icons.folder_outlined),
          title: const Text('Library categories'),
          subtitle: const Text('QR code, Catalogue, Price list… for links, images and PDFs'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => const CategoriesScreen(group: Categories.library, title: 'Library categories', itemWord: 'category', icon: Icons.folder_outlined),
            ),
          ),
        ),
      ]),
    );
  }
}
