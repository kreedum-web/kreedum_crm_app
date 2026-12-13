import 'package:flutter/material.dart';

import '../../core/api_client.dart';
import '../../core/theme.dart';
import '../tickets/tickets_list.dart';
import 'pending_requests_screen.dart';

/// Admin Home: today's attendance at a glance, things waiting for approval,
/// and ticket numbers. Data from GET /api/dashboard.
class AdminHomeTab extends StatefulWidget {
  const AdminHomeTab({super.key});

  @override
  State<AdminHomeTab> createState() => _AdminHomeTabState();
}

class _AdminHomeTabState extends State<AdminHomeTab> {
  Map<String, dynamic>? _data;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final res = await ApiClient.instance.get('/dashboard');
      setState(() {
        _data = res;
        _error = null;
      });
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    }
  }

  Future<void> _openTickets(String filter, String title) async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => Scaffold(appBar: AppBar(title: Text(title)), body: TicketsList(initialFilter: filter))),
    );
    _load();
  }

  Future<void> _openPending() async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => const PendingRequestsScreen()));
    _load();
  }

  @override
  Widget build(BuildContext context) {
    if (_data == null) {
      return Center(
        child: _error == null
            ? const CircularProgressIndicator()
            : Column(mainAxisSize: MainAxisSize.min, children: [
                Text(_error!, textAlign: TextAlign.center),
                const SizedBox(height: 12),
                OutlinedButton(onPressed: _load, child: const Text('Try again')),
              ]),
      );
    }

    final today = _data!['today'] as Map<String, dynamic>;
    final counts = Map<String, dynamic>.from(today['counts'] as Map);
    final pending = _data!['pending'] as Map<String, dynamic>;
    final tickets = _data!['tickets'] as Map<String, dynamic>;
    int c(String k) => (counts[k] as int?) ?? 0;
    final theme = Theme.of(context);

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('Today', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
          if (today['holidayName'] != null)
            Padding(padding: const EdgeInsets.only(top: 4), child: Text('Holiday: ${today['holidayName']}')),
          const SizedBox(height: 8),
          GridView.count(
            crossAxisCount: 3,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
            childAspectRatio: 1.25,
            children: [
              _Stat(label: 'Present', value: c('present'), color: AppTheme.present),
              _Stat(label: 'Late', value: c('late'), color: AppTheme.late),
              _Stat(label: 'Half day', value: c('half_day'), color: AppTheme.halfDay),
              _Stat(label: 'Not in yet', value: c('not_checked_in'), color: AppTheme.absent),
              _Stat(label: 'On leave', value: c('leave'), color: AppTheme.leave),
              _Stat(label: 'Off', value: c('weekly_off') + c('holiday'), color: AppTheme.off),
            ],
          ),
          const SizedBox(height: 20),
          Text('Waiting for you', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          Card(
            child: Column(children: [
              _Row(icon: Icons.beach_access_outlined, label: 'Leave requests', value: pending['leaves'] as int, onTap: _openPending),
              _Row(icon: Icons.face_retouching_natural, label: 'Face registrations', value: pending['faces'] as int, onTap: _openPending),
              _Row(icon: Icons.event_repeat, label: 'Weekly off changes', value: pending['weeklyOff'] as int, onTap: _openPending),
              _Row(icon: Icons.verified_user_outlined, label: 'Tickets to approve', value: (pending['ticketApprovals'] as int?) ?? 0, onTap: () => _openTickets('approval', 'Tickets to approve')),
              _Row(icon: Icons.rate_review_outlined, label: 'Work to review', value: (pending['ticketReviews'] as int?) ?? 0, onTap: () => _openTickets('review', 'Work to review')),
            ]),
          ),
          const SizedBox(height: 20),
          Text('Tickets', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          Card(
            child: Column(children: [
              _Row(icon: Icons.warning_amber_rounded, label: 'Overdue', value: tickets['overdue'] as int, alert: true),
              _Row(icon: Icons.today_outlined, label: 'Due today', value: tickets['dueToday'] as int),
              _Row(icon: Icons.pending_actions_outlined, label: 'Open (all active)', value: tickets['active'] as int),
              _Row(icon: Icons.task_alt, label: 'Completed (last 7 days)', value: (tickets['doneLast7Days'] as int?) ?? 0),
            ]),
          ),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value, required this.color});
  final String label;
  final int value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border(left: BorderSide(color: color, width: 4))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
        Text('$value', style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w600)),
        Text(label, style: Theme.of(context).textTheme.bodySmall),
      ]),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.icon, required this.label, required this.value, this.alert = false, this.onTap});
  final IconData icon;
  final String label;
  final int value;
  final bool alert;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final highlight = alert && value > 0;
    return ListTile(
      onTap: onTap,
      leading: Icon(icon, color: highlight ? scheme.error : null),
      title: Text(label),
      trailing: Text('$value',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: highlight ? scheme.error : null)),
    );
  }
}
