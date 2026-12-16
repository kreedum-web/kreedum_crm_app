import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/status.dart';
import '../../core/ticket_ui.dart';
import '../../state/auth_provider.dart';
import 'notifications_screen.dart';

/// Settings → "Learn the colours": a short guide to every colour in the app.
/// Admins also see the parts only they have (dashboard badges, employee cards).
class ColorGuideScreen extends StatelessWidget {
  const ColorGuideScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final isAdmin = context.read<AuthProvider>().user?.isAdmin == true;
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Learn the colours')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: [
          Text('Colours tell you what needs attention without reading. Here is what each one means.',
              style: theme.textTheme.bodyMedium),

          // 1. Ticket priority
          const _Section(
            icon: Icons.flag_outlined,
            title: 'Ticket priority',
            text: 'The background of every ticket shows how important it is. The ticket list shows the most urgent first: '
                'Urgent → High → Medium → Low. You pick the same colours when you make a ticket.',
          ),
          for (final p in TicketUi.priorities.reversed)
            _TicketSample(priority: p, meaning: switch (p) {
              'urgent' => 'Drop everything, do it now',
              'high' => 'Do it today',
              'low' => 'When you have time',
              _ => 'Normal work',
            }),

          // 2. Ticket status
          const _Section(
            icon: Icons.label_outline,
            title: 'Ticket status',
            text: 'The small coloured label at the top right of a ticket shows where the work is.',
          ),
          for (final s in const ['pending_approval', 'open', 'in_progress', 'waiting', 'done', 'verified', 'rejected', 'cancelled'])
            _Row(
              lead: _Pill(TicketUi.statusLabel(s), TicketUi.statusColor(s)),
              text: switch (s) {
                'pending_approval' => 'Admin has to approve it first',
                'open' => 'New, not started yet',
                'in_progress' => 'Someone is working on it',
                'waiting' => 'Waiting for the customer or someone else',
                'done' => 'Work finished, admin will check it',
                'verified' => 'Checked and closed',
                'rejected' => 'Admin said no',
                _ => 'Stopped, not needed any more',
              },
            ),

          // 3. Other marks on tickets
          const _Section(icon: Icons.info_outline, title: 'Other signs on a ticket'),
          _Row(
            lead: Text('Due 2 Dec', style: TextStyle(color: theme.colorScheme.error, fontWeight: FontWeight.w600)),
            text: 'Red date = overdue. The due time has passed.',
          ),
          _Row(
            lead: const Icon(Icons.hourglass_top, color: Colors.orange),
            text: 'Not accepted: the person has not tapped Accept yet. Their phone keeps ringing until they do.',
          ),
          _Row(
            lead: Icon(Icons.notifications_active_outlined, color: theme.colorScheme.tertiary),
            text: 'Bell = a follow-up reminder is set on this ticket.',
          ),
          const _Row(
            lead: SizedBox(width: 110, child: LinearProgressIndicator(value: 0.6, minHeight: 6)),
            text: 'Checklist progress: how many steps of the ticket are ticked (e.g. 3/5).',
          ),
          const _Row(
            lead: Text('Done in 2d 3h', style: TextStyle(color: Color(0xFF3B8D2F), fontWeight: FontWeight.w600)),
            text: 'On completed tickets: how long it took from creating to completing.',
          ),

          // 4. Attendance
          const _Section(
            icon: Icons.event_available_outlined,
            title: 'Attendance',
            text: 'The dot on a photo and on each calendar day shows the attendance for that day.',
          ),
          for (final s in const ['present', 'late', 'half_day', 'absent', 'leave', 'weekly_off'])
            _Row(
              lead: CircleAvatar(radius: 8, backgroundColor: DayStatus.color(s)),
              text: switch (s) {
                'present' => 'Present: checked in on time',
                'late' => 'Late: checked in after the on-time limit',
                'half_day' => 'Half day: checked in very late',
                'absent' => 'Absent: did not check in',
                'leave' => 'On leave: approved leave',
                _ => 'Weekly off or holiday',
              },
            ),

