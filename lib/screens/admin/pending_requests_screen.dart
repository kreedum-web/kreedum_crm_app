import 'package:flutter/material.dart';

import '../../core/api_client.dart';
import '../../models/app_user.dart';
import '../../widgets/ui.dart';
import 'employee_profile_screen.dart';

/// Admin: everything waiting for approval in one list.
/// (Leave requests join this screen in the leave update.)
class PendingRequestsScreen extends StatefulWidget {
  const PendingRequestsScreen({super.key});

  @override
  State<PendingRequestsScreen> createState() => _PendingRequestsScreenState();
}

class _PendingRequestsScreenState extends State<PendingRequestsScreen> {
  List<Map<String, dynamic>> _faces = [];
  List<Map<String, dynamic>> _weeklyOff = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await Future.wait([
        ApiClient.instance.get('/employees/requests/faces'),
        ApiClient.instance.get('/employees/requests/weekly-off'),
      ]);
      setState(() {
        _faces = List<Map<String, dynamic>>.from(r[0]['employees'] as List);
        _weeklyOff = List<Map<String, dynamic>>.from(r[1]['employees'] as List);
        _error = null;
      });
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _act(String path, String done) async {
    try {
      await ApiClient.instance.post(path);
      if (mounted) showMessage(context, done);
      _load();
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  Future<void> _openProfile(String id) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => EmployeeProfileScreen(employeeId: id)));
    _load();
  }

  @override
  Widget build(BuildContext context) {
    Widget body;
    if (_loading) {
      body = const Center(child: CircularProgressIndicator());
    } else if (_error != null) {
      body = RetryView(message: _error!, onRetry: _load);
    } else if (_faces.isEmpty && _weeklyOff.isEmpty) {
      body = const Center(child: Text('Nothing waiting. All caught up.'));
    } else {
      body = RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.all(16), children: [
          if (_faces.isNotEmpty) ...[
            Text('Face registrations', style: Theme.of(context).textTheme.titleSmall),
            const SizedBox(height: 6),
            for (final e in _faces)
              Card(
                child: ListTile(
                  leading: PersonAvatar(name: e['name'] as String, photoUrl: (e['face'] as Map?)?['photoUrl'] as String?, radius: 26),
                  title: Text(e['name'] as String),
                  subtitle: const Text('Tap to see the photo and approve'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => _openProfile(e['id'].toString()),
                ),
              ),
            const SizedBox(height: 16),
          ],
          if (_weeklyOff.isNotEmpty) ...[
            Text('Weekly off changes', style: Theme.of(context).textTheme.titleSmall),
            const SizedBox(height: 6),
            for (final e in _weeklyOff) _weeklyOffCard(e),
          ],
        ]),
      );
    }
    return Scaffold(appBar: AppBar(title: const Text('Waiting for approval')), body: body);
  }

  Widget _weeklyOffCard(Map<String, dynamic> e) {
    final w = e['weeklyOff'] as Map;
    final id = e['id'].toString();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(e['name'] as String, style: const TextStyle(fontWeight: FontWeight.w600)),
          Text('${w['day'] == null ? 'Not set' : weekDays[w['day'] as int]} → ${weekDays[w['requestedDay'] as int]}'),
          const SizedBox(height: 8),
          Row(children: [
            OutlinedButton(onPressed: () => _act('/employees/$id/weekly-off/reject', 'Rejected'), child: const Text('Reject')),
            const SizedBox(width: 8),
            FilledButton(onPressed: () => _act('/employees/$id/weekly-off/approve', 'Approved'), child: const Text('Approve')),
          ]),
        ]),
      ),
    );
  }
}
