import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/api_client.dart';
import '../../core/ticket_ui.dart';
import '../../state/auth_provider.dart';
import '../../widgets/ui.dart';
import '../common/library_screen.dart';
import '../../services/task_alarm.dart';
import 'attach_photo.dart';
import 'ticket_extras.dart';
import 'ticket_form_screen.dart';
import '../admin/rings_screen.dart';
import '../../services/contact_picker.dart';
import '../../widgets/people_picker.dart';
import '../../widgets/voice_note.dart';

/// One ticket: details, actions (status, follow-up), the full timeline, and a
/// comment box at the bottom. GET /api/tickets/:id
class TicketDetailScreen extends StatefulWidget {
  const TicketDetailScreen({super.key, required this.ticketId});
  final String ticketId;

  @override
  State<TicketDetailScreen> createState() => _TicketDetailScreenState();
}

class _TicketDetailScreenState extends State<TicketDetailScreen> {
  Map<String, dynamic>? _ticket;
  List<Map<String, dynamic>> _timeline = [];
  String? _error;
  final _comment = TextEditingController();
  final _commentFocus = FocusNode();
  // Swipe-to-reply: the comment being answered, and keys to scroll back to any line.
  Map<String, dynamic>? _replyTo;
  final Map<String, GlobalKey> _lineKeys = {};
  String? _flashId; // line highlighted for a moment after tapping a quote
  final List<Map<String, dynamic>> _commentPhotos = [];
  bool _sending = false;
  // @mentions: everyone you can tag, who you tagged, what you're typing after "@".
  List<Map<String, dynamic>> _people = [];
  final Map<String, String> _mentions = {}; // id -> name
  String? _mentionQuery;

  String get _id => widget.ticketId;

  @override
  void initState() {
    super.initState();
    _load();
    ApiClient.instance.get('/people').then((res) {
      if (mounted) setState(() => _people = List<Map<String, dynamic>>.from(res['people'] as List));
    }).catchError((_) {});
  }

  void _pickMention(Map<String, dynamic> p) {
    final name = p['name'] as String? ?? '';
    _comment.value = insertMention(_comment.value, name);
    _mentions[p['id'].toString()] = name;
    setState(() => _mentionQuery = null);
  }

