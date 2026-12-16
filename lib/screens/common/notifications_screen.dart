import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/api_client.dart';
import '../../services/notification_router.dart';
import '../../services/push_service.dart';
import '../../widgets/ui.dart';

/// Bell icon with a red badge for unread notifications. Put it in any AppBar.
class NotificationBell extends StatefulWidget {
  const NotificationBell({super.key});

  @override
  State<NotificationBell> createState() => _NotificationBellState();
}

class _NotificationBellState extends State<NotificationBell> {
  int _unread = 0;
  StreamSubscription? _sub;

  @override
  void initState() {
    super.initState();
    _load();
    // A push arrived while the app is open: refresh the badge.
    _sub = PushService.instance.incoming.listen((_) => _load());
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final res = await ApiClient.instance.get('/notifications/unread-count');
      if (mounted) setState(() => _unread = res['unreadCount'] as int);
    } catch (_) {/* offline: keep the old number */}
  }

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: 'Notifications',
      icon: Badge(
        isLabelVisible: _unread > 0,
        label: Text(_unread > 99 ? '99+' : '$_unread'),
        child: const Icon(Icons.notifications_outlined),
      ),
      onPressed: () async {
        await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const NotificationsScreen()));
        _load(); // they may have read some
      },
    );
  }
}

/// Each kind of notification gets its own colour, icon and small label.
({Color color, IconData icon, String label}) notificationKind(String type) {
  if (type == 'ticket_overdue' || type == 'ticket_not_accepted') {
    return (color: const Color(0xFFD64545), icon: Icons.warning_amber_rounded, label: type == 'ticket_overdue' ? 'Overdue' : 'Not accepted');
  }
  if (type == 'ticket_mention') return (color: const Color(0xFFD81B60), icon: Icons.alternate_email, label: 'Mention');
  if (type == 'ticket_assigned' || type == 'ticket_accept') return (color: const Color(0xFF2C62E0), icon: Icons.assignment_ind_outlined, label: 'New task');
  if (type == 'ticket_comment') return (color: const Color(0xFF7B4FD6), icon: Icons.chat_bubble_outline, label: 'Reply');
  if (type == 'ticket_approval' || type.contains('review')) return (color: const Color(0xFF0E8C7F), icon: Icons.verified_user_outlined, label: 'Approval');
  if (type == 'follow_up_due' || (type.contains('reminder') && type.startsWith('ticket'))) {
    return (color: const Color(0xFFD9A400), icon: Icons.notifications_active_outlined, label: 'Follow-up');
  }
  if (type.startsWith('ticket')) return (color: const Color(0xFF3A8D3F), icon: Icons.confirmation_number_outlined, label: 'Ticket');
  if (type.startsWith('leave')) return (color: const Color(0xFF8E5BC9), icon: Icons.beach_access_outlined, label: 'Leave');
  if (type.startsWith('check_')) return (color: const Color(0xFF3F51B5), icon: Icons.access_time, label: 'Attendance');
  if (type.startsWith('face') || type.startsWith('gov_id')) return (color: const Color(0xFF00838F), icon: Icons.face_retouching_natural, label: 'Face / ID');
  if (type.startsWith('weekly_off')) return (color: const Color(0xFF6D8B2F), icon: Icons.event_repeat, label: 'Weekly off');
  if (type.startsWith('ring')) return (color: const Color(0xFFE5741C), icon: Icons.campaign_outlined, label: 'Ring');
  if (type.contains('unlock')) return (color: const Color(0xFF546E7A), icon: Icons.lock_open, label: 'Night lock');
  return (color: const Color(0xFF757575), icon: Icons.notifications_outlined, label: 'Info');
}

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  List<Map<String, dynamic>> _items = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await ApiClient.instance.get('/notifications', query: {'limit': 50});
      _items = List<Map<String, dynamic>>.from(res['notifications'] as List);
    } on ApiException catch (e) {
      _error = e.message;
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _readAll() async {
    await ApiClient.instance.post('/notifications/read-all');
    _load();
  }

  Future<void> _open(Map<String, dynamic> n) async {
    if (n['read'] != true) {
      ApiClient.instance.post('/notifications/${n['id']}/read');
      setState(() => n['read'] = true);
    }
    openFromNotificationData({...Map<String, dynamic>.from((n['data'] as Map?) ?? {}), 'type': n['type']});
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Notifications'),
        actions: [TextButton(onPressed: _items.isEmpty ? null : _readAll, child: const Text('Mark all read'))],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? PullToRefresh(onRefresh: _load, child: Text(_error!))
              : _items.isEmpty
                  ? PullToRefresh(onRefresh: _load, child: const Text('No notifications yet'))
                  : RefreshIndicator(
                      onRefresh: _load,
                      child: ListView.separated(
                        itemCount: _items.length,
                        separatorBuilder: (_, __) => const Divider(height: 1),
                        itemBuilder: (_, i) {
                          final n = _items[i];
                          final unread = n['read'] != true;
                          final at = DateTime.parse(n['createdAt'] as String).toLocal();
                          final k = notificationKind(n['type'] as String? ?? '');
                          return Container(
                            // Coloured strip on the left = kind of notification.
                            decoration: BoxDecoration(
                              color: unread ? k.color.withValues(alpha: 0.08) : null,
                              border: Border(left: BorderSide(color: k.color, width: 4)),
                            ),
                            child: ListTile(
                              leading: CircleAvatar(
                                backgroundColor: k.color.withValues(alpha: 0.15),
                                foregroundColor: k.color,
                                child: Icon(k.icon, size: 20),
                              ),
                              title: Text(n['title'] as String,
                                  style: TextStyle(fontWeight: unread ? FontWeight.w600 : FontWeight.normal)),
                              subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Text('${n['body']}'),
                                const SizedBox(height: 4),
                                Row(children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                                    decoration: BoxDecoration(color: k.color.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(6)),
                                    child: Text(k.label, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: k.color)),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(DateFormat('d MMM, h:mm a').format(at), style: theme.textTheme.bodySmall),
                                  if (unread) ...[const Spacer(), CircleAvatar(radius: 4, backgroundColor: k.color)],
                                ]),
                              ]),
                              onTap: () => _open(n),
                            ),
                          );
                        },
                      ),
                    ),
    );
  }
}
