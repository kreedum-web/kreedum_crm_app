import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/api_client.dart';
import '../../core/ticket_ui.dart';
import '../../state/auth_provider.dart';
import '../../widgets/select_field.dart';
import '../../widgets/ui.dart';
import 'ticket_detail_screen.dart';
import 'ticket_extras.dart';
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
  String _sort = 'priority'; // priority | due | recent
  String _search = '';
  final _searchCtl = TextEditingController();
  Timer? _debounce;
  String? _employee; // admin: only tickets assigned to this person (null = everyone)
  List<Map<String, dynamic>> _people = [];
  final List<Map<String, dynamic>> _tickets = [];
  int _total = 0;
  int _page = 1;
  bool _loading = true;
  bool _loadingMore = false;
  String? _error;
  int _followUpsDue = 0;
  final _scroll = ScrollController();
  // Sorted by priority: tickets sit under "Urgent (3) / High (5)…" headings you can open or close.
  Map<String, int> _byPriority = {};
  final Set<String> _expanded = {'urgent'}; // which headings are open
  bool _openedFirst = false; // opened the first non-empty heading once

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (_scroll.position.pixels > _scroll.position.maxScrollExtent - 300) _loadMore();
    });
    _reload();
    if (widget.assignedTo == null) {
      ApiClient.instance.get('/people').then((res) {
        if (mounted) setState(() => _people = List<Map<String, dynamic>>.from(res['people'] as List));
      }).catchError((_) {});
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    _searchCtl.dispose();
    _debounce?.cancel();
    super.dispose();
  }

  // Search as you type (waits until typing pauses). Empty box = all tickets again.
  void _onSearch(String v) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), () {
      if (v.trim() == _search) return;
      _search = v.trim();
      _reload();
    });
  }

  void _clearSearch() {
    _debounce?.cancel();
    _searchCtl.clear();
    FocusScope.of(context).unfocus();
    if (_search.isNotEmpty) {
      _search = '';
      _reload();
    }
  }

  // Admin swiped a ticket left: move it to the trash (with Undo).
  Future<bool> _trash(Map<String, dynamic> t) async {
    try {
      await ApiClient.instance.delete('/tickets/${t['id']}');
    } catch (e) {
      if (mounted) showError(context, e);
      return false;
    }
    if (!mounted) return true;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text('${t['code']} moved to trash'),
      duration: const Duration(seconds: 5),
      persist: false, // close by itself even though it has an Undo button
      dismissDirection: DismissDirection.horizontal,
      action: SnackBarAction(
        label: 'Undo',
        onPressed: () async {
          try {
            await ApiClient.instance.post('/tickets/${t['id']}/restore');
            _reload();
          } catch (_) {}
        },
      ),
    ));
    return true;
  }

  Map<String, dynamic> _query(int page) => {
        'page': '$page',
        'limit': '$_pageSize',
        'sort': _sort,
        if (_filter == 'active') 'status': 'active',
        if (_filter == 'overdue') 'overdue': 'true',
        if (_filter == 'due_today') 'dueToday': 'true',
        if (_filter == 'approval') 'status': 'pending_approval',
        if (_filter == 'to_accept') 'status': 'to_accept',
        if (_filter == 'review') 'status': 'done',
        if (_filter == 'completed') 'status': 'verified',
        if (_search.isNotEmpty) 'search': _search,
        if ((widget.assignedTo ?? _employee) != null) 'assignedTo': widget.assignedTo ?? _employee,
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
        _byPriority = {
          for (final e in ((results[0]['byPriority'] as Map?) ?? const {}).entries) e.key.toString(): (e.value as num).toInt(),
        };
        // No urgent tickets? Open the first heading that has some (only the first time).
        if (!_openedFirst && _byPriority.isNotEmpty) {
          _openedFirst = true;
          if ((_byPriority['urgent'] ?? 0) == 0) {
            final first = ['high', 'medium', 'low'].where((p) => (_byPriority[p] ?? 0) > 0);
            if (first.isNotEmpty) _expanded.add(first.first);
          }
        }
        _page = 1;
        if (results.length > 1) _followUpsDue = results[1]['count'] as int;
      });
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    }
    if (mounted) setState(() => _loading = false);
  }

  /// "Show more" under a heading: keep loading pages until more of that priority arrive.
  Future<void> _loadMoreOf(String priority) async {
    final want = _byPriority[priority] ?? 0;
    int have() => _tickets.where((t) => t['priority'] == priority).length;
    final before = have();
    while (mounted && have() < want && _tickets.length < _total && have() < before + _pageSize) {
      final pages = _page;
      await _loadMore();
      if (_page == pages) break; // nothing new (error): stop
    }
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

  /// One priority heading: "▾ Urgent (3)". Tap to open or close.
  Widget _groupHeader(String p) {
    final open = _expanded.contains(p);
    final color = TicketUi.priorityColor(p);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: TicketUi.priorityBg(p),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: color.withValues(alpha: 0.6)),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => setState(() => open ? _expanded.remove(p) : _expanded.add(p)),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(children: [
              AnimatedRotation(
                turns: open ? 0 : -0.25,
                duration: const Duration(milliseconds: 180),
                child: Icon(Icons.expand_more, color: color),
              ),
              const SizedBox(width: 6),
              Icon(Icons.circle, size: 12, color: color),
              const SizedBox(width: 8),
              Text(TicketUi.priorityLabel(p), style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: color)),
              const SizedBox(width: 6),
              Text('(${_byPriority[p]})', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
            ]),
          ),
        ),
      ),
    );
  }

  /// A ticket card; admins can swipe it left to the trash.
  Widget _card(Map<String, dynamic> t, bool isAdmin) {
    if (!isAdmin) return TicketCard(ticket: t, onTap: () => _open(t['id'].toString()));
    return Dismissible(
      key: ValueKey('t-${t['id']}'),
      direction: DismissDirection.endToStart,
      background: Container(
        margin: const EdgeInsets.only(bottom: 8),
        decoration: BoxDecoration(color: Theme.of(context).colorScheme.error, borderRadius: BorderRadius.circular(14)),
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        child: const Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.delete_outline, color: Colors.white),
          SizedBox(width: 6),
          Text('Trash', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
        ]),
      ),
      confirmDismiss: (_) => _trash(t),
      onDismissed: (_) => setState(() {
        _tickets.remove(t);
        _total -= 1;
        final p = t['priority'] as String?;
        if (p != null && _byPriority[p] != null) _byPriority[p] = _byPriority[p]! - 1;
      }),
      child: TicketCard(ticket: t, onTap: () => _open(t['id'].toString())),
    );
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
      // Back button while searching: clear the search first (shows all tickets again).
      body: PopScope(
        canPop: _search.isEmpty && _searchCtl.text.isEmpty,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _clearSearch();
        },
        child: RefreshIndicator(
        onRefresh: _reload,
        child: ListView(
          controller: _scroll,
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 96),
          children: [
            TextField(
              controller: _searchCtl,
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search),
                hintText: 'Search title, description, customer, person, T-number',
                isDense: true,
                suffixIcon: _searchCtl.text.isEmpty
                    ? null
                    : IconButton(tooltip: 'Clear search', icon: const Icon(Icons.close), onPressed: _clearSearch),
              ),
              textInputAction: TextInputAction.search,
              onChanged: (v) {
                setState(() {}); // show / hide the clear button
                _onSearch(v);
              },
              onSubmitted: (v) {
                _debounce?.cancel();
                _search = v.trim();
                _reload();
              },
            ),
            const SizedBox(height: 10),
            Row(children: [
              Expanded(
                child: SelectField<String>(
                  key: ValueKey('filter-$_filter'),
                  label: 'Show',
                  value: _filter,
                  options: [
                    for (final f in isAdmin
                        ? const [('active', 'Active', Icons.play_circle_outline), ('to_accept', 'Not accepted', Icons.hourglass_top), ('approval', 'To approve', Icons.verified_user_outlined), ('review', 'To review', Icons.fact_check_outlined), ('overdue', 'Overdue', Icons.warning_amber_outlined), ('due_today', 'Due today', Icons.today_outlined), ('completed', 'Completed', Icons.check_circle_outline), ('all', 'All tickets', Icons.list)]
                        : const [('active', 'Active', Icons.play_circle_outline), ('to_accept', 'To accept', Icons.hourglass_top), ('approval', 'Waiting approval', Icons.verified_user_outlined), ('review', 'Submitted', Icons.fact_check_outlined), ('overdue', 'Overdue', Icons.warning_amber_outlined), ('due_today', 'Due today', Icons.today_outlined), ('completed', 'Completed', Icons.check_circle_outline), ('all', 'All tickets', Icons.list)])
                      SelectOption(f.$1, f.$2, icon: f.$3),
                  ],
                  onChanged: (v) {
                    if (v == null || v == _filter) return;
                    _filter = v;
                    _reload();
                  },
                ),
              ),
              if (isAdmin && widget.assignedTo == null) ...[
                const SizedBox(width: 8),
                Expanded(
                  child: SelectField<String>(
                    key: ValueKey('emp-$_employee-${_people.length}'),
                    label: 'Employee',
                    value: _employee ?? '',
                    options: [
                      const SelectOption('', 'Everyone', icon: Icons.groups_outlined),
                      for (final p in _people) SelectOption(p['id'].toString(), p['name'] as String, subtitle: p['department'] as String?),
                    ],
                    onChanged: (v) {
                      final next = (v == null || v.isEmpty) ? null : v;
                      if (next == _employee) return;
                      _employee = next;
                      _reload();
                    },
                  ),
                ),
              ],
            ]),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                icon: const Icon(Icons.sort, size: 18),
                label: Text(switch (_sort) {
                  'due' => 'Sorted by due date',
                  'recent' => 'Sorted by latest activity',
                  _ => 'Sorted by priority (urgent first)',
                }),
                onPressed: () {
                  // Tap to switch: priority → due date → latest activity → priority
                  _sort = switch (_sort) { 'priority' => 'due', 'due' => 'recent', _ => 'priority' };
                  _reload();
                },
              ),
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
                  _search.isNotEmpty
                      ? 'Nothing matches "$_search".'
                      : _filter == 'active'
                          ? 'No open tickets. Tap "New ticket" to add one.'
                          : 'No tickets here.',
                  textAlign: TextAlign.center,
                ),
              )
            else if (_sort == 'priority' && _byPriority.isNotEmpty) ...[
              // Grouped: Urgent → High → Medium → Low, each heading opens or closes.
              for (final p in const ['urgent', 'high', 'medium', 'low'])
                if ((_byPriority[p] ?? 0) > 0) ...[
                  _groupHeader(p),
                  if (_expanded.contains(p)) ...[
                    for (final t in _tickets.where((t) => t['priority'] == p)) _card(t, isAdmin),
                    if (_tickets.where((t) => t['priority'] == p).length < (_byPriority[p] ?? 0))
                      Center(
                        child: TextButton.icon(
                          onPressed: _loadingMore ? null : () => _loadMoreOf(p),
                          icon: const Icon(Icons.expand_more),
                          label: Text('Show more ${TicketUi.priorityLabel(p).toLowerCase()}'),
                        ),
                      ),
                    const SizedBox(height: 6),
                  ],
                ],
              if (_loadingMore) const Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator())),
            ]
            else ...[
              for (final t in _tickets)
                isAdmin
                    // Admin: swipe left to move to the trash.
                    ? Dismissible(
                        key: ValueKey('t-${t['id']}'),
                        direction: DismissDirection.endToStart,
                        background: Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          decoration: BoxDecoration(color: Theme.of(context).colorScheme.error, borderRadius: BorderRadius.circular(14)),
                          alignment: Alignment.centerRight,
                          padding: const EdgeInsets.only(right: 20),
                          child: const Row(mainAxisSize: MainAxisSize.min, children: [
                            Icon(Icons.delete_outline, color: Colors.white),
                            SizedBox(width: 6),
                            Text('Trash', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
                          ]),
                        ),
                        confirmDismiss: (_) => _trash(t),
                        onDismissed: (_) => setState(() {
                          _tickets.remove(t);
                          _total -= 1;
                        }),
                        child: TicketCard(ticket: t, onTap: () => _open(t['id'].toString())),
                      )
                    : TicketCard(ticket: t, onTap: () => _open(t['id'].toString())),
              if (_loadingMore) const Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator())),
            ],
          ],
        ),
      ),
      ),
    );
  }
}

