import 'package:flutter/material.dart';

import '../../core/api_client.dart';
import '../../core/status.dart';
import '../../widgets/ui.dart';
import 'employee_profile_screen.dart';

/// Admin: the people behind one of the "Today" numbers on Home
/// (e.g. who is late today). Tap a person to open their profile.
class TodayListScreen extends StatefulWidget {
  const TodayListScreen({super.key, required this.title, required this.statuses});
  final String title;
  final Set<String> statuses; // e.g. {'late'}

  @override
  State<TodayListScreen> createState() => _TodayListScreenState();
}

class _TodayListScreenState extends State<TodayListScreen> {
  List<Map<String, dynamic>>? _rows;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final res = await ApiClient.instance.get('/attendance/today');
      setState(() {
        _rows = [
          for (final r in res['employees'] as List)
            if (widget.statuses.contains((r as Map)['status'])) Map<String, dynamic>.from(r),
        ];
        _error = null;
      });
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final rows = _rows;
    return Scaffold(
      appBar: AppBar(title: Text(rows == null ? widget.title : '${widget.title} (${rows.length})')),
      body: rows == null
          ? (_error != null ? PullToRefresh(onRefresh: _load, child: RetryView(message: _error!, onRetry: _load)) : const Center(child: CircularProgressIndicator()))
          : rows.isEmpty
              ? PullToRefresh(onRefresh: _load, child: const Text('Nobody here right now.'))
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(padding: const EdgeInsets.all(16), children: [
                    for (final r in rows)
                      Card(
                        margin: const EdgeInsets.only(bottom: 8),
                        child: ListTile(
                          leading: PersonAvatar(
                            name: (r['employee'] as Map)['name'] as String,
                            photoUrl: (r['employee'] as Map)['photoUrl'] as String?,
                            dotColor: DayStatus.color(r['status'] as String?),
                          ),
                          title: Text((r['employee'] as Map)['name'] as String, style: const TextStyle(fontWeight: FontWeight.w500)),
                          subtitle: Text([
                            DayStatus.label(r['status'] as String?),
                            if (r['checkIn'] != null) 'in ${r['checkIn']}',
                            if (r['checkOut'] != null) 'out ${r['checkOut']}',
                            if ((r['employee'] as Map)['department'] != null) (r['employee'] as Map)['department'] as String,
                          ].join(' · ')),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () async {
                            await Navigator.push(
                              context,
                              MaterialPageRoute(builder: (_) => EmployeeProfileScreen(employeeId: (r['employee'] as Map)['id'].toString())),
                            );
                            _load();
                          },
                        ),
                      ),
                  ]),
                ),
    );
  }
}
