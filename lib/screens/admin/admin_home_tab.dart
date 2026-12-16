import 'package:flutter/material.dart';

import '../../core/api_client.dart';
import '../../core/theme.dart';
import '../tickets/tickets_list.dart';
import 'pending_requests_screen.dart';
import 'today_list_screen.dart';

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

  // Who is present / late / … today.
  Future<void> _openToday(String title, Set<String> statuses) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => TodayListScreen(title: title, statuses: statuses)));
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
    final waitingTotal = [pending['leaves'], pending['faces'], pending['weeklyOff'], pending['ticketApprovals'], pending['ticketReviews']]
        .fold<int>(0, (sum, v) => sum + ((v as int?) ?? 0));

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
              _Stat(label: 'Present', value: c('present'), color: AppTheme.present, onTap: () => _openToday('Present today', {'present'})),
              _Stat(label: 'Late', value: c('late'), color: AppTheme.late, onTap: () => _openToday('Late today', {'late'})),
              _Stat(label: 'Half day', value: c('half_day'), color: AppTheme.halfDay, onTap: () => _openToday('Half day today', {'half_day'})),
              _Stat(label: 'Not in yet', value: c('not_checked_in'), color: AppTheme.absent, onTap: () => _openToday('Not checked in yet', {'not_checked_in', 'absent'})),
              _Stat(label: 'On leave', value: c('leave'), color: AppTheme.leave, onTap: () => _openToday('On leave today', {'leave'})),
              _Stat(label: 'Off', value: c('weekly_off') + c('holiday'), color: AppTheme.off, onTap: () => _openToday('Off today', {'weekly_off', 'holiday'})),
            ],
          ),
          const SizedBox(height: 20),
          Row(children: [
            Text('Waiting for you', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
            const SizedBox(width: 8),
            if (waitingTotal > 0) Badge(label: Text('$waitingTotal'), backgroundColor: theme.colorScheme.error),
          ]),
          const SizedBox(height: 8),
          Card(
            child: Column(children: [
              _Row(icon: Icons.beach_access_outlined, label: 'Leave requests', badge: true, value: pending['leaves'] as int, onTap: _openPending),
              _Row(icon: Icons.face_retouching_natural, label: 'Face registrations', badge: true, value: pending['faces'] as int, onTap: _openPending),
              _Row(icon: Icons.event_repeat, label: 'Weekly off changes', badge: true, value: pending['weeklyOff'] as int, onTap: _openPending),
              _Row(icon: Icons.verified_user_outlined, label: 'Tickets to approve', badge: true, value: (pending['ticketApprovals'] as int?) ?? 0, onTap: () => _openTickets('approval', 'Tickets to approve')),
              _Row(icon: Icons.rate_review_outlined, label: 'Work to review', badge: true, value: (pending['ticketReviews'] as int?) ?? 0, onTap: () => _openTickets('review', 'Work to review')),
            ]),
          ),
          const SizedBox(height: 20),
          Text('Tickets', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          Card(
            child: Column(children: [
              _Row(icon: Icons.warning_amber_rounded, label: 'Overdue', value: tickets['overdue'] as int, alert: true, onTap: () => _openTickets('overdue', 'Overdue tickets')),
              _Row(icon: Icons.today_outlined, label: 'Due today', value: tickets['dueToday'] as int, onTap: () => _openTickets('due_today', 'Due today')),
              _Row(icon: Icons.hourglass_top, label: 'Not accepted yet', badge: true, value: (tickets['toAccept'] as int?) ?? 0, onTap: () => _openTickets('to_accept', 'Not accepted yet')),
              _Row(icon: Icons.pending_actions_outlined, label: 'Open (all active)', value: tickets['active'] as int, onTap: () => _openTickets('active', 'Open tickets')),
              _Row(icon: Icons.task_alt, label: 'Completed (last 7 days)', value: (tickets['doneLast7Days'] as int?) ?? 0, onTap: () => _openTickets('completed', 'Completed tickets')),
            ]),
          ),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value, required this.color, this.onTap});
  final String label;
  final int value;
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(border: Border(left: BorderSide(color: color, width: 4))),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
            Row(children: [
              Text('$value', style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w600)),
              const Spacer(),
              if (onTap != null) Icon(Icons.chevron_right, size: 18, color: Theme.of(context).colorScheme.outline),
            ]),
            Text(label, style: Theme.of(context).textTheme.bodySmall),
          ]),
        ),
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.icon, required this.label, required this.value, this.alert = false, this.badge = false, this.onTap});
  final IconData icon;
  final String label;
  final int value;
  final bool alert;
  final bool badge; // pending work: red count badge when there is any
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final waiting = (badge || alert) && value > 0;
    return ListTile(
      onTap: onTap,
      leading: Badge(
        isLabelVisible: waiting,
        label: Text(value > 99 ? '99+' : '$value'),
        child: Icon(icon, color: waiting ? scheme.error : null),
      ),
      title: Text(label, style: TextStyle(fontWeight: waiting ? FontWeight.w600 : null)),
      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
        if (waiting)
          Container(
            constraints: const BoxConstraints(minWidth: 26),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(color: scheme.error, borderRadius: BorderRadius.circular(20)),
            child: Text('$value', textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
          )
        else
          Text('$value', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: scheme.outline)),
        if (onTap != null) ...[const SizedBox(width: 4), Icon(Icons.chevron_right, color: scheme.outline)],
      ]),
    );
  }
}