  @override
  void dispose() {
    _comment.dispose();
    _commentFocus.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final res = await ApiClient.instance.get('/tickets/$_id');
      setState(() {
        _ticket = Map<String, dynamic>.from(res['ticket'] as Map);
        _timeline = List<Map<String, dynamic>>.from(res['timeline'] as List);
        _error = null;
      });
      // Opened the task: stop the ringing for now (it comes back until Accept is tapped).
      if (_ticket!['awaitingAccept'] == true) TaskAlarm.clearFor(_id);
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    }
  }

  // ---- actions -------------------------------------------------------------

  void _startReply(Map<String, dynamic> a) {
    setState(() => _replyTo = a);
    _commentFocus.requestFocus(); // keyboard opens, like WhatsApp
  }

  /// Tapped a quote: scroll to the original message and light it up briefly.
  void _jumpTo(String id) {
    final ctx = _lineKeys[id]?.currentContext;
    if (ctx == null) {
      showMessage(context, 'That message is no longer here');
      return;
    }
    Scrollable.ensureVisible(ctx, duration: const Duration(milliseconds: 350), alignment: 0.3, curve: Curves.easeOut);
    setState(() => _flashId = id);
    Future.delayed(const Duration(milliseconds: 1600), () {
      if (mounted && _flashId == id) setState(() => _flashId = null);
    });
  }

  Future<void> _sendComment() async {
    final text = _comment.text.trim();
    if (text.isEmpty && _commentPhotos.isEmpty) return;
    setState(() => _sending = true);
    try {
      // Only people whose @Name is still in the text.
      final tagged = [for (final e in _mentions.entries) if (text.contains('@${e.value}')) e.key];
      await ApiClient.instance.post('/tickets/$_id/comments', {
        'text': text.isEmpty ? '(attachment)' : text,
        'attachments': _commentPhotos,
        if (tagged.isNotEmpty) 'mentions': tagged,
        if (_replyTo != null) 'replyTo': _replyTo!['id'],
      });
      _comment.clear();
      _replyTo = null;
      _mentions.clear();
      _mentionQuery = null;
      _commentPhotos.clear();
      if (mounted) FocusScope.of(context).unfocus();
      await _load();
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  // A voice note is sent as its own reply as soon as it's recorded.
  Future<void> _sendVoice(Map<String, dynamic> voice) async {
    setState(() => _sending = true);
    try {
      await ApiClient.instance.post('/tickets/$_id/comments', {
        'text': '',
        'attachments': [voice],
        if (_replyTo != null) 'replyTo': _replyTo!['id'], // a voice note can answer a message too
      });
      _replyTo = null;
      await _load();
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _changeStatus() async {
    final isAdmin = context.read<AuthProvider>().user!.isAdmin;
    final options = TicketUi.nextStatuses(_ticket!['status'] as String, isAdmin: isAdmin);
    final changed = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _StatusSheet(ticketId: _id, options: options, isLead: _ticket!['type'] == 'lead', from: _ticket!['status'] as String),
    );
    if (changed == true) _load();
  }

  Future<void> _setFollowUp() async {
    final now = DateTime.now();
    final date = await showDatePicker(context: context, initialDate: now, firstDate: now, lastDate: DateTime(now.year + 1));
    if (date == null || !mounted) return;
    final time = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(now.add(const Duration(hours: 1))));
    if (time == null || !mounted) return;
    final at = DateTime(date.year, date.month, date.day, time.hour, time.minute);
    if (at.isBefore(DateTime.now())) {
      showMessage(context, 'Choose a time in the future');
      return;
    }
    final note = await askText(context,
        title: 'Follow-up note', label: 'What to do then (optional)', hint: 'e.g. Call customer for payment', required: false, confirmText: 'Set');
    if (note == null) return;
    try {
      await ApiClient.instance.put('/tickets/$_id/follow-up', {'at': at.toUtc().toIso8601String(), if (note.isNotEmpty) 'note': note});
      if (mounted) showMessage(context, "Follow-up set. You'll get a reminder.");
      _load();
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  Future<void> _clearFollowUp() async {
    try {
      await ApiClient.instance.delete('/tickets/$_id/follow-up');
      _load();
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  /// Shares the whole ticket as text (WhatsApp, SMS, email…), with links to its files.
  Future<void> _share() async {
    final t = _ticket!;
    final f = DateFormat('d MMM yyyy, h:mm a');
    final customer = (t['customer'] as Map?) ?? {};
    final files = [
      for (final a in (t['attachments'] as List?) ?? []) if ((a as Map)['type'] != 'audio' && a['url'] != null) Map<String, dynamic>.from(a),
    ];
    final lines = <String>[
      '*${t['code']} · ${t['title']}*',
      'Status: ${TicketUi.statusLabel(t['status'] as String?)}',
      'Type: ${TicketUi.typeLabel(t['type'] as String?)} · Priority: ${TicketUi.priorityLabel(t['priority'] as String?)}',
      'Assigned to: ${_names(t)}',
      'Created by: ${(t['createdBy'] as Map?)?['name'] ?? '—'}',
      if (t['dueAt'] != null) 'Due: ${f.format(DateTime.parse(t['dueAt'] as String).toLocal())}',
      if (_has(customer['name']) || _has(customer['phone']))
        'Customer: ${[customer['name'], customer['phone']].where(_has).join(' · ')}',
      if ((t['description'] as String?)?.isNotEmpty == true) '\n${t['description']}',
      if (files.isNotEmpty) '\nAttachments:',
      for (final a in files) '${isPdf(a) ? '📄' : '🖼'} ${a['url']}',
      '\n— Kreedum CRM',
    ];
    await SharePlus.instance.share(ShareParams(text: lines.join('\n'), subject: '${t['code']} · ${t['title']}'));
  }

  Future<void> _accept() async {
    try {
      await ApiClient.instance.post('/tickets/$_id/accept');
      await TaskAlarm.clearFor(_id);
      if (mounted) showMessage(context, 'Task accepted');
      _load();
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  // Admin: move to the trash (restore from Settings → Trash).
  Future<void> _trash() async {
    if (!await confirm(context,
        title: 'Move ${_ticket!['code']} to trash?',
        message: 'It disappears for everyone. You can restore it from Settings → Trash, '
            'or it is deleted for good automatically after the set number of days.',
        confirmText: 'Move to trash',
        danger: true)) {
      return;
    }
    try {
      final res = await ApiClient.instance.delete('/tickets/$_id');
      if (!mounted) return;
      showMessage(context, res['message'] as String? ?? 'Moved to trash');
      Navigator.pop(context, 'trashed');
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  Future<void> _approve() async {
    final res = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _ApproveSheet(current: _assigneeIds(_ticket!)),
    );
    if (res == null) return;
    try {
      await ApiClient.instance.post('/tickets/$_id/approve', {
        if (res['assignees'] != null) 'assignees': res['assignees'],
        if ((res['note'] as String? ?? '').isNotEmpty) 'note': res['note'],
      });
      if (mounted) showMessage(context, 'Approved. Everyone assigned has been notified.');
      _load();
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  Future<void> _reject() async {
    final reason = await askText(context, title: 'Reject this ticket?', label: 'Reason (sent to the employee)', confirmText: 'Reject', minLength: 3);
    if (reason == null) return;
    try {
      await ApiClient.instance.post('/tickets/$_id/reject', {'note': reason});
      _load();
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  /// Admin review of submitted work: close it, or send it back with a note.
  Future<void> _review(bool complete) async {
    final note = await askText(
      context,
      title: complete ? 'Mark as complete?' : 'Send back for more work?',
      label: complete ? 'Note (optional)' : 'What still needs doing?',
      confirmText: complete ? 'Complete' : 'Send back',
      required: !complete,
      minLength: complete ? 0 : 3,
    );
    if (note == null) return;
    try {
      await ApiClient.instance.post('/tickets/$_id/status', {
        'status': complete ? 'verified' : 'in_progress',
        if (note.isNotEmpty) 'note': note,
      });
      _load();
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  Future<void> _edit() async {
    final saved = await Navigator.push<String>(context, MaterialPageRoute(builder: (_) => TicketFormScreen(existing: _ticket)));
    if (saved != null) _load();
  }

  // ---- UI --------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final me = context.watch<AuthProvider>().user!;
    if (_ticket == null) {
      return Scaffold(
        appBar: AppBar(),
        body: _error == null ? const Center(child: CircularProgressIndicator()) : RetryView(message: _error!, onRetry: _load),
      );
    }
    final t = _ticket!;
    final theme = Theme.of(context);
    final status = t['status'] as String;
    final active = TicketUi.active.contains(status);
    final overdue = t['isOverdue'] == true;
    final customer = (t['customer'] as Map?) ?? {};
    final canChange = TicketUi.nextStatuses(status, isAdmin: me.isAdmin).isNotEmpty;
    final attachments = List<Map<String, dynamic>>.from((t['attachments'] as List?) ?? []);

    return Scaffold(
      appBar: AppBar(
        title: Text(t['code'] as String? ?? 'Ticket'),
        actions: [
          // Admin: make the assignee's phone ring with the alarm (a reminder about this ticket).
          if (me.isAdmin && active && _assigneeIds(t).any((id) => id != me.id))
            IconButton(
              tooltip: 'Ring reminder',
              icon: const Icon(Icons.notifications_active_outlined),
              onPressed: () => sendRing(context, ticketId: _id, who: _assigneeIds(t).length > 1 ? 'everyone on this ticket' : _names(t).split(' ').first),
            ),
          IconButton(tooltip: 'Share', icon: const Icon(Icons.share_outlined), onPressed: _share),
          if (me.isAdmin) IconButton(tooltip: 'Edit', icon: const Icon(Icons.edit_outlined), onPressed: _edit),
          if (me.isAdmin)
            IconButton(tooltip: 'Move to trash', icon: const Icon(Icons.delete_outline), onPressed: _trash),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 24), children: [
          Wrap(spacing: 6, runSpacing: 6, children: [
            Pill(TicketUi.statusLabel(status), color: TicketUi.statusColor(status)),
            Pill(TicketUi.priorityLabel(t['priority'] as String?), color: TicketUi.priorityColor(t['priority'] as String?)),
            Pill(TicketUi.typeLabel(t['type'] as String?), color: theme.colorScheme.outline),
            if (t['outcome'] != null) Pill(t['outcome'] == 'won' ? 'Won' : 'Lost', color: t['outcome'] == 'won' ? Colors.green : theme.colorScheme.error),
          ]),
          const SizedBox(height: 10),
          Text(t['title'] as String, style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w600)),
          if ((t['description'] as String?)?.isNotEmpty == true) ...[
            const SizedBox(height: 6),
            SelectableText(t['description'] as String),
          ],
          const SizedBox(height: 12),
          Card(
            child: Column(children: [
              _AssigneesRow(ticket: t),
              if (((t['watchers'] as List?) ?? const []).isNotEmpty)
                _Info(
                  icon: Icons.alternate_email,
                  label: 'Tagged (can see and reply)',
                  value: [for (final w in t['watchers'] as List) (w as Map)['name'] ?? ''].where((n) => '$n'.isNotEmpty).join(', '),
                ),
              _Info(icon: Icons.edit_note, label: 'Created by', value: '${(t['createdBy'] as Map?)?['name'] ?? '—'} · ${_date(t['createdAt'] as String?)}'),
              if (t['dueAt'] != null)
                _Info(
                  icon: Icons.event_outlined,
                  label: overdue ? 'Overdue' : 'Due',
                  value: DateFormat('EEE, d MMM, h:mm a').format(DateTime.parse(t['dueAt'] as String).toLocal()),
                  danger: overdue,
                ),
              if (_has(customer['name']) || _has(customer['phone']))
                ListTile(
                  dense: true,
                  leading: const Icon(Icons.storefront_outlined),
                  title: Text(_has(customer['name']) ? customer['name'] as String : 'Customer'),
                  subtitle: _has(customer['phone'])
                      ? Text(customer['phone'] as String,
                          style: TextStyle(color: Theme.of(context).colorScheme.primary, decoration: TextDecoration.underline))
                      : null,
                  // Tap the row (or the number) to call; WhatsApp opens a chat (no message typed).
                  onTap: _has(customer['phone']) ? () => openExternal(context, 'tel:${_digits(customer['phone'] as String)}') : null,
                  trailing: _has(customer['phone'])
                      ? Row(mainAxisSize: MainAxisSize.min, children: [
                          IconButton(
                            tooltip: 'Call',
                            icon: const Icon(Icons.call_outlined),
                            onPressed: () => openExternal(context, 'tel:${_digits(customer['phone'] as String)}'),
                          ),
                          IconButton(
                            tooltip: 'WhatsApp',
                            icon: const Icon(Icons.chat, color: Color(0xFF25D366)),
                            onPressed: () => openExternal(context, whatsAppLink(customer['phone'] as String)),
                          ),
                          IconButton(
                            tooltip: 'Copy number',
                            icon: const Icon(Icons.copy, size: 20),
                            onPressed: () {
                              Clipboard.setData(ClipboardData(text: customer['phone'] as String));
                              showMessage(context, 'Number copied');
                            },
                          ),
                        ])
                      : null,
                ),
              if (t['followUpAt'] != null && active)
                ListTile(
                  dense: true,
                  leading: Icon(Icons.notifications_active_outlined, color: theme.colorScheme.tertiary),
                  title: Text('Follow-up ${DateFormat('EEE, d MMM, h:mm a').format(DateTime.parse(t['followUpAt'] as String).toLocal())}'),
                  subtitle: t['followUpNote'] != null ? Text(t['followUpNote'] as String) : null,
                  trailing: IconButton(tooltip: 'Clear', icon: const Icon(Icons.close, size: 18), onPressed: _clearFollowUp),
                ),
            ]),
          ),
          if (attachments.isNotEmpty) ...[
            const SizedBox(height: 8),
            AttachmentStrip(attachments: attachments),
            for (final v in attachments.where((a) => a['type'] == 'audio'))
              Padding(padding: const EdgeInsets.only(top: 6), child: VoiceNotePlayer(attachment: v, ticketId: _id)),
          ],
          const SizedBox(height: 12),
          TimeTakenCard(ticket: t),
          ..._stageCards(context, t, me.isAdmin, me.id),
          Row(children: [
            if (canChange)
              Expanded(
                child: FilledButton.icon(onPressed: _changeStatus, icon: const Icon(Icons.swap_horiz), label: const Text('Update status')),
              ),
            if (canChange && active) const SizedBox(width: 8),
            if (active)
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(minimumSize: const Size(0, 50)),
                  onPressed: _setFollowUp,
                  icon: const Icon(Icons.alarm_add_outlined),
                  label: Text(t['followUpAt'] != null ? 'Change follow-up' : 'Set follow-up'),
                ),
              ),
          ]),
          const SizedBox(height: 20),
          Text('Timeline', style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600)),
          const SizedBox(height: 6),
          for (final a in _timeline)
            KeyedSubtree(
              key: _lineKeys.putIfAbsent(a['id'].toString(), () => GlobalKey()),
              child: a['kind'] == 'comment'
                  // Comments: swipe right to reply (like WhatsApp).
                  ? SwipeToReply(
                      onReply: () => _startReply(a),
                      child: _TimelineItem(
                        activity: a,
                        ticketId: _id,
                        isMe: (a['by'] as Map?)?['id']?.toString() == me.id,
                        highlight: _flashId == a['id'].toString(),
                        onQuoteTap: _jumpTo,
                      ),
                    )
                  : _TimelineItem(activity: a, ticketId: _id, isMe: (a['by'] as Map?)?['id']?.toString() == me.id),
            ),
        ]),
      ),
      // Comment box, stays above the keyboard.
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
          child: Material(
            elevation: 6,
            color: theme.colorScheme.surface,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                // Replying to…: shown above the box until sent or ✕.
                if (_replyTo != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: ReplyQuote(
                      name: 'Replying to ${(_replyTo!['by'] as Map?)?['name'] ?? ''}',
                      text: replySnippet(_replyTo!),
                      onTap: () => _jumpTo(_replyTo!['id'].toString()),
                      onClose: () => setState(() => _replyTo = null),
                    ),
                  ),
                if (_mentionQuery != null)
                  MentionSuggestions(people: _people.where((p) => p['id'].toString() != me.id).toList(), query: _mentionQuery!, onPick: _pickMention),
                if (_commentPhotos.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: AttachmentStrip(attachments: _commentPhotos, size: 52, onRemove: (i) => setState(() => _commentPhotos.removeAt(i))),
                  ),
                Row(children: [
                  IconButton(
                    tooltip: 'Attach photos, PDFs or links',
                    icon: const Icon(Icons.attach_file),
                    onPressed: () async {
                      // Many at once; up to 10 per comment.
                      final list = await pickAttachments(context, max: 10 - _commentPhotos.length);
                      if (list.isNotEmpty) setState(() => _commentPhotos.addAll(list));
                    },
                  ),
                  IconButton(
                    tooltip: 'Insert a contact',
                    icon: const Icon(Icons.contacts_outlined),
                    onPressed: () async {
                      final c = await ContactPicker.pick();
                      if (c == null) return;
                      final text = '${c.name.isNotEmpty ? '${c.name}: ' : ''}${c.phone}';
                      final cur = _comment.text;
                      _comment.text = cur.isEmpty ? text : '$cur\n$text';
                      _comment.selection = TextSelection.collapsed(offset: _comment.text.length);
                    },
                  ),
                  IconButton(
                    tooltip: 'Insert quick link',
                    icon: const Icon(Icons.link),
                    onPressed: () async {
                      final text = await pickQuickLink(context);
                      if (text == null) return;
                      final cur = _comment.text;
                      _comment.text = cur.isEmpty ? text : '$cur\n$text';
                      _comment.selection = TextSelection.collapsed(offset: _comment.text.length);
                    },
                  ),
                  Expanded(
                    child: TextField(
                      controller: _comment,
                      focusNode: _commentFocus,
                      minLines: 1,
                      maxLines: 4,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: const InputDecoration(hintText: 'Comment… type @ to tag someone', isDense: true),
                      // Swaps 🎤 and Send, and shows people to tag after "@".
                      onChanged: (_) => setState(() => _mentionQuery = mentionQuery(_comment.value)),
                    ),
                  ),
                  // Nothing typed: hold 🎤 for a voice note. Otherwise: Send.
                  if (_comment.text.trim().isEmpty && _commentPhotos.isEmpty && !_sending)
                    VoiceRecordButton(onRecorded: _sendVoice)
                  else
                    IconButton(
                      tooltip: 'Send',
                      icon: _sending
                          ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                          : Icon(Icons.send, color: theme.colorScheme.primary),
                      onPressed: _sending ? null : _sendComment,
                    ),
                ]),
              ]),
            ),
          ),
        ),
      ),
    );
  }

  String _date(String? iso) => iso == null ? '' : DateFormat('d MMM').format(DateTime.parse(iso).toLocal());

  /// The coloured cards that explain where the ticket is in its life:
  /// waiting for approval, rejected, submitted for review.
  List<Widget> _stageCards(BuildContext context, Map<String, dynamic> t, bool isAdmin, String myId) {
    final theme = Theme.of(context);
    final status = t['status'] as String;
    Widget card({required Color color, required IconData icon, required String title, String? subtitle, List<Widget> actions = const []}) {
      return Card(
        color: color.withValues(alpha: 0.12),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Icon(icon, color: color),
              const SizedBox(width: 8),
              Expanded(child: Text(title, style: TextStyle(fontWeight: FontWeight.w600, color: color))),
            ]),
            if (subtitle != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text(subtitle)),
            if (actions.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 10), child: Row(children: actions)),
          ]),
        ),
      );
    }

    final rejection = _timeline.lastWhere((a) => a['kind'] == 'rejected', orElse: () => const {})['text'] as String?;
    final pending = [for (final id in (t['pendingAccept'] as List?) ?? const []) id.toString()];
    final iMustAccept = pending.contains(myId);
    final othersPending = [
      for (final p in _assigneesOf(t))
        if (pending.contains(p['id'].toString()) && p['id'].toString() != myId) p['name'] as String? ?? '',
    ];
    return [
      if (iMustAccept)
        card(
          color: theme.colorScheme.error,
          icon: Icons.alarm,
          title: 'New task for you: please accept',
          subtitle: 'The alarm keeps ringing every few minutes until you accept. '
              'Accepting tells ${(t['createdBy'] as Map?)?['name'] ?? 'admin'} you have seen it.',
          actions: [
            Expanded(
              child: FilledButton.icon(onPressed: _accept, icon: const Icon(Icons.check), label: const Text('Accept task')),
            ),
          ],
        ),
      if (othersPending.isNotEmpty)
        card(
          color: theme.colorScheme.tertiary,
          icon: Icons.hourglass_top,
          title: 'Not accepted yet by ${othersPending.join(', ')}',
          subtitle: 'Their phone rings every few minutes until they accept.',
        ),
      if (status == 'pending_approval' && isAdmin)
        card(
          color: TicketUi.statusColor(status),
          icon: Icons.verified_user_outlined,
          title: 'Created by ${(t['createdBy'] as Map?)?['name'] ?? 'an employee'}: needs your approval',
          subtitle: 'Approve to start the work (you can change who it is assigned to), or reject with a reason.',
          actions: [
            OutlinedButton(onPressed: _reject, child: const Text('Reject')),
            const SizedBox(width: 8),
            FilledButton(onPressed: _approve, child: const Text('Approve')),
          ],
        ),
      if (status == 'pending_approval' && !isAdmin)
        card(
          color: TicketUi.statusColor(status),
          icon: Icons.hourglass_top,
          title: 'Waiting for admin approval',
          subtitle: "You'll get a notification when it's approved.",
        ),
      if (status == 'rejected')
        card(color: TicketUi.statusColor(status), icon: Icons.block, title: 'Not approved', subtitle: rejection),
      if (status == 'done' && isAdmin)
        card(
          color: TicketUi.statusColor(status),
          icon: Icons.rate_review_outlined,
          title: 'Work submitted: please review',
          subtitle: 'Check the note and files in the timeline below, then close it or send it back.',
          actions: [
            OutlinedButton(onPressed: () => _review(false), child: const Text('Send back')),
            const SizedBox(width: 8),
            FilledButton(onPressed: () => _review(true), child: const Text('Mark complete')),
          ],
        ),
      if (status == 'done' && !isAdmin)
        card(
          color: TicketUi.statusColor(status),
          icon: Icons.rate_review_outlined,
          title: 'Submitted for review',
          subtitle: 'Admin will check the work and mark it complete.',
        ),
      if (status == 'verified')
        card(color: TicketUi.statusColor(status), icon: Icons.task_alt, title: 'Completed', subtitle: 'Reviewed and closed by admin.'),
    ];
  }
}

