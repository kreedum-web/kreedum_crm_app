import 'package:flutter/material.dart';

import '../../core/api_client.dart';
import '../../core/status.dart';
import '../../widgets/ui.dart';
import 'employee_form_screen.dart';
import 'employee_profile_screen.dart';
import 'pending_requests_screen.dart';

/// Admin: everyone in the company, with today's attendance dot.
/// Tap someone to open their profile; + to add a new employee.
class EmployeesTab extends StatefulWidget {
  const EmployeesTab({super.key});

  @override
  State<EmployeesTab> createState() => _EmployeesTabState();
}

class _EmployeesTabState extends State<EmployeesTab> {
  List<Map<String, dynamic>> _employees = [];
  Map<String, Map<String, dynamic>> _today = {}; // employee id -> today's row
  int _pending = 0;
  bool _loading = true;
  String? _error;
  String _search = '';
  String _filter = 'active'; // active | blocked | all

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      // Three requests at the same time: people, today's board, pending approvals.
      final results = await Future.wait([
        ApiClient.instance.get('/employees'),
        ApiClient.instance.get('/attendance/today'),
        ApiClient.instance.get('/dashboard'),
      ]);
      final rows = List<Map<String, dynamic>>.from(results[1]['employees'] as List);
      final pending = results[2]['pending'] as Map<String, dynamic>;
      setState(() {
        _employees = List<Map<String, dynamic>>.from(results[0]['employees'] as List);
        _today = {for (final r in rows) (r['employee'] as Map)['id'].toString(): r};
        _pending = (pending['faces'] as int) + (pending['weeklyOff'] as int) + (pending['leaves'] as int);
      });
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    }
    if (mounted) setState(() => _loading = false);
  }

  List<Map<String, dynamic>> get _visible {
    final q = _search.toLowerCase();
    return _employees.where((e) {
      if (_filter != 'all' && e['status'] != _filter) return false;
      if (q.isEmpty) return true;
      return [e['name'], e['phone'], e['designation'], e['department']]
          .whereType<String>()
          .any((v) => v.toLowerCase().contains(q));
    }).toList();
  }

  Future<void> _openAdd() async {
    final created = await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => const EmployeeFormScreen()));
    if (created == true) _load();
  }

  Future<void> _openProfile(String id) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => EmployeeProfileScreen(employeeId: id)));
    _load(); // they may have edited / blocked / approved something
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null && _employees.isEmpty) return RetryView(message: _error!, onRetry: _load);

    final list = _visible;
    final theme = Theme.of(context);

    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openAdd,
        icon: const Icon(Icons.person_add_alt_1),
        label: const Text('Add employee'),
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
          children: [
            TextField(
              decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Search name, phone, role', isDense: true),
              onChanged: (v) => setState(() => _search = v),
            ),
            const SizedBox(height: 10),
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'active', label: Text('Active')),
                ButtonSegment(value: 'blocked', label: Text('Blocked')),
                ButtonSegment(value: 'all', label: Text('All')),
              ],
              selected: {_filter},
              onSelectionChanged: (s) => setState(() => _filter = s.first),
            ),
            if (_pending > 0) ...[
              const SizedBox(height: 10),
              Card(
                color: theme.colorScheme.tertiaryContainer,
                child: ListTile(
                  leading: const Icon(Icons.pending_actions),
                  title: Text('$_pending approval${_pending == 1 ? '' : 's'} waiting'),
                  subtitle: const Text('Leave, face registrations and weekly-off changes'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () async {
                    await Navigator.push(context, MaterialPageRoute(builder: (_) => const PendingRequestsScreen()));
                    _load();
                  },
                ),
              ),
            ],
            const SizedBox(height: 10),
            if (list.isEmpty)
              Padding(
                padding: const EdgeInsets.all(32),
                child: Text(_employees.isEmpty ? 'No employees yet. Tap "Add employee".' : 'Nobody matches.',
                    textAlign: TextAlign.center),
              ),
            for (final e in list) _EmployeeTile(employee: e, today: _today[e['id'].toString()], onTap: () => _openProfile(e['id'].toString())),
          ],
        ),
      ),
    );
  }
}

class _EmployeeTile extends StatelessWidget {
  const _EmployeeTile({required this.employee, required this.today, required this.onTap});
  final Map<String, dynamic> employee;
  final Map<String, dynamic>? today;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final blocked = employee['status'] == 'blocked';
    final isAdmin = employee['role'] == 'admin';
    final face = (employee['face'] as Map?) ?? {};
    final status = today?['status'] as String?;

    String subtitle;
    if (blocked) {
      subtitle = 'Blocked';
    } else if (isAdmin) {
      subtitle = 'Admin';
    } else if (status == null) {
      subtitle = employee['designation'] as String? ?? '';
    } else {
      final inAt = today?['checkIn'] as String?;
      subtitle = inAt != null ? '${DayStatus.label(status)} · in at $inAt' : DayStatus.label(status);
    }

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        onTap: onTap,
        leading: PersonAvatar(
          name: employee['name'] as String,
          photoUrl: employee['photoUrl'] as String?,
          dotColor: blocked || isAdmin ? null : DayStatus.color(status),
        ),
        title: Text(employee['name'] as String,
            style: TextStyle(decoration: blocked ? TextDecoration.lineThrough : null, fontWeight: FontWeight.w500)),
        subtitle: Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis),
        trailing: face['status'] == 'pending'
            ? Chip(label: const Text('Face'), visualDensity: VisualDensity.compact, backgroundColor: theme.colorScheme.tertiaryContainer)
            : const Icon(Icons.chevron_right),
      ),
    );
  }
}
