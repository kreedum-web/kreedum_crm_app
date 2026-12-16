import 'package:flutter/material.dart';

import '../../core/api_client.dart';
import '../../core/status.dart';
import '../../core/ticket_ui.dart';
import '../../widgets/ui.dart';
import '../tickets/ticket_detail_screen.dart';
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
      return [e['name'], e['phone'], e['department']]
          .whereType<String>()
          .any((v) => v.toLowerCase().contains(q));
    }).toList();
  }

  static const _noDept = 'No department';

  Map<String, List<Map<String, dynamic>>> _byDepartment(List<Map<String, dynamic>> list) {
    final groups = <String, List<Map<String, dynamic>>>{};
    for (final e in list) {
      final d = (e['department'] as String?)?.trim();
      groups.putIfAbsent(d == null || d.isEmpty ? _noDept : d, () => []).add(e);
    }
    final keys = groups.keys.toList()
      ..sort((a, b) => a == _noDept ? 1 : b == _noDept ? -1 : a.toLowerCase().compareTo(b.toLowerCase()));
    return {for (final k in keys) k: groups[k]!};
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
            // Grouped by department (A–Z), people without one at the end.
            for (final group in _byDepartment(list).entries) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 10, 4, 6),
                child: Text('${group.key} (${group.value.length})',
                    style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700, color: theme.colorScheme.primary)),
              ),
              for (final e in group.value)
                _EmployeeTile(
                  key: ValueKey(e['id']),
                  employee: e,
                  today: _today[e['id'].toString()],
                  onTap: () => _openProfile(e['id'].toString()),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

class _EmployeeTile extends StatefulWidget {
  const _EmployeeTile({super.key, required this.employee, required this.today, required this.onTap});
  final Map<String, dynamic> employee;
  final Map<String, dynamic>? today;
  final VoidCallback onTap; // open the employee's detail page

  @override
  State<_EmployeeTile> createState() => _EmployeeTileState();
}

class _EmployeeTileState extends State<_EmployeeTile> {
  bool _open = false;
  List<Map<String, dynamic>>? _tickets; // loaded the first time the card is opened
  String? _error;

  Future<void> _loadTickets() async {
    setState(() => _error = null);
    try {
      final res = await ApiClient.instance.get('/tickets', query: {
        'assignedTo': widget.employee['id'].toString(),
        'status': 'active',
        'sort': 'priority',
        'limit': '30',
      });
      if (mounted) setState(() => _tickets = List<Map<String, dynamic>>.from(res['tickets'] as List));
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  void _toggle() {
    setState(() => _open = !_open);
    if (_open) _loadTickets(); // fresh every time it opens
  }

  Future<void> _openTicket(String id) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => TicketDetailScreen(ticketId: id)));
    if (mounted) _loadTickets();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final employee = widget.employee;
    final blocked = employee['status'] == 'blocked';
    final isAdmin = employee['role'] == 'admin';
    final face = (employee['face'] as Map?) ?? {};
    final status = widget.today?['status'] as String?;
    final inAt = widget.today?['checkIn'] as String?;

    // The word on the right: Present / Absent / On leave / Half day / …
    final (String word, Color color) = blocked
        ? ('Blocked', theme.colorScheme.error)
        : isAdmin
            ? ('Admin', theme.colorScheme.primary)
            : status == null
                ? ('—', theme.colorScheme.outline)
                : (status == 'not_checked_in' ? 'Absent' : DayStatus.label(status), DayStatus.color(status));

    final details = [
      if (inAt != null && !blocked) 'In at $inAt',
      if ((employee['phone'] as String?)?.isNotEmpty == true) employee['phone'] as String,
    ].join(' · ');

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      clipBehavior: Clip.antiAlias,
      child: Column(children: [
        InkWell(
          onTap: widget.onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
            child: Row(children: [
              PersonAvatar(
                name: employee['name'] as String,
                photoUrl: employee['photoUrl'] as String?,
                dotColor: blocked || isAdmin ? null : DayStatus.color(status),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Flexible(
                      child: Text(employee['name'] as String,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 16, decoration: blocked ? TextDecoration.lineThrough : null, fontWeight: FontWeight.w600)),
                    ),
                    if (face['status'] == 'pending') ...[
                      const SizedBox(width: 6),
                      Pill('Face', color: theme.colorScheme.tertiary),
                    ],
                  ]),
                  const SizedBox(height: 4),
                  Row(children: [
                    Pill(word, color: color),
                    if (details.isNotEmpty) ...[
                      const SizedBox(width: 8),
                      Expanded(child: Text(details, style: theme.textTheme.bodySmall, maxLines: 1, overflow: TextOverflow.ellipsis)),
                    ],
                  ]),
                ]),
              ),
              // Drop arrow: shows their open tickets under the card.
              IconButton(
                tooltip: _open ? 'Hide tickets' : 'Show tickets',
                onPressed: _toggle,
                icon: AnimatedRotation(
                  turns: _open ? 0.5 : 0,
                  duration: const Duration(milliseconds: 200),
                  child: const Icon(Icons.keyboard_arrow_down, size: 28),
                ),
              ),
            ]),
          ),
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 200),
          alignment: Alignment.topCenter,
          child: _open ? _ticketsPanel(theme) : const SizedBox(width: double.infinity),
        ),
      ]),
    );
  }

  Widget _ticketsPanel(ThemeData theme) {
    Widget body;
    if (_error != null) {
      body = ListTile(dense: true, title: Text(_error!), trailing: TextButton(onPressed: _loadTickets, child: const Text('Retry')));
    } else if (_tickets == null) {
      body = const Padding(padding: EdgeInsets.all(14), child: Center(child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2))));
    } else if (_tickets!.isEmpty) {
      body = Padding(padding: const EdgeInsets.all(14), child: Text('No open tickets', style: theme.textTheme.bodySmall));
    } else {
      body = Column(children: [for (final t in _tickets!) _miniTicket(theme, t)]);
    }
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(border: Border(top: BorderSide(color: theme.dividerColor))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 2),
          child: Text(_tickets == null ? 'Open tickets' : 'Open tickets (${_tickets!.length})',
              style: theme.textTheme.labelMedium?.copyWith(color: theme.colorScheme.outline)),
        ),
        body,
        const SizedBox(height: 6),
      ]),
    );
  }

  Widget _miniTicket(ThemeData theme, Map<String, dynamic> t) {
    final priority = t['priority'] as String?;
    final overdue = t['isOverdue'] == true;
    final pending = ((t['pendingAccept'] as List?) ?? const []).map((p) => (p is Map ? p['id'] : p).toString());
    final notAccepted = pending.contains(widget.employee['id'].toString());
    final sub = [
      TicketUi.statusLabel(t['status'] as String?),
      if (t['dueAt'] != null) TicketUi.dueText(t['dueAt'] as String?, overdue: overdue),
      if (notAccepted) 'Not accepted',
    ].join(' · ');
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 4, 10, 0),
      child: Material(
        color: TicketUi.priorityBg(priority),
        borderRadius: BorderRadius.circular(10),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => _openTicket(t['id'].toString()),
          child: Container(
            decoration: BoxDecoration(border: Border(left: BorderSide(color: TicketUi.priorityColor(priority), width: 4))),
            padding: const EdgeInsets.fromLTRB(10, 8, 6, 8),
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${t['code'] ?? ''}  ${t['title'] ?? ''}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600)),
                  const SizedBox(height: 2),
                  Text(sub,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(color: overdue ? theme.colorScheme.error : null)),
                ]),
              ),
              Pill(TicketUi.priorityLabel(priority), color: TicketUi.priorityColor(priority)),
              Icon(Icons.chevron_right, color: theme.colorScheme.outline),
            ]),
          ),
        ),
      ),
    );
  }
}