/// Admin approval: optionally change who does the work, plus an optional note.
class _ApproveSheet extends StatefulWidget {
  const _ApproveSheet({required this.current});
  final List<String> current;

  @override
  State<_ApproveSheet> createState() => _ApproveSheetState();
}

class _ApproveSheetState extends State<_ApproveSheet> {
  List<Map<String, dynamic>> _people = [];
  late List<String> _assignees = [...widget.current];
  final _note = TextEditingController();

  @override
  void initState() {
    super.initState();
    ApiClient.instance.get('/people').then((res) {
      if (mounted) setState(() => _people = List<Map<String, dynamic>>.from(res['people'] as List));
    }).catchError((_) {});
  }

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.of(context).viewInsets.bottom),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Approve ticket', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 14),
        PeoplePickerField(
          key: ValueKey('approve-${_people.length}'),
          label: 'Assigned to',
          people: _people,
          value: _assignees,
          onChanged: (v) => setState(() => _assignees = v),
        ),
        const SizedBox(height: 12),
        TextField(controller: _note, decoration: const InputDecoration(labelText: 'Note (optional)')),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: _assignees.isEmpty
              ? null
              : () => Navigator.pop(context, <String, dynamic>{
                    'assignees': _sameSet(_assignees, widget.current) ? null : _assignees,
                    'note': _note.text.trim(),
                  }),
          child: const Text('Approve'),
        ),
      ]),
    );
  }
}

