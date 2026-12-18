import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../widgets/ui.dart';

// Extra parts of the ticket page: WhatsApp link, time taken, @mentions.

// ---- WhatsApp ------------------------------------------------------------------

/// wa.me link for a phone number (Indian 10-digit numbers get +91).
/// Opens a WhatsApp chat with no message typed in.
String whatsAppLink(String phone) {
  var d = phone.replaceAll(RegExp(r'[^0-9]'), '');
  if (d.length == 11 && d.startsWith('0')) d = d.substring(1);
  if (d.length == 10) d = '91$d';
  return 'https://wa.me/$d';
}

// ---- Durations -----------------------------------------------------------------

/// 95 min -> "1h 35m", 2 days 3 h -> "2d 3h".
String formatSpan(Duration d) {
  if (d.isNegative) d = Duration.zero;
  if (d.inMinutes < 1) return 'under a minute';
  if (d.inHours < 1) return '${d.inMinutes} min';
  if (d.inDays < 1) {
    final m = d.inMinutes % 60;
    return m == 0 ? '${d.inHours}h' : '${d.inHours}h ${m}m';
  }
  final h = d.inHours % 24;
  return h == 0 ? '${d.inDays}d' : '${d.inDays}d ${h}h';
}

DateTime? _dt(Object? iso) => iso is String ? DateTime.tryParse(iso)?.toLocal() : null;

/// "Done in 2d 3h" for a completed ticket (shown on the ticket card), else null.
String? doneInText(Map t) {
  final created = _dt(t['createdAt']);
  final end = _dt(t['verifiedAt']);
  if (created == null || end == null || t['status'] != 'verified') return null;
  return 'Done in ${formatSpan(end.difference(created))}';
}

// ---- Time taken ------------------------------------------------------------------

/// How long each step took: approval, accepting, submitting, completing.
class TimeTakenCard extends StatelessWidget {
  const TimeTakenCard({super.key, required this.ticket});
  final Map<String, dynamic> ticket;

  @override
  Widget build(BuildContext context) {
    final t = ticket;
    final theme = Theme.of(context);
    final created = _dt(t['createdAt']);
    if (created == null) return const SizedBox.shrink();
    final approved = _dt(t['approvedAt']);
    final start = approved ?? created; // work can start once approved
    final given = _dt(t['acceptRequestedAt']) ?? start;
    final done = _dt(t['doneAt']);
    final verified = _dt(t['verifiedAt']);
    final status = t['status'] as String?;
    final now = DateTime.now();

    final people = {
      for (final a in (t['assignees'] as List?) ?? const []) (a as Map)['id'].toString(): (a['name'] as String? ?? '').split(' ').first,
    };
    final rows = <(IconData, String, String)>[];

    if (approved != null && approved.difference(created).inMinutes >= 1) {
      rows.add((Icons.verified_outlined, 'Approved after', formatSpan(approved.difference(created))));
    }
    for (final a in (t['acceptedBy'] as List?) ?? const []) {
      final at = _dt((a as Map)['at']);
      final name = people[a['id'].toString()];
      if (at == null || name == null || name.isEmpty) continue;
      final from = at.isBefore(given) ? start : given;
      rows.add((Icons.thumb_up_alt_outlined, '$name accepted in', formatSpan(at.difference(from))));
    }
    for (final id in (t['pendingAccept'] as List?) ?? const []) {
      final name = people[id.toString()];
      if (name == null || name.isEmpty) continue;
      rows.add((Icons.hourglass_top, '$name not accepted yet', '${formatSpan(now.difference(given))} so far'));
    }
    if (done != null) rows.add((Icons.upload_outlined, 'Work submitted after', formatSpan(done.difference(start))));
    if (verified != null && status == 'verified') {
      rows.add((Icons.task_alt, 'Completed in (total)', formatSpan(verified.difference(created))));
    } else if (['open', 'in_progress', 'waiting', 'done'].contains(status)) {
      rows.add((Icons.timelapse, 'Open for', '${formatSpan(now.difference(start))} so far'));
    }
    if (rows.isEmpty) return const SizedBox.shrink();

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Time taken', style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          for (final (icon, label, value) in rows)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(children: [
                Icon(icon, size: 17, color: theme.colorScheme.outline),
                const SizedBox(width: 8),
                Expanded(child: Text(label)),
                Text(value, style: const TextStyle(fontWeight: FontWeight.w600)),
              ]),
            ),
        ]),
      ),
    );
  }
}

