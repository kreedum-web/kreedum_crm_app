import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../core/api_client.dart';
import '../../core/status.dart';
import '../../services/face_service.dart';
import '../../state/auth_provider.dart';
import '../../widgets/ui.dart';
import '../common/library_screen.dart';
import '../tickets/tickets_list.dart';
import 'face_register_screen.dart';
import 'punch_screen.dart';

/// Employee Home: today's status and the big Check in / Check out button.
/// Data from GET /api/attendance/me/today.
class EmployeeHomeTab extends StatefulWidget {
  const EmployeeHomeTab({super.key});

  @override
  State<EmployeeHomeTab> createState() => _EmployeeHomeTabState();
}

class _EmployeeHomeTabState extends State<EmployeeHomeTab> with WidgetsBindingObserver {
  Map<String, dynamic>? _data;
  Map<String, dynamic>? _tickets; // ticket counts for the "My work" card
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// Reload when the app comes back to the screen (e.g. admin just approved the face).
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _load();
  }

  Future<void> _load() async {
    final auth = context.read<AuthProvider>();
    try {
      final res = await ApiClient.instance.get('/attendance/me/today');
      if (!mounted) return;
      setState(() {
        _data = res;
        _error = null;
      });
      if (res['faceStatus'] == 'approved') FaceService.instance.warmUp(); // faster check-in later
      ApiClient.instance.get('/tickets/summary').then((t) {
        if (mounted) setState(() => _tickets = Map<String, dynamic>.from(t['summary'] as Map));
      }).catchError((_) {});
      if (res['faceStatus'] != auth.user?.faceStatus) auth.refreshMe(); // keep Me tab in sync
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _punch(bool checkIn) async {
    await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => PunchScreen(checkIn: checkIn)));
    _load();
  }

  Future<void> _register() async {
    await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => const FaceRegisterScreen()));
    _load();
  }

  @override
  Widget build(BuildContext context) {
    if (_data == null) {
      return _error == null ? const Center(child: CircularProgressIndicator()) : RetryView(message: _error!, onRetry: _load);
    }

    final user = context.watch<AuthProvider>().user!;
    final theme = Theme.of(context);
    final d = _data!;
    final today = d['today'] as Map<String, dynamic>;
    final faceStatus = d['faceStatus'] as String? ?? 'none';
    final rules = d['rules'] as Map<String, dynamic>;
    final status = today['status'] as String?;
    final checkIn = (today['checkIn'] as Map?)?['localTime'] as String?;
    final checkOut = (today['checkOut'] as Map?)?['localTime'] as String?;
    final canIn = d['canCheckIn'] == true;
    final canOut = d['canCheckOut'] == true;

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(padding: const EdgeInsets.all(16), children: [
        Text('Hi ${user.name.split(' ').first}', style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w600)),
        Text(DateFormat('EEEE, d MMMM').format(DateTime.now()), style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.outline)),
        const SizedBox(height: 16),

        // Face registration state
        if (faceStatus == 'none' || faceStatus == 'rejected')
          Card(
            color: theme.colorScheme.tertiaryContainer,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text(faceStatus == 'rejected' ? 'Your face photo was rejected' : 'Register your face first',
                    style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
                const SizedBox(height: 6),
                Text(faceStatus == 'rejected'
                    ? 'Please register again with a clear photo.'
                    : 'You need this once, before your first check-in. It takes about a minute.'),
                const SizedBox(height: 12),
                FilledButton.icon(onPressed: _register, icon: const Icon(Icons.face_retouching_natural), label: const Text('Register face')),
              ]),
            ),
          ),
        if (faceStatus == 'pending')
          const Card(
            child: ListTile(
              leading: Icon(Icons.hourglass_top),
              title: Text('Face waiting for admin approval'),
              subtitle: Text('You can check in once your admin approves it. Pull down to refresh.'),
            ),
          ),

        // Today card
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                CircleAvatar(radius: 7, backgroundColor: DayStatus.color(status)),
                const SizedBox(width: 8),
                Text(DayStatus.label(status), style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
                if (today['holidayName'] != null) ...[const SizedBox(width: 8), Text('(${today['holidayName']})')],
              ]),
              const SizedBox(height: 12),
              Row(children: [
                Expanded(child: _Time(label: 'Check in', value: checkIn)),
                Expanded(child: _Time(label: 'Check out', value: checkOut)),
                Expanded(child: _Time(label: 'Worked', value: today['workedMinutes'] == null ? null : formatMinutes(today['workedMinutes'] as int))),
              ]),
            ]),
          ),
        ),
        const SizedBox(height: 16),

        // The big button
        if (canIn) ...[
          SizedBox(
            height: 64,
            child: FilledButton.icon(
              onPressed: () => _punch(true),
              icon: const Icon(Icons.login, size: 28),
              label: const Text('Check in', style: TextStyle(fontSize: 20)),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'If you check in now (${d['localTime']}) you will be marked: ${DayStatus.label(d['statusIfCheckInNow'] as String?)}',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall,
          ),
        ] else if (canOut)
          SizedBox(
            height: 64,
            child: FilledButton.tonalIcon(
              onPressed: () => _punch(false),
              icon: const Icon(Icons.logout, size: 28),
              label: const Text('Check out', style: TextStyle(fontSize: 20)),
            ),
          )
        else if (checkIn != null && checkOut != null)
          const Card(child: ListTile(leading: Icon(Icons.check_circle, color: Colors.green), title: Text("You're done for today"))),

        if (_tickets != null && ((_tickets!['toAccept'] as int?) ?? 0) > 0) ...[
          const SizedBox(height: 16),
          Card(
            color: theme.colorScheme.errorContainer,
            child: ListTile(
              leading: Icon(Icons.alarm, color: theme.colorScheme.error),
              title: Text('${_tickets!['toAccept']} new task${_tickets!['toAccept'] == 1 ? '' : 's'} to accept',
                  style: const TextStyle(fontWeight: FontWeight.w600)),
              subtitle: const Text('The alarm rings until you accept'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () async {
                await Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => Scaffold(appBar: AppBar(title: const Text('Tasks to accept')), body: const TicketsList(initialFilter: 'to_accept')),
                  ),
                );
                _load();
              },
            ),
          ),
        ],
        if (_tickets != null && (_tickets!['active'] as int) > 0) ...[
          const SizedBox(height: 16),
          Card(
            child: ListTile(
              leading: Icon(Icons.confirmation_number_outlined,
                  color: (_tickets!['overdue'] as int) > 0 ? theme.colorScheme.error : theme.colorScheme.primary),
              title: Text('${_tickets!['active']} open ticket${_tickets!['active'] == 1 ? '' : 's'}'),
              subtitle: Text([
                if ((_tickets!['overdue'] as int) > 0) '${_tickets!['overdue']} overdue',
                if ((_tickets!['dueToday'] as int) > 0) '${_tickets!['dueToday']} due today',
                if ((_tickets!['followUpsDue'] as int) > 0) '${_tickets!['followUpsDue']} follow-ups due',
              ].join(' · ').ifEmptyThen('Tap to see your work')),
              trailing: const Icon(Icons.chevron_right),
              onTap: () async {
                await Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => Scaffold(appBar: AppBar(title: const Text('My tickets')), body: const TicketsList())),
                );
                _load();
              },
            ),
          ),
        ],
        const SizedBox(height: 16),
        Card(
          child: ListTile(
            leading: Icon(Icons.collections_bookmark_outlined, color: theme.colorScheme.primary),
            title: const Text('Quick links & files'),
            subtitle: const Text('Payment QR, catalogues, links to share with customers'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const LibraryScreen())),
          ),
        ),
        const SizedBox(height: 24),
        Text('Rules', style: theme.textTheme.titleSmall),
        const SizedBox(height: 4),
        Text('Shift starts ${rules['shiftStart']} · on time until ${rules['lateAfter']} · '
            'late until ${rules['halfDayAfter']} · after that half day',
            style: theme.textTheme.bodySmall),
      ]),
    );
  }
}

class _Time extends StatelessWidget {
  const _Time({required this.label, required this.value});
  final String label;
  final String? value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(label, style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.outline)),
      Text(value ?? '--:--', style: theme.textTheme.titleLarge),
    ]);
  }
}

extension on String {
  String ifEmptyThen(String fallback) => isEmpty ? fallback : this;
}