class TicketCard extends StatelessWidget {
  const TicketCard({super.key, required this.ticket, required this.onTap, this.showAssignee = true});
  final Map<String, dynamic> ticket;
  final VoidCallback onTap;
  final bool showAssignee; // (kept for older callers; "For" is always shown)

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final t = ticket;
    final overdue = t['isOverdue'] == true;
    final status = t['status'] as String?;
    final priority = t['priority'] as String?;
    final customer = t['customer'] as Map?;
    final assignees = [
      for (final a in (t['assignees'] as List?) ?? [if (t['assignedTo'] != null) t['assignedTo']]) Map<String, dynamic>.from(a as Map),
    ];
    final forNames = assignees.map((a) => a['name'] as String? ?? '').where((n) => n.isNotEmpty).join(', ');
    final creator = t['createdBy'] as Map?;
    // "By" only when someone gave this work to others (not their own task).
    final byOther = creator != null && !(assignees.length == 1 && assignees.first['id'].toString() == creator['id'].toString());
    final pending = ((t['pendingAccept'] as List?) ?? const []).length;
    final small = theme.textTheme.bodySmall;
    final label = small?.copyWith(color: theme.colorScheme.outline);

    Widget line(IconData icon, String name, String value, {Color? color}) => Padding(
          padding: const EdgeInsets.only(top: 3),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(icon, size: 15, color: theme.colorScheme.outline),
            const SizedBox(width: 6),
            SizedBox(width: 34, child: Text(name, style: label)),
            Expanded(child: Text(value, style: small?.copyWith(fontWeight: FontWeight.w600, color: color), maxLines: 2, overflow: TextOverflow.ellipsis)),
          ]),
        );

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      color: TicketUi.priorityBg(priority), // colour = priority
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
              Text('${t['code'] ?? ''} · ${TicketUi.typeLabel(t['type'] as String?)}', style: label),
              const Spacer(),
              Pill(TicketUi.priorityLabel(priority), color: TicketUi.priorityColor(priority)),
              const SizedBox(width: 6),
              Pill(TicketUi.statusLabel(status), color: TicketUi.statusColor(status)),
            ]),
            const SizedBox(height: 6),
            // Task name
            Text(t['title'] as String? ?? '', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600), maxLines: 2, overflow: TextOverflow.ellipsis),
            const SizedBox(height: 2),
            // Task for / assigned by
            if (forNames.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 5),
                child: Row(children: [
                  // Photos of the people it's for (up to 3, overlapping).
                  SizedBox(
                    width: 22.0 + 14 * (assignees.take(3).length - 1),
                    height: 22,
                    child: Stack(children: [
                      for (var i = 0; i < assignees.take(3).length; i++)
                        Positioned(
                          left: 14.0 * i,
                          child: Container(
                            decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 1.5)),
                            child: PersonAvatar(name: assignees[i]['name'] as String? ?? '?', photoUrl: assignees[i]['photoUrl'] as String?, radius: 10),
                          ),
                        ),
                    ]),
                  ),
                  const SizedBox(width: 8),
                  Text('For ', style: label),
                  Expanded(child: Text(forNames, style: small?.copyWith(fontWeight: FontWeight.w600), maxLines: 1, overflow: TextOverflow.ellipsis)),
                ]),
              ),
            if (byOther) line(Icons.send_outlined, 'By', creator?['name'] as String? ?? '—'),
            if (customer != null && [customer['name'], customer['phone']].any((v) => v is String && v.isNotEmpty))
              line(Icons.storefront_outlined, 'Cust', [customer['name'], customer['phone']].whereType<String>().where((v) => v.isNotEmpty).join(' · ')),
            if (doneInText(t) != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Row(children: [
                  const Icon(Icons.timer_outlined, size: 14, color: Color(0xFF3B8D2F)),
                  const SizedBox(width: 4),
                  Text(doneInText(t)!, style: small?.copyWith(color: const Color(0xFF3B8D2F), fontWeight: FontWeight.w600)),
                ]),
              ),
            if ((t['dueAt'] != null || t['followUpAt'] != null || pending > 0) && TicketUi.active.contains(status)) ...[
              const SizedBox(height: 6),
              Wrap(spacing: 10, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                if (t['dueAt'] != null)
                  Text(TicketUi.dueText(t['dueAt'] as String?, overdue: overdue),
                      style: small?.copyWith(color: overdue ? theme.colorScheme.error : null, fontWeight: overdue ? FontWeight.w600 : null)),
                if (t['followUpAt'] != null) Icon(Icons.notifications_active_outlined, size: 14, color: theme.colorScheme.tertiary),
                if (pending > 0)
                  Row(mainAxisSize: MainAxisSize.min, children: [
                    const Icon(Icons.hourglass_top, size: 14, color: Colors.orange),
                    const SizedBox(width: 3),
                    Text(assignees.length > 1 ? '$pending not accepted' : 'Not accepted', style: small?.copyWith(color: Colors.orange.shade800)),
                  ]),
              ]),
            ],
          ]),
        ),
      ),
    );
  }
}
