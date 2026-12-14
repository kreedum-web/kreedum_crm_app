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

  IconData _icon(String type) {
    if (type.startsWith('ticket') || type == 'follow_up_due') return Icons.confirmation_number_outlined;
    if (type.startsWith('leave')) return Icons.beach_access_outlined;
    if (type.startsWith('check_')) return Icons.access_time;
    if (type.startsWith('face')) return Icons.face_retouching_natural;
    if (type.startsWith('weekly_off')) return Icons.event_repeat;
    return Icons.notifications_outlined;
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
                          return ListTile(
                            tileColor: unread ? theme.colorScheme.primaryContainer.withValues(alpha: 0.25) : null,
                            leading: CircleAvatar(child: Icon(_icon(n['type'] as String), size: 20)),
                            title: Text(n['title'] as String,
                                style: TextStyle(fontWeight: unread ? FontWeight.w600 : FontWeight.normal)),
                            subtitle: Text('${n['body']}\n${DateFormat('d MMM, h:mm a').format(at)}'),
                            isThreeLine: true,
                            onTap: () => _open(n),
                          );
                        },
                      ),
                    ),
    );
  }
}
