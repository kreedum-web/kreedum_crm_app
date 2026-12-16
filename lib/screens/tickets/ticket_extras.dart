import 'package:flutter/material.dart';

import '../../core/api_client.dart';
import '../../widgets/ui.dart';

// Extra parts of the ticket page: WhatsApp link, checklist, time taken, @mentions.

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

// ---- Checklist progress (ticket card) -----------------------------------------

/// Thin progress bar with "2/5", or nothing when the ticket has no checklist.
class ChecklistProgress extends StatelessWidget {
  const ChecklistProgress({super.key, required this.ticket});
  final Map ticket;

  @override
  Widget build(BuildContext context) {
    final items = (ticket['checklist'] as List?) ?? const [];
    if (items.isEmpty) return const SizedBox.shrink();
    final done = items.where((c) => (c as Map)['done'] == true).length;
    final all = done == items.length;
    final color = all ? const Color(0xFF3B8D2F) : Theme.of(context).colorScheme.primary;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(children: [
        Icon(Icons.checklist, size: 15, color: color),
        const SizedBox(width: 6),
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: done / items.length,
              minHeight: 6,
              color: color,
              backgroundColor: Colors.black.withValues(alpha: 0.08),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Text('$done/${items.length}', style: Theme.of(context).textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w600, color: color)),
      ]),
    );
  }
}

// ---- Checklist (ticket page) ---------------------------------------------------

class ChecklistCard extends StatefulWidget {
  const ChecklistCard({super.key, required this.ticket, required this.canEdit, required this.onChanged});
  final Map<String, dynamic> ticket;
  final bool canEdit; // admin, creator, or someone it's for (and still open)
  final Future<void> Function() onChanged; // reload the ticket

  @override
  State<ChecklistCard> createState() => _ChecklistCardState();
}

class _ChecklistCardState extends State<ChecklistCard> {
  final Set<String> _busy = {};

  String get _id => widget.ticket['id'].toString();
  List<Map<String, dynamic>> get _items =>
      [for (final c in (widget.ticket['checklist'] as List?) ?? const []) Map<String, dynamic>.from(c as Map)];

  Future<void> _run(String key, Future<void> Function() call) async {
    setState(() => _busy.add(key));
    try {
      await call();
      await widget.onChanged();
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy.remove(key));
    }
  }

  void _toggle(Map<String, dynamic> item, bool done) {
    item['done'] = done; // tick straight away, the server confirms after
    _run(item['id'].toString(), () => ApiClient.instance.patch('/tickets/$_id/checklist/${item['id']}', {'done': done}));
  }

  Future<void> _add() async {
    final text = await _askText(context, title: 'Add checklist item', hint: 'e.g. Payment received');
    if (text == null) return;
    _run('add', () => ApiClient.instance.post('/tickets/$_id/checklist', {'text': text}));
  }

  Future<void> _remove(Map<String, dynamic> item) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Remove this item?'),
        content: Text(item['text'] as String? ?? ''),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Remove')),
        ],
      ),
    );
    if (yes != true) return;
    _run(item['id'].toString(), () => ApiClient.instance.delete('/tickets/$_id/checklist/${item['id']}'));
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    final theme = Theme.of(context);
    if (items.isEmpty) {
      if (!widget.canEdit) return const SizedBox.shrink();
      return Align(
        alignment: Alignment.centerLeft,
        child: Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: TextButton.icon(
            onPressed: _busy.contains('add') ? null : _add,
            icon: const Icon(Icons.playlist_add_check),
            label: const Text('Add a checklist'),
          ),
        ),
      );
    }
    final done = items.where((c) => c['done'] == true).length;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(4, 10, 4, 4),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(children: [
              Text('Checklist', style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
              const Spacer(),
              Text('$done of ${items.length} done', style: theme.textTheme.bodySmall),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
            child: ChecklistProgress(ticket: widget.ticket),
          ),
          for (final item in items)
            CheckboxListTile(
              dense: true,
              controlAffinity: ListTileControlAffinity.leading,
              value: item['done'] == true,
              onChanged: !widget.canEdit || _busy.contains(item['id'].toString()) ? null : (v) => _toggle(item, v ?? false),
              title: GestureDetector(
                onLongPress: widget.canEdit ? () => _remove(item) : null,
                child: Text(
                  item['text'] as String? ?? '',
                  style: TextStyle(
                    decoration: item['done'] == true ? TextDecoration.lineThrough : null,
                    color: item['done'] == true ? theme.colorScheme.outline : null,
                  ),
                ),
              ),
            ),
          if (widget.canEdit)
            Row(children: [
              TextButton.icon(
                onPressed: _busy.contains('add') ? null : _add,
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Add item'),
              ),
              const Spacer(),
              Padding(
                padding: const EdgeInsets.only(right: 12),
                child: Text('Long-press an item to remove it', style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.outline)),
              ),
            ]),
        ]),
      ),
    );
  }
}

Future<String?> _askText(BuildContext context, {required String title, String? hint}) {
  final c = TextEditingController();
  return showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: TextField(
        controller: c,
        autofocus: true,
        maxLength: 200,
        textCapitalization: TextCapitalization.sentences,
        decoration: InputDecoration(hintText: hint),
        onSubmitted: (v) => Navigator.pop(ctx, v.trim().isEmpty ? null : v.trim()),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(ctx, c.text.trim().isEmpty ? null : c.text.trim()), child: const Text('Add')),
      ],
    ),
  );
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