// ---- @mentions -------------------------------------------------------------------

/// The "@ra" being typed just before the cursor, or null.
String? mentionQuery(TextEditingValue v) {
  final cursor = v.selection.baseOffset;
  if (cursor < 0 || cursor > v.text.length) return null;
  final before = v.text.substring(0, cursor);
  final at = before.lastIndexOf('@');
  if (at < 0) return null;
  if (at > 0 && !RegExp(r'\s').hasMatch(before[at - 1])) return null; // e.g. an email address
  final q = before.substring(at + 1);
  if (q.contains('\n') || q.length > 25 || q.split(' ').length > 2) return null;
  return q;
}

/// Replaces "@ra" before the cursor with "@Ravi Kumar ".
TextEditingValue insertMention(TextEditingValue v, String name) {
  final cursor = v.selection.baseOffset;
  final at = v.text.substring(0, cursor).lastIndexOf('@');
  final text = '${v.text.substring(0, at)}@$name ${v.text.substring(cursor)}';
  return TextEditingValue(text: text, selection: TextSelection.collapsed(offset: at + name.length + 2));
}

/// List of people to tag, shown above the comment box while typing "@…".
class MentionSuggestions extends StatelessWidget {
  const MentionSuggestions({super.key, required this.people, required this.query, required this.onPick});
  final List<Map<String, dynamic>> people;
  final String query;
  final ValueChanged<Map<String, dynamic>> onPick;

  @override
  Widget build(BuildContext context) {
    final q = query.toLowerCase().trim();
    final matches = people
        .where((p) {
          final name = (p['name'] as String? ?? '').toLowerCase();
          return q.isEmpty || name.startsWith(q) || name.split(' ').any((w) => w.startsWith(q));
        })
        .take(5)
        .toList();
    if (matches.isEmpty) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        for (final p in matches)
          ListTile(
            dense: true,
            visualDensity: VisualDensity.compact,
            leading: PersonAvatar(name: p['name'] as String? ?? '?', photoUrl: p['photoUrl'] as String?, radius: 14),
            title: Text(p['name'] as String? ?? ''),
            subtitle: (p['department'] as String?)?.isNotEmpty == true ? Text(p['department'] as String) : null,
            onTap: () => onPick(p),
          ),
      ]),
    );
  }
}

/// Comment text with @names in bold colour.
class MentionText extends StatelessWidget {
  const MentionText(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.primary;
    final spans = <TextSpan>[];
    var last = 0;
    for (final m in RegExp(r'(^|(?<=\s))@[^\s@]+(?: [A-Z][^\s@]*)?').allMatches(text)) {
      if (m.start > last) spans.add(TextSpan(text: text.substring(last, m.start)));
      spans.add(TextSpan(text: m.group(0), style: TextStyle(color: color, fontWeight: FontWeight.w700)));
      last = m.end;
    }
    if (last < text.length) spans.add(TextSpan(text: text.substring(last)));
    return SelectableText.rich(TextSpan(style: DefaultTextStyle.of(context).style, children: spans));
  }
}

// ---- Swipe to reply (like WhatsApp) -------------------------------------------

