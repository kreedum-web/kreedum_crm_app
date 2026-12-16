import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../services/categories.dart';

/// Labels, colours and rules for tickets, in one place.
class TicketUi {
  static const priorities = ['low', 'medium', 'high', 'urgent'];
  static const active = ['open', 'in_progress', 'waiting'];

  /// Ticket types are an admin-made list (Settings → Ticket types).
  static String typeLabel(String? t) => Categories.nameOf(Categories.ticketTypes, t ?? 'task');

  static IconData typeIcon(String? t) => switch (t) {
        'lead' => Icons.person_search_outlined,
        'complaint' => Icons.report_problem_outlined,
        'order_followup' => Icons.local_shipping_outlined,
        'task' || null => Icons.task_alt,
        _ => Icons.label_outline,
      };

  static String statusLabel(String? s) => switch (s) {
        'pending_approval' => 'Waiting for approval',
        'open' => 'Open',
        'in_progress' => 'In progress',
        'waiting' => 'Waiting',
        'done' => 'Submitted for review',
        'verified' => 'Completed',
        'cancelled' => 'Cancelled',
        'rejected' => 'Rejected',
        _ => '—',
      };

  /// Label for the button that moves a ticket to [s] (some read better as actions).
  static String actionLabel(String s, String from) => switch (s) {
        'done' => 'Submit for review',
        'verified' => 'Mark complete',
        'in_progress' when from == 'done' => 'Send back',
        'open' when from == 'verified' || from == 'cancelled' => 'Reopen',
        _ => statusLabel(s),
      };

  static Color statusColor(String? s) => switch (s) {
        'pending_approval' => const Color(0xFFB7791F),
        'rejected' => const Color(0xFFD64545),
        'open' => const Color(0xFF2C62E0),
        'in_progress' => const Color(0xFFE59A1C),
        'waiting' => const Color(0xFF8E6CD8),
        'done' => const Color(0xFF3B8D2F),
        'verified' => const Color(0xFF1F6B3A),
        _ => const Color(0xFF888780),
      };

  static String priorityLabel(String? p) => switch (p) {
        'low' => 'Low',
        'high' => 'High',
        'urgent' => 'Urgent',
        _ => 'Medium',
      };

  static Color priorityColor(String? p) => switch (p) {
        'low' => const Color(0xFF888780),
        'high' => const Color(0xFFE5741C),
        'urgent' => const Color(0xFFD64545),
        _ => const Color(0xFFD9A400), // medium = yellow
      };

  /// Card background by priority: low white, medium yellow, high orange, urgent red.
  static Color priorityBg(String? p) => switch (p) {
        'low' => Colors.white,
        'high' => const Color(0xFFFFE9D6),
        'urgent' => const Color(0xFFFFE0E0),
        _ => const Color(0xFFFFF6D1),
      };

  /// Statuses this person may move the ticket to from [current].
  /// Mirrors the backend rules (the server still checks everything).
  static List<String> nextStatuses(String current, {required bool isAdmin}) {
    if (!isAdmin) {
      if (!active.contains(current)) return const []; // closed: only admin can reopen
      return ['open', 'in_progress', 'waiting', 'done'].where((s) => s != current).toList();
    }
    return switch (current) {
      // Approval has its own Approve / Reject buttons.
      'pending_approval' || 'rejected' => const [],
      // Admin reviews submitted work: complete it, or send it back.
      'done' => ['verified', 'in_progress', 'cancelled'],
      'verified' || 'cancelled' => ['open'],
      _ => ['open', 'in_progress', 'waiting', 'done', 'cancelled'].where((s) => s != current).toList(),
    };
  }

  /// "Due 12 Dec, 6:00 pm" / "Overdue since 10 Dec"
  static String dueText(String? iso, {bool overdue = false}) {
    if (iso == null) return 'No due date';
    final d = DateTime.parse(iso).toLocal();
    final f = DateFormat('d MMM, h:mm a').format(d);
    return overdue ? 'Overdue since $f' : 'Due $f';
  }
}

/// Small coloured label, e.g. a status or priority.
class Pill extends StatelessWidget {
  const Pill(this.text, {super.key, required this.color});
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(6)),
      child: Text(text, style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w600)),
    );
  }
}

/// Four coloured boxes to choose a priority: same colours as the ticket cards.
class PriorityPicker extends StatelessWidget {
  const PriorityPicker({super.key, required this.value, required this.onChanged});
  final String value;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(children: [
      for (final p in TicketUi.priorities) ...[
        if (p != TicketUi.priorities.first) const SizedBox(width: 8),
        Expanded(child: _box(context, p)),
      ],
    ]);
  }

  Widget _box(BuildContext context, String p) {
    final selected = p == value;
    final color = TicketUi.priorityColor(p);
    return Material(
      color: TicketUi.priorityBg(p),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: selected ? color : Colors.black.withValues(alpha: 0.12), width: selected ? 2.5 : 1),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => onChanged(p),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(selected ? Icons.check_circle : Icons.circle, size: 18, color: color),
            const SizedBox(height: 4),
            Text(TicketUi.priorityLabel(p),
                style: TextStyle(fontWeight: selected ? FontWeight.w700 : FontWeight.w500, color: selected ? color : null)),
          ]),
        ),
      ),
    );
  }
}
