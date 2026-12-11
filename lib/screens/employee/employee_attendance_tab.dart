import 'package:flutter/material.dart';

import '../../core/api_client.dart';
import '../../core/status.dart';
import '../../widgets/ui.dart';
import '../common/attendance_calendar_view.dart';
import 'leave_request_screen.dart';

/// Employee "Attendance" tab: my calendar, plus my leave requests underneath.
class EmployeeAttendanceTab extends StatefulWidget {
  const EmployeeAttendanceTab({super.key});

  @override
  State<EmployeeAttendanceTab> createState() => _EmployeeAttendanceTabState();
}

class _EmployeeAttendanceTabState extends State<EmployeeAttendanceTab> {
  final _calendarKey = GlobalKey<AttendanceCalendarViewState>();
  final _leavesKey = GlobalKey<_MyLeavesState>();

  Future<void> _requestLeave() async {
    final sent = await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => const LeaveRequestScreen()));
    if (sent == true) {
      _leavesKey.currentState?.reload();
      _calendarKey.currentState?.reload();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _requestLeave,
        icon: const Icon(Icons.beach_access_outlined),
        label: const Text('Request leave'),
      ),
      body: AttendanceCalendarView(
        key: _calendarKey,
        footer: Padding(padding: const EdgeInsets.only(bottom: 80), child: _MyLeaves(key: _leavesKey)),
      ),
    );
  }
}

/// My recent leave requests, with Cancel for pending ones.
class _MyLeaves extends StatefulWidget {
  const _MyLeaves({super.key});

  @override
  State<_MyLeaves> createState() => _MyLeavesState();
}

class _MyLeavesState extends State<_MyLeaves> {
  List<Map<String, dynamic>> _leaves = [];
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    reload();
  }

  Future<void> reload() async {
    try {
      final res = await ApiClient.instance.get('/leaves/me');
      setState(() {
        _leaves = List<Map<String, dynamic>>.from(res['leaves'] as List).take(10).toList();
        _loaded = true;
      });
    } catch (_) {
      if (mounted) setState(() => _loaded = true);
    }
  }

  Future<void> _cancel(Map<String, dynamic> l) async {
    if (!await confirm(context, title: 'Cancel this request?', message: 'Leave ${_range(l)} will be withdrawn.', confirmText: 'Withdraw')) return;
    try {
      await ApiClient.instance.delete('/leaves/${l['id']}');
      if (mounted) showMessage(context, 'Request cancelled');
      reload();
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  static String _range(Map<String, dynamic> l) => l['from'] == l['to'] ? '${l['from']}' : '${l['from']} → ${l['to']}';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 12, 4, 6),
        child: Text('My leave requests', style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600)),
      ),
      if (!_loaded)
        const Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator()))
      else if (_leaves.isEmpty)
        const Card(child: ListTile(title: Text('No leave requests yet')))
      else
        Card(
          child: Column(children: [
            for (final l in _leaves)
              ListTile(
                leading: Icon(Icons.beach_access_outlined, color: DayStatus.color('leave')),
                title: Text('${_range(l)}${l['type'] == 'half' ? ' (half day)' : ''}'),
                subtitle: Text([l['reason'], if (l['adminNote'] != null) 'Admin: ${l['adminNote']}'].join('\n')),
                isThreeLine: l['adminNote'] != null,
                trailing: l['status'] == 'pending'
                    ? TextButton(onPressed: () => _cancel(l), child: const Text('Cancel'))
                    : _StatusChip(status: l['status'] as String),
              ),
          ]),
        ),
    ]);
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.status});
  final String status;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final (Color bg, String text) = switch (status) {
      'approved' => (Colors.green.withValues(alpha: 0.15), 'Approved'),
      'rejected' => (scheme.errorContainer, 'Rejected'),
      'cancelled' => (scheme.surfaceContainerHighest, 'Cancelled'),
      _ => (scheme.tertiaryContainer, 'Pending'),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(8)),
      child: Text(text, style: const TextStyle(fontSize: 12)),
    );
  }
}
