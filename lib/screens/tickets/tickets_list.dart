import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/api_client.dart';
import '../../core/ticket_ui.dart';
import '../../state/auth_provider.dart';
import '../../widgets/ui.dart';
import 'ticket_detail_screen.dart';
import 'ticket_form_screen.dart';

/// The Tickets tab (admin and employee), and the list on an employee's profile
/// when [assignedTo] is set. Employees only ever get their own tickets from the server.
class TicketsList extends StatefulWidget {
  const TicketsList({super.key, this.assignedTo, this.assigneeName, this.initialFilter = 'active'});
  final String? assignedTo;
  final String? assigneeName;
  /// active | approval | review | overdue | completed | all
  final String initialFilter;

  @override
  State<TicketsList> createState() => _TicketsListState();
}

class _TicketsListState extends State<TicketsList> {
  static const _pageSize = 30;
  late String _filter = widget.initialFilter;
  String _sort = 'recent'; // recent | due
  String _search = '';
  final List<Map<String, dynamic>> _tickets = [];
  int _total = 0;
  int _page = 1;
  bool _loading = true;
  bool _loadingMore = false;
  String? _error;
  int _followUpsDue = 0;
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (_scroll.position.pixels > _scroll.position.maxScrollExtent - 300) _loadMore();
    });
    _reload();
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Map<String, dynamic> _query(int page) => {
        'page': '$page',
        'limit': '$_pageSize',
        'sort': _sort,
        if (_filter == 'active') 'status': 'active',
        if (_filter == 'overdue') 'overdue': 'true',
        if (_filter == 'approval') 'status': 'pending_approval',
        if (_filter == 'to_accept') 'status': 'to_accept',
        if (_filter == 'review') 'status': 'done',
        if (_filter == 'completed') 'status': 'verified',
        if (_search.isNotEmpty) 'search': _search,
        if (widget.assignedTo != null) 'assignedTo': widget.assignedTo,
      };

  Future<void> _reload() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait([
        ApiClient.instance.get('/tickets', query: _query(1)),
        if (widget.assignedTo == null) ApiClient.instance.get('/tickets/follow-ups'),
      ]);
      setState(() {
        _tickets
          ..clear()
          ..addAll(List<Map<String, dynamic>>.from(results[0]['tickets'] as List));
        _total = results[0]['total'] as int;
        _page = 1;
        if (results.length > 1) _followUpsDue = results[1]['count'] as int;
      });
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _loadMore() async {
    if (_loadingMore || _loading || _tickets.length >= _total) return;
    setState(() => _loadingMore = true);
    try {
      final res = await ApiClient.instance.get('/tickets', query: _query(_page + 1));
      setState(() {
        _tickets.addAll(List<Map<String, dynamic>>.from(res['tickets'] as List));
        _page += 1;
      });
    } catch (_) {/* try again on next scroll */}
    if (mounted) setState(() => _loadingMore = false);
  }

  Future<void> _open(String id) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => TicketDetailScreen(ticketId: id)));
    _reload();
  }

  Future<void> _create() async {
    final created = await Navigator.push<String>(
      context,
      MaterialPageRoute(builder: (_) => TicketFormScreen(presetAssigneeId: widget.assignedTo)),
    );
    if (created != null) {
      _reload();
      if (mounted) _open(created);
    }
  }

  Future<void> _showFollowUps() async {
    setState(() {
      _filter = 'active';
      _sort = 'due';
    });
    try {
      final res = await ApiClient.instance.get('/tickets/follow-ups');
      if (!mounted) return;
      final list = List<Map<String, dynamic>>.from(res['tickets'] as List);
      await showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        isScrollControlled: true,
        builder: (ctx) => SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.7),
            child: ListView(shrinkWrap: true, children: [
              const Padding(padding: EdgeInsets.fromLTRB(16, 0, 16, 8), child: Text('Follow-ups due', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600))),
              for (final t in list)
                ListTile(
                  leading: const Icon(Icons.notifications_active_outlined),
                  title: Text('${t['code']} · ${t['title']}'),
                  subtitle: Text(t['followUpNote'] as String? ?? ''),
                  onTap: () {
                    Navigator.pop(ctx);
                    _open(t['id'].toString());
                  },
                ),
            ]),
          ),
        ),
      );
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isAdmin = context.watch<AuthProvider>().user!.isAdmin;
    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'new-ticket',
        onPressed: _create,
        icon: const Icon(Icons.add),
        label: const Text('New ticket'),
      ),
      body: RefreshIndicator(
        onRefresh: _reload,
        child: ListView(
          controller: _scroll,
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 96),
          children: [
            TextField(
              decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Search title, customer, T-number', isDense: true),
              textInputAction: TextInputAction.search,
              onSubmitted: (v) {
                _search = v.trim();
                _reload();
              },
            ),
            const SizedBox(height: 8),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(children: [
                for (final f in isAdmin
                    ? const [('active', 'Active'), ('to_accept', 'Not accepted'), ('approval', 'To approve'), ('review', 'To review'), ('overdue', 'Overdue'), ('completed', 'Completed'), ('all', 'All')]
                    : const [('active', 'Active'), ('to_accept', 'To accept'), ('approval', 'Waiting approval'), ('review', 'Submitted'), ('overdue', 'Overdue'), ('completed', 'Completed'), ('all', 'All')])
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      label: Text(f.$2),
                      selected: _filter == f.$1,
                      onSelected: (_) {
                        _filter = f.$1;
                        _reload();
                      },
                    ),
                  ),
                const SizedBox(width: 6),
                ActionChip(
                  avatar: const Icon(Icons.sort, size: 18),
                  label: Text(_sort == 'due' ? 'By due date' : 'Latest activity'),
                  onPressed: () {
                    _sort = _sort == 'due' ? 'recent' : 'due';
                    _reload();
                  },
                ),
              ]),
            ),
            if (_followUpsDue > 0) ...[
              const SizedBox(height: 8),
              Card(
                color: Theme.of(context).colorScheme.tertiaryContainer,
                child: ListTile(
                  leading: const Icon(Icons.notifications_active_outlined),
                  title: Text('$_followUpsDue follow-up${_followUpsDue == 1 ? '' : 's'} due'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: _showFollowUps,
                ),
              ),
            ],
            const SizedBox(height: 8),
            if (_loading)
              const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator()))
            else if (_error != null)
              RetryView(message: _error!, onRetry: _reload)
            else if (_tickets.isEmpty)
              Padding(
                padding: const EdgeInsets.all(32),
                child: Text(
                  _filter == 'active' ? 'No open tickets. Tap "New ticket" to add one.' : 'No tickets here.',
                  textAlign: TextAlign.center,
                ),
              )
            else ...[
              for (final t in _tickets) TicketCard(ticket: t, showAssignee: isAdmin && widget.assignedTo == null, onTap: () => _open(t['id'].toString())),
              if (_loadingMore) const Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator())),
            ],
          ],
        ),
      ),
    );
  }
}