class _Info extends StatelessWidget {
  const _Info({required this.icon, required this.label, required this.value, this.danger = false});
  final IconData icon;
  final String label;
  final String value;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final color = danger ? Theme.of(context).colorScheme.error : null;
    return ListTile(
      dense: true,
      leading: Icon(icon, color: color),
      title: Text(value, style: TextStyle(color: color, fontWeight: danger ? FontWeight.w600 : FontWeight.w500)),
      subtitle: Text(label),
    );
  }
}

/// One line of the timeline: who did what, when.
class _TimelineItem extends StatelessWidget {
  const _TimelineItem({required this.activity, required this.isMe, required this.ticketId, this.highlight = false, this.onQuoteTap});
  final Map<String, dynamic> activity;
  final bool highlight; // just jumped here from a quote
  final ValueChanged<String>? onQuoteTap;
  final String ticketId;
  final bool isMe;

  String _when(String? iso) => iso == null ? '' : DateFormat('d MMM, h:mm a').format(DateTime.parse(iso).toLocal());

  Widget _whoAvatar(ThemeData theme, Map? by, IconData? icon) {
    final name = by?['name'] as String?;
    final Widget face = name == null
        // No person (done by the system): plain icon on a solid circle.
        ? CircleAvatar(radius: 16, backgroundColor: theme.colorScheme.primary, child: Icon(icon ?? Icons.info_outline, size: 16, color: Colors.white))
        : PersonAvatar(name: name, photoUrl: by?['photoUrl'] as String?, radius: 16);
    if (icon == null || name == null) return face;
    return Stack(clipBehavior: Clip.none, children: [
      face,
      Positioned(
        right: -4,
        bottom: -4,
        child: Container(
          padding: const EdgeInsets.all(2),
          decoration: BoxDecoration(color: Colors.white, shape: BoxShape.circle, border: Border.all(color: theme.dividerColor)),
          child: Icon(icon, size: 11, color: theme.colorScheme.primary),
        ),
      ),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final a = activity;
    final kind = a['kind'] as String?;
    final who = isMe ? 'You' : ((a['by'] as Map?)?['name'] as String? ?? 'Someone');
    final text = a['text'] as String?;
    final from = a['from'] as String?;
    final to = a['to'] as String?;
    final photos = List<Map<String, dynamic>>.from((a['attachments'] as List?) ?? []);

    String headline;
    IconData icon;
    switch (kind) {
      case 'created':
        headline = '$who created this${to != null ? ' for $to' : ''}';
        icon = Icons.add_circle_outline;
      case 'comment':
        headline = who;
        icon = Icons.chat_bubble_outline;
      case 'status':
        headline = to == 'done'
            ? '$who submitted the work for review'
            : to == 'verified'
                ? '$who marked it complete'
                : '$who: ${TicketUi.statusLabel(from)} → ${TicketUi.statusLabel(to)}';
        icon = Icons.swap_horiz;
      case 'assigned':
        headline = '$who changed who it\'s for: ${from ?? '—'} → ${to ?? '—'}';
        icon = Icons.person_outline;
      case 'priority':
        headline = '$who changed priority: ${TicketUi.priorityLabel(from)} → ${TicketUi.priorityLabel(to)}';
        icon = Icons.flag_outlined;
      case 'due':
        headline = to == null ? '$who removed the due date' : '$who set due ${_when(to)}';
        icon = Icons.event_outlined;
      case 'trashed':
        headline = '$who moved it to the trash';
        icon = Icons.delete_outline;
      case 'restored':
        headline = '$who restored it from the trash';
        icon = Icons.restore_from_trash_outlined;
      case 'accepted':
        headline = '$who accepted the task';
        icon = Icons.thumb_up_alt_outlined;
      case 'approved':
        headline = '$who approved the ticket';
        icon = Icons.verified_outlined;
      case 'rejected':
        headline = '$who rejected the ticket';
        icon = Icons.block;
      case 'follow_up':
        headline = to == 'cleared' ? '$who cleared the follow-up' : '$who set a follow-up for ${_when(to)}';
        icon = Icons.alarm_outlined;
      default:
        headline = '$who ${text ?? 'edited the ticket'}';
        icon = Icons.edit_outlined;
    }
    // For "created" the text is the description (already shown above); for "edited" it's in the headline.
    final body = (kind == 'created' || kind == 'edited') ? null : text;

    final quote = a['replyTo'] as Map?;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: highlight ? theme.colorScheme.primary.withValues(alpha: 0.12) : Colors.transparent,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        // Every line shows the person's photo (or initials). Events other than
        // comments get a small icon in the corner: created, approved, follow-up…
        _whoAvatar(theme, a['by'] as Map?, kind == 'comment' ? null : icon),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(headline, style: const TextStyle(fontWeight: FontWeight.w600)),
            // A reply: the message it answers, tap to jump to it.
            if (quote != null && quote['id'] != null)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: ReplyQuote(
                  name: quote['byName'] as String? ?? '',
                  text: (quote['text'] as String?)?.isNotEmpty == true ? quote['text'] as String : kindLabel(quote['kind'] as String?),
                  onTap: onQuoteTap == null ? null : () => onQuoteTap!(quote['id'].toString()),
                ),
              ),
            if (body != null && body.isNotEmpty && body != '(photo)' && body != '(attachment)')
              Container(
                margin: const EdgeInsets.only(top: 4),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.6), borderRadius: BorderRadius.circular(10)),
                child: MentionText(body),
              ),
            if (photos.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: AttachmentStrip(attachments: photos, size: 64)),
            for (final v in photos.where((p) => p['type'] == 'audio'))
              Padding(padding: const EdgeInsets.only(top: 6), child: VoiceNotePlayer(attachment: v, ticketId: ticketId)),
            const SizedBox(height: 2),
            Text(_when(a['at'] as String?), style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.outline)),
          ]),
        ),
      ]),
    );
  }
}

