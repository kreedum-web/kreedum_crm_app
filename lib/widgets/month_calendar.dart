import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../core/status.dart';
import '../state/auth_provider.dart';

/// Month calendar with a coloured dot under each day (green present, red absent…).
/// [days] is the `days` list from the backend's month endpoint.
/// Used for the employee's own calendar and the admin's view of an employee.
class MonthCalendar extends StatelessWidget {
  const MonthCalendar({
    super.key,
    required this.month,
    required this.days,
    required this.today,
    required this.onPrevMonth,
    required this.onNextMonth,
    required this.onDayTap,
  });

  final String month; // '2026-12'
  final List<Map<String, dynamic>> days;
  final String today; // '2026-12-11'
  final VoidCallback onPrevMonth;
  final VoidCallback? onNextMonth; // null = can't go to the future
  final void Function(Map<String, dynamic> day) onDayTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final first = DateTime.parse('$month-01');
    // Monday-first grid: how many empty boxes before the 1st.
    final leading = (first.weekday + 6) % 7; // DateTime.weekday: Mon=1 … Sun=7

    return Column(children: [
      Row(children: [
        IconButton(onPressed: onPrevMonth, icon: const Icon(Icons.chevron_left)),
        Expanded(
          child: Text(DateFormat('MMMM yyyy').format(first),
              textAlign: TextAlign.center, style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
        ),
        IconButton(onPressed: onNextMonth, icon: const Icon(Icons.chevron_right)),
      ]),
      Row(children: [
        for (final d in const ['M', 'T', 'W', 'T', 'F', 'S', 'S'])
          Expanded(child: Center(child: Text(d, style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.outline)))),
      ]),
      const SizedBox(height: 4),
      GridView.count(
        crossAxisCount: 7,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        childAspectRatio: 0.9,
        children: [
          for (var i = 0; i < leading; i++) const SizedBox.shrink(),
          for (final day in days) _DayCell(day: day, isToday: day['date'] == today, onTap: () => onDayTap(day)),
        ],
      ),
      const SizedBox(height: 8),
      Wrap(spacing: 12, runSpacing: 4, alignment: WrapAlignment.center, children: [
        for (final s in const ['present', 'late', 'half_day', 'absent', 'leave', 'weekly_off'])
          Row(mainAxisSize: MainAxisSize.min, children: [
            CircleAvatar(radius: 4, backgroundColor: DayStatus.color(s)),
            const SizedBox(width: 4),
            Text(s == 'weekly_off' ? 'Off / holiday' : DayStatus.label(s), style: theme.textTheme.bodySmall),
          ]),
      ]),
    ]);
  }
}

class _DayCell extends StatelessWidget {
  const _DayCell({required this.day, required this.isToday, required this.onTap});
  final Map<String, dynamic> day;
  final bool isToday;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final status = day['status'] as String?;
    final number = int.parse((day['date'] as String).substring(8));
    // "Not checked in" only matters today; don't show a red dot for it.
    final dot = status == null || status == 'not_checked_in' ? Colors.transparent : DayStatus.color(status);
    final warn = day['missingCheckOut'] == true;

    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: status == null ? null : onTap,
      child: Container(
        margin: const EdgeInsets.all(2),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          color: isToday ? theme.colorScheme.primaryContainer : null,
        ),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Text('$number',
              style: TextStyle(
                fontWeight: isToday ? FontWeight.w700 : FontWeight.w400,
                color: status == null ? theme.colorScheme.outline : null,
              )),
          const SizedBox(height: 4),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Container(width: 7, height: 7, decoration: BoxDecoration(color: dot, shape: BoxShape.circle)),
            if (warn) ...[
              const SizedBox(width: 2),
              Icon(Icons.priority_high, size: 10, color: theme.colorScheme.error),
            ],
          ]),
        ]),
      ),
    );
  }
}

/// Row of totals under the calendar.
class MonthSummary extends StatelessWidget {
  const MonthSummary({super.key, required this.summary});
  final Map<String, dynamic> summary;

  @override
  Widget build(BuildContext context) {
    Widget chip(String key, String label) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(color: DayStatus.color(key).withValues(alpha: 0.15), borderRadius: BorderRadius.circular(20)),
          child: Text('$label ${summary[key] ?? 0}', style: const TextStyle(fontWeight: FontWeight.w500)),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Wrap(spacing: 8, runSpacing: 8, children: [
        chip('present', 'Present'),
        chip('late', 'Late'),
        chip('half_day', 'Half day'),
        chip('absent', 'Absent'),
        chip('leave', 'Leave'),
      ]),
      const SizedBox(height: 8),
      // Hours worked: admin only.
      if (context.read<AuthProvider>().user?.isAdmin == true)
        Text('Worked ${formatMinutes(summary['workedMinutes'] as int?)} this month'
            '${(summary['missingCheckOut'] as int? ?? 0) > 0 ? ' · forgot check-out ${summary['missingCheckOut']}×' : ''}')
      else if ((summary['missingCheckOut'] as int? ?? 0) > 0)
        Text('Forgot check-out ${summary['missingCheckOut']}× this month'),
    ]);
  }
}

/// '2026-12' -> '2026-11' / '2027-01'
String shiftMonth(String month, int delta) {
  final d = DateTime.parse('$month-01');
  final m = DateTime(d.year, d.month + delta, 1);
  return '${m.year}-${m.month.toString().padLeft(2, '0')}';
}