class TicketCard extends StatelessWidget {
  const TicketCard({super.key, required this.ticket, required this.onTap, this.showAssignee = false});
  final Map<String, dynamic> ticket;
  final VoidCallback onTap;
  final bool showAssignee;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final t = ticket;
    final overdue = t['isOverdue'] == true;
    final status = t['status'] as String?;
    final priority = t['priority'] as String?;
    final customer = t['customer'] as Map?;
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      clipBehavior: Clip.antiAlias, // keeps the coloured left edge inside the rounded corners
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Container(
          decoration: BoxDecoration(border: Border(left: BorderSide(color: TicketUi.priorityColor(priority), width: 4))),
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Icon(TicketUi.typeIcon(t['type'] as String?), size: 16, color: theme.colorScheme.outline),
              const SizedBox(width: 6),
              Text(t['code'] as String? ?? '', style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.outline)),
              const Spacer(),
              if (priority == 'urgent' || priority == 'high') ...[
                Pill(TicketUi.priorityLabel(priority), color: TicketUi.priorityColor(priority)),
                const SizedBox(width: 6),
              ],
              Pill(TicketUi.statusLabel(status), color: TicketUi.statusColor(status)),
            ]),
            const SizedBox(height: 6),
            Text(t['title'] as String? ?? '', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
            if (customer != null && [customer['name'], customer['phone']].any((v) => v is String && v.isNotEmpty))
              Text([customer['name'], customer['phone']].whereType<String>().where((v) => v.isNotEmpty).join(' · '), style: theme.textTheme.bodySmall),
            const SizedBox(height: 6),
            Row(children: [
              if (t['dueAt'] != null && TicketUi.active.contains(status))
                Text(TicketUi.dueText(t['dueAt'] as String?, overdue: overdue),
                    style: theme.textTheme.bodySmall?.copyWith(color: overdue ? theme.colorScheme.error : null, fontWeight: overdue ? FontWeight.w600 : null)),
              if (t['followUpAt'] != null && TicketUi.active.contains(status)) ...[
                const SizedBox(width: 8),
                Icon(Icons.notifications_active_outlined, size: 14, color: theme.colorScheme.tertiary),
              ],
              const Spacer(),
              if (showAssignee) Text((t['assignedTo'] as Map?)?['name'] as String? ?? '', style: theme.textTheme.bodySmall),
            ]),
          ]),
        ),
      ),
    );
  }
}
