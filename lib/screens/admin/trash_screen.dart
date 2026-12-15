import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/api_client.dart';
import '../../core/ticket_ui.dart';
import '../../widgets/ui.dart';

/// Admin: tickets moved to the trash. Restore them, delete one for good, or empty
/// the trash. They are deleted for good automatically after the set number of days.
class TrashScreen extends StatefulWidget {
  const TrashScreen({super.key});

  @override
  State<TrashScreen> createState() => _TrashScreenState();
}

class _TrashScreenState extends State<TrashScreen> {
  List<Map<String, dynamic>>? _items;
  int _days = 30;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final res = await ApiClient.instance.get('/tickets/trash');
      setState(() {
        _items = [for (final t in res['tickets'] as List) Map<String, dynamic>.from(t as Map)];
        _days = (res['retentionDays'] as num?)?.toInt() ?? 30;
        _error = null;
      });
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    }
  }

  Future<void> _run(Future<dynamic> Function() call) async {
    try {
      final res = await call();
      if (mounted && res is Map && res['message'] != null) showMessage(context, res['message'] as String);
    } catch (e) {
      if (mounted) showError(context, e);
    }
    _load();
  }

  Future<void> _restore(Map t) => _run(() => ApiClient.instance.post('/tickets/${t['id']}/restore'));

  Future<void> _deleteForGood(Map t) async {
    if (!await confirm(context,
        title: 'Delete ${t['code']} for good?',
        message: 'The ticket, its comments and its photos/PDFs are removed. This can\'t be undone.',
        confirmText: 'Delete for good',
        danger: true)) {
      return;
    }
    await _run(() => ApiClient.instance.delete('/tickets/${t['id']}/permanent'));
  }

  Future<void> _empty() async {
    if (!await confirm(context,
        title: 'Empty the trash?',
        message: 'All ${_items?.length ?? 0} tickets in the trash are deleted for good. This can\'t be undone.',
        confirmText: 'Empty trash',
        danger: true)) {
      return;
    }
    await _run(() => ApiClient.instance.delete('/tickets/trash'));
  }

  Future<void> _setDays() async {
    final picked = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Padding(padding: EdgeInsets.fromLTRB(16, 0, 16, 8), child: Text('Keep deleted tickets for', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600))),
          for (final d in const [7, 15, 30, 60, 90])
            ListTile(
              title: Text('$d days'),
              trailing: d == _days ? const Icon(Icons.check) : null,
              onTap: () => Navigator.pop(ctx, d),
            ),
        ]),
      ),
    );
    if (picked == null || picked == _days) return;
    await _run(() => ApiClient.instance.patch('/settings', {'trashRetentionDays': picked}));
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Trash'),
        actions: [
          if (items != null && items.isNotEmpty)
            TextButton(onPressed: _empty, child: Text('Empty', style: TextStyle(color: theme.colorScheme.error))),
        ],
      ),
      body: items == null
          ? (_error != null ? PullToRefresh(onRefresh: _load, child: RetryView(message: _error!, onRetry: _load)) : const Center(child: CircularProgressIndicator()))
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(padding: const EdgeInsets.all(16), children: [
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.auto_delete_outlined),
                    title: Text('Deleted for good after $_days days'),
                    subtitle: const Text('Tap to change'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: _setDays,
                  ),
                ),
                const SizedBox(height: 8),
                if (items.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(32),
                    child: Text('Trash is empty.\n\nSwipe a ticket left in the Tickets list to move it here.', textAlign: TextAlign.center),
                  )
                else
                  for (final t in items)
                    Card(
                      child: ListTile(
                        leading: Icon(TicketUi.typeIcon(t['type'] as String?)),
                        title: Text('${t['code']} · ${t['title']}', maxLines: 2, overflow: TextOverflow.ellipsis),
                        subtitle: Text([
                          'Deleted ${DateFormat('d MMM').format(DateTime.parse(t['deletedAt'] as String).toLocal())}'
                              '${t['deletedBy'] != null ? ' by ${t['deletedBy']}' : ''}',
                          if (t['deletesOn'] != null) 'Gone for good on ${DateFormat('d MMM').format(DateTime.parse(t['deletesOn'] as String).toLocal())}',
                        ].join('\n')),
                        isThreeLine: true,
                        trailing: PopupMenuButton<String>(
                          onSelected: (v) => v == 'restore' ? _restore(t) : _deleteForGood(t),
                          itemBuilder: (_) => const [
                            PopupMenuItem(value: 'restore', child: Text('Restore')),
                            PopupMenuItem(value: 'delete', child: Text('Delete for good')),
                          ],
                        ),
                      ),
                    ),
              ]),
            ),
    );
  }
}