          // 5. Notifications
          const _Section(
            icon: Icons.notifications_outlined,
            title: 'Notifications',
            text: 'Each kind of notification has its own colour, with a coloured strip on the left. '
                'A tinted background and a dot on the right mean you have not opened it yet.',
          ),
          for (final t in const [
            'ticket_overdue',
            'ticket_assigned',
            'ticket_comment',
            'ticket_mention',
            'ticket_approval',
            'follow_up_due',
            'ticket_status',
            'leave_request',
            'check_in_reminder',
            'face_pending',
            'weekly_off_request',
            'ring',
            'unlock_request',
          ])
            _NotifSample(type: t),

          // 6. Admin only
          if (isAdmin) ...[
            const _Section(
              icon: Icons.admin_panel_settings_outlined,
              title: 'Only for admin',
              text: 'These parts are only in the admin app.',
            ),
            _Row(
              lead: Badge(label: const Text('3'), child: Icon(Icons.beach_access_outlined, color: theme.colorScheme.error)),
              text: 'Dashboard: a red number means work is waiting for you (leave requests, approvals, reviews…). Grey 0 = nothing to do.',
            ),
            _Row(
              lead: const Icon(Icons.keyboard_arrow_down, size: 28),
              text: 'Employees page: tap the arrow on a card to see that person\'s open tickets. Tap the card to open their profile.',
            ),
            _Row(
              lead: _Pill('Present', DayStatus.color('present')),
              text: 'Employees page: the label shows today\'s attendance, in the same colours as above.',
            ),
          ],
        ],
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.icon, required this.title, this.text});
  final IconData icon;
  final String title;
  final String? text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 24, bottom: 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(icon, size: 20, color: theme.colorScheme.primary),
          const SizedBox(width: 8),
          Text(title, style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
        ]),
        if (text != null) ...[
          const SizedBox(height: 4),
          Text(text!, style: theme.textTheme.bodySmall),
        ],
      ]),
    );
  }
}

/// One line of the guide: a sample on the left, what it means on the right.
class _Row extends StatelessWidget {
  const _Row({required this.lead, required this.text});
  final Widget lead;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(children: [
        SizedBox(width: 130, child: Align(alignment: Alignment.centerLeft, child: lead)),
        const SizedBox(width: 10),
        Expanded(child: Text(text)),
      ]),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill(this.text, this.color);
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Pill(text, color: color);
}

/// A small fake ticket card in the priority's colour.
class _TicketSample extends StatelessWidget {
  const _TicketSample({required this.priority, required this.meaning});
  final String priority;
  final String meaning;

  @override
  Widget build(BuildContext context) {
    final color = TicketUi.priorityColor(priority);
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      color: TicketUi.priorityBg(priority),
      clipBehavior: Clip.antiAlias,
      child: Container(
        decoration: BoxDecoration(border: Border(left: BorderSide(color: color, width: 4))),
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        child: Row(children: [
          Pill(TicketUi.priorityLabel(priority), color: color),
          const SizedBox(width: 10),
          Expanded(child: Text(meaning, style: const TextStyle(fontWeight: FontWeight.w500))),
        ]),
      ),
    );
  }
}

class _NotifSample extends StatelessWidget {
  const _NotifSample({required this.type});
  final String type;

  @override
  Widget build(BuildContext context) {
    final k = notificationKind(type);
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      decoration: BoxDecoration(
        color: k.color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(8),
        border: Border(left: BorderSide(color: k.color, width: 4)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      child: Row(children: [
        CircleAvatar(radius: 16, backgroundColor: k.color.withValues(alpha: 0.15), foregroundColor: k.color, child: Icon(k.icon, size: 18)),
        const SizedBox(width: 10),
        Expanded(child: Text(k.label, style: TextStyle(fontWeight: FontWeight.w600, color: k.color))),
        Text(_meaning(type), style: Theme.of(context).textTheme.bodySmall),
      ]),
    );
  }

  static String _meaning(String t) => switch (t) {
        'ticket_overdue' => 'Late or not accepted',
        'ticket_assigned' => 'Work given to you',
        'ticket_comment' => 'Someone replied',
        'ticket_mention' => 'You were @tagged',
        'ticket_approval' => 'Needs approval',
        'follow_up_due' => 'Reminder time',
        'ticket_status' => 'Ticket updated',
        'leave_request' => 'Leave asked / decided',
        'check_in_reminder' => 'Check in / out',
        'face_pending' => 'Face or ID photo',
        'weekly_off_request' => 'Weekly off change',
        'ring' => 'Someone rang you',
        _ => 'Phone unlock',
      };
}
