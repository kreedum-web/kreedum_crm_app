import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/api_client.dart';
import '../../widgets/ui.dart';

/// Admin: makes phones ring with the alarm sound until each person taps it.
/// [ticketId]: reminder for a ticket (rings its assignee).
/// [userIds]: ring these people. [all]: ring every employee.
Future<void> sendRing(BuildContext context, {String? ticketId, List<String>? userIds, bool all = false, required String who}) async {
  final message = await askText(
    context,
    title: 'Ring $who',
    label: 'Message (optional)',
    hint: ticketId != null ? 'e.g. Call the customer now' : 'e.g. Come to the counter',
    confirmText: 'Ring now',
    required: false,
  );
  if (message == null || !context.mounted) return;
  try {
    final res = await ApiClient.instance.post('/rings', {
      if (ticketId != null) 'ticketId': ticketId,
      if (userIds != null) 'userIds': userIds,
      if (all) 'all': true,
      if (message.trim().isNotEmpty) 'message': message.trim(),
    });
    if (!context.mounted) return;
    final ringId = (res['ring'] as Map)['id'].toString();
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(res['message'] as String? ?? 'Ringing'),
      duration: const Duration(seconds: 6),
      persist: false, // close by itself even though it has a button
      dismissDirection: DismissDirection.horizontal,
      action: SnackBarAction(
        label: 'Who saw it',
        onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => RingStatusScreen(ringId: ringId))),
      ),
    ));
  } catch (e) {
    if (context.mounted) showError(context, e);
  }
}

String _when(String? iso) {
  if (iso == null) return '';
  final d = DateTime.parse(iso).toLocal();
  final now = DateTime.now();
  final sameDay = d.year == now.year && d.month == now.month && d.day == now.day;
  return sameDay ? DateFormat('h:mm a').format(d) : DateFormat('d MMM, h:mm a').format(d);
}

String _kindLabel(Map r) => switch (r['kind']) {
      'all' => 'Everyone',
      'ticket' => 'Ticket reminder',
      _ => r['total'] == 1 ? (((r['recipients'] as List).first as Map)['name'] as String? ?? 'One person') : '${r['total']} people',
    };

/// Who has seen one ring (tapped the alarm), and who hasn't yet.
class RingStatusScreen extends StatefulWidget {
  const RingStatusScreen({super.key, required this.ringId});
  final String ringId;

  @override
  State<RingStatusScreen> createState() => _RingStatusScreenState();
}

class _RingStatusScreenState extends State<RingStatusScreen> {
  Map<String, dynamic>? _ring;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final res = await ApiClient.instance.get('/rings/${widget.ringId}');
      setState(() {
        _ring = Map<String, dynamic>.from(res['ring'] as Map);
        _error = null;
      });
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    }
  }

  Future<void> _ringAgain() async {
    final r = _ring!;
    final notSeen = [
      for (final p in r['recipients'] as List)
        if ((p as Map)['seenAt'] == null) p['userId'].toString(),
    ];
    if (notSeen.isEmpty) return;
    await sendRing(context, userIds: notSeen, who: '${notSeen.length} who haven\'t seen it');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final r = _ring;
    return Scaffold(
      appBar: AppBar(title: const Text('Ring')),
      body: r == null
          ? (_error != null ? PullToRefresh(onRefresh: _load, child: RetryView(message: _error!, onRetry: _load)) : const Center(child: CircularProgressIndicator()))
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(padding: const EdgeInsets.all(16), children: [
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.notifications_active_outlined),
                    title: Text('${_kindLabel(r)} · ${_when(r['createdAt'] as String?)}'),
                    subtitle: Text((r['message'] as String?)?.isNotEmpty == true ? '"${r['message']}"' : 'No message'),
                  ),
                ),
                const SizedBox(height: 8),
                Text('${r['seen']} of ${r['total']} have seen it · pull down to refresh', style: theme.textTheme.bodySmall),
                const SizedBox(height: 8),
                Card(
                  child: Column(children: [
                    for (final p in (r['recipients'] as List).cast<Map>())
                      ListTile(
                        leading: Icon(
                          p['seenAt'] != null ? Icons.check_circle : Icons.notifications_active,
                          color: p['seenAt'] != null ? Colors.green : theme.colorScheme.error,
                        ),
                        title: Text(p['name'] as String? ?? ''),
                        subtitle: Text(p['seenAt'] != null
                            ? 'Seen at ${_when(p['seenAt'] as String?)}'
                            : p['delivered'] == true
                                ? 'Not seen yet'
                                : 'Not reachable (hasn\'t opened the app on their phone)'),
                      ),
                  ]),
                ),
                if ((r['seen'] as num) < (r['total'] as num)) ...[
                  const SizedBox(height: 12),
                  FilledButton.icon(onPressed: _ringAgain, icon: const Icon(Icons.notifications_active), label: const Text("Ring again those who haven't seen it")),
                ],
              ]),
            ),
    );
  }
}

/// Admin: recent rings, and a button to ring everyone.
class RingsScreen extends StatefulWidget {
  const RingsScreen({super.key});

  @override
  State<RingsScreen> createState() => _RingsScreenState();
}

class _RingsScreenState extends State<RingsScreen> {
  List<Map<String, dynamic>>? _rings;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final res = await ApiClient.instance.get('/rings');
      setState(() {
        _rings = [for (final r in res['rings'] as List) Map<String, dynamic>.from(r as Map)];
        _error = null;
      });
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final rings = _rings;
    return Scaffold(
      appBar: AppBar(title: const Text('Ring')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          await sendRing(context, all: true, who: 'everyone');
          _load();
        },
        icon: const Icon(Icons.campaign_outlined),
        label: const Text('Ring everyone'),
      ),
      body: rings == null
          ? (_error != null ? PullToRefresh(onRefresh: _load, child: RetryView(message: _error!, onRetry: _load)) : const Center(child: CircularProgressIndicator()))
          : rings.isEmpty
              ? PullToRefresh(
                  onRefresh: _load,
                  child: const Padding(
                    padding: EdgeInsets.all(24),
                    child: Text('No rings yet.\n\nRing everyone with the button below, one person from their profile, '
                        'or the assignee of a ticket from the ticket (🔔 at the top).', textAlign: TextAlign.center),
                  ),
                )
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 96), children: [
                    Card(
                      child: Column(children: [
                        for (final r in rings)
                          ListTile(
                            leading: Icon(r['kind'] == 'all' ? Icons.campaign_outlined : Icons.notifications_active_outlined),
                            title: Text('${_kindLabel(r)} · ${_when(r['createdAt'] as String?)}'),
                            subtitle: Text([
                              if ((r['message'] as String?)?.isNotEmpty == true) '"${r['message']}"',
                              '${r['seen']} of ${r['total']} seen',
                            ].join('\n')),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: () async {
                              await Navigator.push(context, MaterialPageRoute(builder: (_) => RingStatusScreen(ringId: r['id'].toString())));
                              _load();
                            },
                          ),
                      ]),
                    ),
                  ]),
                ),
    );
  }
}