/// Bottom sheet: pick the new status, add a note / photo (needed for Done),
/// and the outcome for leads.
class _StatusSheet extends StatefulWidget {
  const _StatusSheet({required this.ticketId, required this.options, required this.isLead, required this.from});
  final String ticketId;
  final String from;
  final List<String> options;
  final bool isLead;

  @override
  State<_StatusSheet> createState() => _StatusSheetState();
}

class _StatusSheetState extends State<_StatusSheet> {
  String? _status;
  String? _outcome;
  final _note = TextEditingController();
  final List<Map<String, dynamic>> _photos = [];
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    String? problem;
    if (_status == null) {
      problem = 'Choose the new status';
    } else if (_status == 'done' && _note.text.trim().isEmpty && _photos.isEmpty) {
      problem = 'Add a note, photo or PDF showing the work is done';
    } else if (_status == 'done' && widget.isLead && _outcome == null) {
      problem = 'Did we win or lose this lead?';
    }
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ApiClient.instance.post('/tickets/${widget.ticketId}/status', {
        'status': _status,
        if (_note.text.trim().isNotEmpty) 'note': _note.text.trim(),
        if (_outcome != null && _status == 'done') 'outcome': _outcome,
        'attachments': _photos,
      });
      if (mounted) Navigator.pop(context, true);
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Update status', style: theme.textTheme.titleLarge),
          const SizedBox(height: 12),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final s in widget.options)
              ChoiceChip(
                label: Text(TicketUi.actionLabel(s, widget.from)),
                selected: _status == s,
                onSelected: (_) => setState(() => _status = s),
              ),
          ]),
          if (_status == 'done' && widget.isLead) ...[
            const SizedBox(height: 12),
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'won', label: Text('Won'), icon: Icon(Icons.emoji_events_outlined)),
                ButtonSegment(value: 'lost', label: Text('Lost'), icon: Icon(Icons.close)),
              ],
              emptySelectionAllowed: true,
              selected: _outcome == null ? <String>{} : {_outcome!},
              onSelectionChanged: (s) => setState(() => _outcome = s.isEmpty ? null : s.first),
            ),
          ],
          const SizedBox(height: 12),
          TextField(
            controller: _note,
            maxLines: 3,
            minLines: 1,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(labelText: _status == 'done' ? 'What was done? (or attach a photo / PDF)' : 'Note (optional)'),
          ),
          const SizedBox(height: 8),
          Row(children: [
            TextButton.icon(
              onPressed: () async {
                final list = await pickAttachments(context, max: 10 - _photos.length);
                if (list.isNotEmpty) setState(() => _photos.addAll(list));
              },
              icon: const Icon(Icons.attach_file),
              label: const Text('Attach photos, PDFs or links'),
            ),
          ]),
          AttachmentStrip(attachments: _photos, size: 56, onRemove: (i) => setState(() => _photos.removeAt(i))),
          if (_error != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_error!, style: TextStyle(color: theme.colorScheme.error))),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _saving ? null : _save,
            child: _saving
                ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
                : const Text('Save'),
          ),
        ]),
      ),
    );
  }
}