/// Short text for a comment in a reply quote: its words, or "📷 Photo" etc.
String replySnippet(Map a) {
  final text = (a['text'] as String? ?? '').trim();
  if (text.isNotEmpty && text != '(attachment)' && text != '(photo)') return text;
  final files = (a['attachments'] as List?) ?? const [];
  final kind = files.isEmpty ? 'text' : ((files.first as Map)['type'] as String? ?? 'image');
  return kindLabel(kind);
}

String kindLabel(String? kind) => switch (kind) {
      'audio' => '🎤 Voice note',
      'pdf' => '📄 PDF',
      'link' => '🔗 Link',
      'image' => '📷 Photo',
      _ => '',
    };

/// Drag a comment to the right to reply to it. A reply arrow fades in; let go
/// after about 1.5 cm and [onReply] runs (with a small vibration).
class SwipeToReply extends StatefulWidget {
  const SwipeToReply({super.key, required this.child, required this.onReply});
  final Widget child;
  final VoidCallback onReply;

  @override
  State<SwipeToReply> createState() => _SwipeToReplyState();
}

class _SwipeToReplyState extends State<SwipeToReply> with SingleTickerProviderStateMixin {
  static const _trigger = 56.0; // how far to drag
  static const _max = 80.0;
  late final _c = AnimationController(vsync: this, upperBound: _max, duration: const Duration(milliseconds: 180));
  bool _armed = false;

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onHorizontalDragUpdate: (d) {
        _c.value = (_c.value + d.delta.dx).clamp(0.0, _max);
        if (!_armed && _c.value >= _trigger) {
          _armed = true;
          HapticFeedback.lightImpact(); // "let go now to reply"
        } else if (_armed && _c.value < _trigger) {
          _armed = false;
        }
      },
      onHorizontalDragEnd: (_) {
        if (_armed) widget.onReply();
        _armed = false;
        _c.animateTo(0, curve: Curves.easeOut);
      },
      onHorizontalDragCancel: () {
        _armed = false;
        _c.animateTo(0, curve: Curves.easeOut);
      },
      child: AnimatedBuilder(
        animation: _c,
        child: widget.child,
        builder: (context, child) => Stack(children: [
          Positioned(
            left: 4,
            top: 0,
            bottom: 0,
            child: Opacity(
              opacity: (_c.value / _trigger).clamp(0.0, 1.0),
              child: Center(
                child: CircleAvatar(
                  radius: 15,
                  backgroundColor: theme.colorScheme.primaryContainer,
                  child: Icon(Icons.reply, size: 18, color: theme.colorScheme.primary),
                ),
              ),
            ),
          ),
          Transform.translate(offset: Offset(_c.value, 0), child: child),
        ]),
      ),
    );
  }
}

/// The quoted message: coloured bar, who wrote it, and a line of it.
/// Used inside a reply in the timeline, and above the comment box while replying.
class ReplyQuote extends StatelessWidget {
  const ReplyQuote({super.key, required this.name, required this.text, this.onTap, this.onClose});
  final String name;
  final String text;
  final VoidCallback? onTap; // jump to the original message
  final VoidCallback? onClose; // cancel the reply (comment box only)

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = theme.colorScheme.primary;
    return Material(
      color: color.withValues(alpha: 0.08),
      borderRadius: BorderRadius.circular(8),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          decoration: BoxDecoration(border: Border(left: BorderSide(color: color, width: 4))),
          padding: const EdgeInsets.fromLTRB(10, 6, 4, 6),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                Text(name.isEmpty ? 'Message' : name, style: TextStyle(fontWeight: FontWeight.w700, color: color, fontSize: 13)),
                Text(text.isEmpty ? '…' : text, maxLines: 2, overflow: TextOverflow.ellipsis, style: theme.textTheme.bodySmall),
              ]),
            ),
            if (onClose != null)
              IconButton(visualDensity: VisualDensity.compact, tooltip: 'Cancel reply', icon: const Icon(Icons.close, size: 18), onPressed: onClose),
          ]),
        ),
      ),
    );
  }
}
