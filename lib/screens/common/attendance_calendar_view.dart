import 'package:flutter/material.dart';

import '../../core/api_client.dart';
import '../../widgets/month_calendar.dart';
import '../../widgets/ui.dart';
import 'day_detail_screen.dart';

/// Calendar + month totals. Tapping a day opens its detail.
/// [employeeId] null = my own attendance; set = admin viewing an employee.
/// [footer] is shown under the calendar (the employee's leave section).
class AttendanceCalendarView extends StatefulWidget {
  const AttendanceCalendarView({super.key, this.employeeId, this.employeeName, this.footer});
  final String? employeeId;
  final String? employeeName;
  final Widget? footer;

  @override
  State<AttendanceCalendarView> createState() => AttendanceCalendarViewState();
}

/// Public so a parent can call reload() (e.g. after a leave request).
class AttendanceCalendarViewState extends State<AttendanceCalendarView> {
  String? _month; // null until the first load tells us the current month
  Map<String, dynamic>? _data;
  String? _error;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    reload();
  }

  Future<void> reload() async {
    setState(() => _loading = true);
    final path = widget.employeeId == null ? '/attendance/me' : '/employees/${widget.employeeId}/attendance';
    try {
      final res = await ApiClient.instance.get(path, query: {if (_month != null) 'month': _month});
      setState(() {
        _data = res;
        _month = res['month'] as String;
        _error = null;
      });
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    }
    if (mounted) setState(() => _loading = false);
  }

  void _goMonth(int delta) {
    _month = shiftMonth(_month!, delta);
    reload();
  }

  Future<void> _openDay(Map<String, dynamic> day) async {
    final changed = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => DayDetailScreen(date: day['date'] as String, employeeId: widget.employeeId, employeeName: widget.employeeName),
      ),
    );
    if (changed == true) reload();
  }

  @override
  Widget build(BuildContext context) {
    if (_data == null) {
      return _error == null ? const Center(child: CircularProgressIndicator()) : RetryView(message: _error!, onRetry: reload);
    }
    final d = _data!;
    final today = d['today'] as String;
    final isCurrentMonth = today.startsWith(_month!);

    return RefreshIndicator(
      onRefresh: reload,
      child: ListView(padding: const EdgeInsets.all(12), children: [
        if (_loading) const LinearProgressIndicator(minHeight: 2) else const SizedBox(height: 2),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: MonthCalendar(
              month: _month!,
              days: List<Map<String, dynamic>>.from(d['days'] as List),
              today: today,
              onPrevMonth: () => _goMonth(-1),
              // Allow one month ahead (to see upcoming leave/holidays), no further.
              onNextMonth: _month!.compareTo(shiftMonth(today.substring(0, 7), 1)) < 0 ? () => _goMonth(1) : null,
              onDayTap: _openDay,
            ),
          ),
        ),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: MonthSummary(summary: Map<String, dynamic>.from(d['summary'] as Map)),
          ),
        ),
        if (!isCurrentMonth)
          TextButton(
            onPressed: () {
              _month = today.substring(0, 7);
              reload();
            },
            child: const Text('Back to this month'),
          ),
        if (widget.footer != null) widget.footer!,
      ]),
    );
  }
}