bool _has(Object? v) => v is String && v.trim().isNotEmpty;
String _digits(String phone) => phone.replaceAll(RegExp(r'[^0-9+]'), '');

// ---- helpers for one or more assignees ----------------------------------------

List<Map<String, dynamic>> _assigneesOf(Map t) => [
      for (final a in (t['assignees'] as List?) ?? [if (t['assignedTo'] != null) t['assignedTo']]) Map<String, dynamic>.from(a as Map),
    ];
List<String> _assigneeIds(Map t) => [for (final p in _assigneesOf(t)) p['id'].toString()];
String _names(Map t) {
  final n = [for (final p in _assigneesOf(t)) p['name'] as String? ?? ''].where((s) => s.isNotEmpty).join(', ');
  return n.isEmpty ? '—' : n;
}
bool _sameSet(List<String> a, List<String> b) => a.length == b.length && a.toSet().containsAll(b);

/// "Assigned to" with each person's photo, and a tick for who has accepted.
class _AssigneesRow extends StatelessWidget {
  const _AssigneesRow({required this.ticket});
  final Map<String, dynamic> ticket;

  @override
  Widget build(BuildContext context) {
    final people = _assigneesOf(ticket);
    final pending = [for (final id in (ticket['pendingAccept'] as List?) ?? const []) id.toString()];
    return ListTile(
      dense: true,
      leading: const Icon(Icons.group_outlined),
      subtitle: Text(people.length > 1 ? 'Assigned to (${people.length})' : 'Assigned to'),
      title: Wrap(spacing: 10, runSpacing: 6, children: [
        for (final p in people)
          Row(mainAxisSize: MainAxisSize.min, children: [
            PersonAvatar(name: p['name'] as String? ?? '?', photoUrl: p['photoUrl'] as String?, radius: 11),
            const SizedBox(width: 5),
            Text(p['name'] as String? ?? '—', style: const TextStyle(fontWeight: FontWeight.w500)),
            if (pending.contains(p['id'].toString()))
              const Padding(padding: EdgeInsets.only(left: 3), child: Icon(Icons.hourglass_top, size: 14, color: Colors.orange)),
          ]),
      ]),
    );
  }
}
