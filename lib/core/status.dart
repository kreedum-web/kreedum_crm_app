import 'package:flutter/material.dart';

import 'theme.dart';

/// Attendance day statuses from the backend -> colour + label for the app.
/// Used by the employee list dots, profile, and (later) the calendar.
class DayStatus {
  static Color color(String? status) => switch (status) {
        'present' => AppTheme.present,
        'late' => AppTheme.late,
        'half_day' => AppTheme.halfDay,
        'absent' => AppTheme.absent,
        'not_checked_in' => AppTheme.absent,
        'leave' => AppTheme.leave,
        'weekly_off' || 'holiday' => AppTheme.off,
        _ => Colors.transparent,
      };

  static String label(String? status) => switch (status) {
        'present' => 'Present',
        'late' => 'Late',
        'half_day' => 'Half day',
        'absent' => 'Absent',
        'not_checked_in' => 'Not checked in',
        'leave' => 'On leave',
        'weekly_off' => 'Weekly off',
        'holiday' => 'Holiday',
        _ => '—',
      };
}

/// "510" minutes -> "8h 30m"
String formatMinutes(int? minutes) {
  if (minutes == null || minutes <= 0) return '0h';
  final h = minutes ~/ 60;
  final m = minutes % 60;
  return m == 0 ? '${h}h' : '${h}h ${m}m';
}
