import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../core/api_client.dart';
import '../../core/status.dart';
import '../../models/app_user.dart';
import '../../state/auth_provider.dart';
import '../../widgets/ui.dart';
import '../common/attendance_calendar_view.dart';
import '../common/gov_id_photo.dart';
import '../tickets/tickets_list.dart';
import 'employee_form_screen.dart';
import 'rings_screen.dart';
import '../common/profile_photo.dart';

/// Admin: everything about one person. Data from GET /api/employees/:id/overview.
class EmployeeProfileScreen extends StatefulWidget {
  const EmployeeProfileScreen({super.key, required this.employeeId});
  final String employeeId;

  @override
  State<EmployeeProfileScreen> createState() => _EmployeeProfileScreenState();
}

class _EmployeeProfileScreenState extends State<EmployeeProfileScreen> {
  Map<String, dynamic>? _data;
  String? _error;
  bool _busy = false;

  String get _id => widget.employeeId;
  Map<String, dynamic> get _emp => _data!['employee'] as Map<String, dynamic>;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final res = await ApiClient.instance.get('/employees/$_id/overview');
      setState(() {
        _data = res;
        _error = null;
      });
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    }
  }

  /// Runs an action, shows the server's message, reloads the profile.
  Future<void> _run(Future<Map<String, dynamic>> Function() action, {String? fallbackMessage}) async {
    setState(() => _busy = true);
    try {
      final res = await action();
      if (!mounted) return;
      showMessage(context, (res['message'] as String?) ?? fallbackMessage ?? 'Done');
      await _load();
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  // ---- Night lock ------------------------------------------------------------

  Future<void> _unlock(int? minutes) =>
      _run(() => ApiClient.instance.post('/employees/$_id/unlock', {if (minutes != null) 'minutes': minutes}));

  Future<void> _relock() => _run(() => ApiClient.instance.delete('/employees/$_id/unlock'));

  // ---- Actions from the ⋮ menu -------------------------------------------

  Future<void> _edit() async {
    final saved = await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => EmployeeFormScreen(existing: _emp)));
    if (saved == true) {
      _load();
      if (mounted) showMessage(context, 'Saved');
    }
  }

  Future<void> _resetPassword() async {
    final pw = await askText(context,
        title: 'Reset password', label: 'New password', hint: 'At least 6 characters', confirmText: 'Reset', minLength: 6);
    if (pw == null) return;
    await _run(() => ApiClient.instance.post('/employees/$_id/reset-password', {'newPassword': pw}));
  }

  Future<void> _resetDevice() async {
    if (!await confirm(context,
        title: 'Reset phone?',
        message: '${_emp['name']} will be logged out. The next phone they log in from becomes their registered phone. '
            'Use this when they change or lose their phone.',
        confirmText: 'Reset phone')) {
      return;
    }
    await _run(() => ApiClient.instance.post('/employees/$_id/reset-device'));
  }

  Future<void> _resetFace() async {
    if (!await confirm(context,
        title: 'Reset face?',
        message: '${_emp['name']} will have to register their face again, and cannot check in until you approve it.',
        confirmText: 'Reset face',
        danger: true)) {
      return;
    }
    await _run(() => ApiClient.instance.post('/employees/$_id/face/reset'));
  }

  Future<void> _block() async {
    final reason = await askText(context,
        title: 'Block ${_emp['name']}?',
        label: 'Reason (optional)',
        hint: 'e.g. Left the job',
        confirmText: 'Block',
        required: false);
    if (reason == null) return; // cancelled
    await _run(() => ApiClient.instance.post('/employees/$_id/block', {if (reason.isNotEmpty) 'reason': reason}));
  }

  Future<void> _unblock() async {
    await _run(() => ApiClient.instance.post('/employees/$_id/unblock'));
  }

  // ---- Approvals -----------------------------------------------------------

  Future<void> _approveFace() => _run(() => ApiClient.instance.post('/employees/$_id/face/approve'));

  Future<void> _rejectFace() async {
    final reason = await askText(context,
        title: 'Reject face photo', label: 'Reason (optional)', hint: 'e.g. Photo too dark', confirmText: 'Reject', required: false);
    if (reason == null) return;
    await _run(() => ApiClient.instance.post('/employees/$_id/face/reject', {if (reason.isNotEmpty) 'reason': reason}));
  }

  Future<void> _decideWeeklyOff(bool approve) =>
      _run(() => ApiClient.instance.post('/employees/$_id/weekly-off/${approve ? 'approve' : 'reject'}'));

  // ---- UI -------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    if (_data == null) {
      return Scaffold(
        appBar: AppBar(),
        body: _error == null ? const Center(child: CircularProgressIndicator()) : RetryView(message: _error!, onRetry: _load),
      );
    }

    final me = context.watch<AuthProvider>().user!;
    final emp = _emp;
    final isMe = emp['id'].toString() == me.id;
    final blocked = emp['status'] == 'blocked';
    final face = (emp['face'] as Map?) ?? {};
    final weeklyOff = (emp['weeklyOff'] as Map?) ?? {};
    final today = _data!['today'] as Map<String, dynamic>?;
    final month = _data!['attendanceThisMonth'] as Map<String, dynamic>;
    final tickets = _data!['tickets'] as Map<String, dynamic>;
    final leaves = _data!['leaves'] as Map<String, dynamic>;
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(emp['name'] as String),
        actions: [
          if (!isMe && !blocked)
            IconButton(
              tooltip: 'Ring their phone',
              icon: const Icon(Icons.notifications_active_outlined),
              onPressed: () => sendRing(context, userIds: [_id], who: (emp['name'] as String).split(' ').first),
            ),
          PopupMenuButton<String>(
            onSelected: (v) => switch (v) {
              'edit' => _edit(),
              'password' => _resetPassword(),
              'device' => _resetDevice(),
              'face' => _resetFace(),
              'block' => _block(),
              'unblock' => _unblock(),
              _ => null,
            },
            itemBuilder: (_) => [
              const PopupMenuItem(value: 'edit', child: ListTile(leading: Icon(Icons.edit_outlined), title: Text('Edit details'))),
              if (!isMe) const PopupMenuItem(value: 'password', child: ListTile(leading: Icon(Icons.password), title: Text('Reset password'))),
              if (emp['deviceBound'] == true)
                const PopupMenuItem(value: 'device', child: ListTile(leading: Icon(Icons.phonelink_erase), title: Text('Reset phone'))),
              if (face['status'] == 'approved' || face['status'] == 'pending')
                const PopupMenuItem(value: 'face', child: ListTile(leading: Icon(Icons.face_retouching_off), title: Text('Reset face'))),
              if (!isMe && !blocked)
                PopupMenuItem(value: 'block', child: ListTile(leading: Icon(Icons.block, color: theme.colorScheme.error), title: Text('Block', style: TextStyle(color: theme.colorScheme.error)))),
              if (blocked) const PopupMenuItem(value: 'unblock', child: ListTile(leading: Icon(Icons.lock_open), title: Text('Unblock'))),
            ],
          ),
        ],
        bottom: _busy ? const PreferredSize(preferredSize: Size.fromHeight(2), child: LinearProgressIndicator(minHeight: 2)) : null,
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            // Header
            Row(children: [
              // Admin: tap the photo to change it (employees can't change their own).
              GestureDetector(
                onTap: () => showProfilePhotoOptions(
                  context,
                  employeeId: _id,
                  photoUrl: emp['photoUrl'] as String?,
                  facePhotoUrl: (emp['face'] as Map?)?['photoUrl'] as String?,
                  onChanged: _load,
                ),
                child: Stack(clipBehavior: Clip.none, children: [
                  PersonAvatar(name: emp['name'] as String, photoUrl: emp['photoUrl'] as String?, radius: 32),
                  Positioned(
                    right: -2,
                    bottom: -2,
                    child: Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(color: theme.colorScheme.primary, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 2)),
                      child: const Icon(Icons.camera_alt, size: 12, color: Colors.white),
                    ),
                  ),
                ]),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(emp['name'] as String, style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w600)),
                  Text([emp['department']].whereType<String>().where((s) => s.isNotEmpty).join(' · '),
                      style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.outline)),
                  const SizedBox(height: 4),
                  Wrap(spacing: 6, children: [
                    if (emp['role'] == 'admin') const _Tag('Admin'),
                    if (blocked) _Tag('Blocked', color: theme.colorScheme.errorContainer),
                  ]),
                ]),
              ),
            ]),
            if (blocked && emp['blockedReason'] != null) ...[
              const SizedBox(height: 8),
              Text('Blocked: ${emp['blockedReason']}', style: TextStyle(color: theme.colorScheme.error)),
            ],
            const SizedBox(height: 16),

            // Night lock: it's lock time now; admin can open the app for them.
            if (_data!['lock'] is Map && (_data!['lock'] as Map)['nightNow'] == true && emp['role'] != 'admin')
              _NightLockCard(lock: Map<String, dynamic>.from(_data!['lock'] as Map), onUnlock: _unlock, onRelock: _relock),

            // Things waiting for the admin's decision
            if (face['status'] == 'pending')
              _FaceApprovalCard(
                photoUrl: face['photoUrl'] as String?,
                idTile: GovIdPhotoTile(employeeId: _id, name: emp['name'] as String, govIdPhoto: emp['govIdPhoto'] as Map?, onAdded: _load, dense: false),
                onApprove: _approveFace,
                onReject: _rejectFace,
              ),
            if (weeklyOff['requestedDay'] != null)
              Card(
                color: theme.colorScheme.tertiaryContainer,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Weekly off change request', style: theme.textTheme.titleSmall),
                    const SizedBox(height: 4),
                    Text('From ${weekDays[weeklyOff['day'] as int]} to ${weekDays[weeklyOff['requestedDay'] as int]}'),
                    const SizedBox(height: 8),
                    Row(children: [
                      OutlinedButton(onPressed: _busy ? null : () => _decideWeeklyOff(false), child: const Text('Reject')),
                      const SizedBox(width: 8),
                      FilledButton(onPressed: _busy ? null : () => _decideWeeklyOff(true), child: const Text('Approve')),
                    ]),
                  ]),
                ),
              ),

            // Today
            _Section(title: 'Today', children: [
              ListTile(
                leading: CircleAvatar(radius: 8, backgroundColor: DayStatus.color(today?['status'] as String?)),
                title: Text(DayStatus.label(today?['status'] as String?)),
                subtitle: Text([
                  if ((today?['checkIn'] as Map?)?['localTime'] != null) 'In ${(today!['checkIn'] as Map)['localTime']}',
                  if ((today?['checkOut'] as Map?)?['localTime'] != null) 'Out ${(today!['checkOut'] as Map)['localTime']}',
                ].join('  ·  ').ifEmptyThen('No check-in yet')),
              ),
            ]),

            // This month
            _Section(title: 'This month', children: [
              Padding(
                padding: const EdgeInsets.all(12),
                child: Wrap(spacing: 8, runSpacing: 8, children: [
                  _Count('Present', month['present'], DayStatus.color('present')),
                  _Count('Late', month['late'], DayStatus.color('late')),
                  _Count('Half day', month['half_day'], DayStatus.color('half_day')),
                  _Count('Absent', month['absent'], DayStatus.color('absent')),
                  _Count('Leave', month['leave'], DayStatus.color('leave')),
                ]),
              ),
              ListTile(dense: true, leading: const Icon(Icons.timer_outlined), title: Text('Worked ${formatMinutes(month['workedMinutes'] as int?)}')),
              if ((month['missingCheckOut'] as int? ?? 0) > 0)
                ListTile(
                  dense: true,
                  leading: Icon(Icons.warning_amber_rounded, color: theme.colorScheme.error),
                  title: Text('Forgot to check out ${month['missingCheckOut']} time(s)'),
                ),
              ListTile(
                leading: const Icon(Icons.calendar_month_outlined),
                title: const Text('Open full calendar'),
                subtitle: const Text('Every day with check-in selfies; fix mistakes'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () async {
                  await Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => Scaffold(
                        appBar: AppBar(title: Text('${emp['name']} · attendance')),
                        body: AttendanceCalendarView(employeeId: _id, employeeName: emp['name'] as String),
                      ),
                    ),
                  );
                  _load();
                },
              ),
            ]),

            // Tickets
            _Section(title: 'Tickets', children: [
              ListTile(
                leading: const Icon(Icons.confirmation_number_outlined),
                title: const Text('Open their tickets'),
                subtitle: const Text('See, update or assign new work'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () async {
                  await Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => Scaffold(
                        appBar: AppBar(title: Text('${emp['name']} · tickets')),
                        body: TicketsList(assignedTo: _id, assigneeName: emp['name'] as String),
                      ),
                    ),
                  );
                  _load();
                },
              ),
              ListTile(dense: true, title: const Text('Active'), trailing: Text('${tickets['active']}')),
              ListTile(
                dense: true,
                title: const Text('Overdue'),
                trailing: Text('${tickets['overdue']}',
                    style: TextStyle(color: (tickets['overdue'] as int) > 0 ? theme.colorScheme.error : null, fontWeight: FontWeight.w600)),
              ),
              ListTile(dense: true, title: const Text('Due today'), trailing: Text('${tickets['dueToday']}')),
              ListTile(dense: true, title: const Text('Done in last 7 days'), trailing: Text('${tickets['doneLast7Days']}')),
            ]),

            // Leave
            _Section(title: 'Leave', children: [
              ListTile(dense: true, title: const Text('Requests waiting'), trailing: Text('${leaves['pending']}')),
              for (final l in List<Map<String, dynamic>>.from(leaves['upcoming'] as List))
                ListTile(
                  dense: true,
                  leading: Icon(Icons.beach_access_outlined, color: DayStatus.color('leave')),
                  title: Text(l['from'] == l['to'] ? '${l['from']}' : '${l['from']} → ${l['to']}'),
                  subtitle: Text(l['reason'] as String? ?? ''),
                ),
            ]),

            // Details
            _Section(title: 'Details', children: [
              ListTile(dense: true, leading: const Icon(Icons.phone_outlined), title: Text(emp['phone'] as String)),
              GovIdPhotoTile(employeeId: _id, name: emp['name'] as String, govIdPhoto: emp['govIdPhoto'] as Map?, onAdded: _load),
              if (emp['govId'] != null) // ID number saved by the older version of the app
                ListTile(
                  dense: true,
                  leading: const Icon(Icons.pin_outlined),
                  title: Text('${(emp['govId'] as Map)['label']}: ${(emp['govId'] as Map)['masked']}'),
                ),
              if (emp['email'] != null) ListTile(dense: true, leading: const Icon(Icons.email_outlined), title: Text(emp['email'] as String)),
              ListTile(
                dense: true,
                leading: const Icon(Icons.event_repeat),
                title: Text('Weekly off: ${weeklyOff['day'] == null ? 'not set' : weekDays[weeklyOff['day'] as int]}'),
              ),
              if (emp['joinedOn'] != null)
                ListTile(dense: true, leading: const Icon(Icons.badge_outlined), title: Text('Joined ${_date(emp['joinedOn'] as String)}')),
              ListTile(
                dense: true,
                leading: const Icon(Icons.smartphone),
                title: Text(emp['deviceBound'] == true ? 'Phone registered' : 'No phone registered yet'),
                subtitle: emp['lastLoginAt'] != null ? Text('Last login ${_dateTime(emp['lastLoginAt'] as String)}') : null,
              ),
              ListTile(dense: true, leading: const Icon(Icons.face_outlined), title: Text('Face: ${_faceLabel(face['status'] as String?)}')),
            ]),
          ],
        ),
      ),
    );
  }

  String _date(String iso) => DateFormat('d MMM yyyy').format(DateTime.parse(iso).toLocal());
  String _dateTime(String iso) => DateFormat('d MMM, h:mm a').format(DateTime.parse(iso).toLocal());
  String _faceLabel(String? s) => switch (s) {
        'approved' => 'approved',
        'pending' => 'waiting for your approval',
        'rejected' => 'rejected, must register again',
        _ => 'not registered',
      };
}

class _FaceApprovalCard extends StatelessWidget {
  const _FaceApprovalCard({required this.photoUrl, required this.idTile, required this.onApprove, required this.onReject});
  final String? photoUrl;
  final Widget idTile; // government ID photo: View, or "No ID photo" + Add
  final VoidCallback onApprove;
  final VoidCallback onReject;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      color: theme.colorScheme.tertiaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Face registration waiting for approval', style: theme.textTheme.titleSmall),
          const SizedBox(height: 4),
          const Text('Check that this is really them, and their government ID photo, before approving. '
              'If the ID photo is missing, it is your choice to approve or reject.'),
          const SizedBox(height: 10),
          if (photoUrl != null)
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Image.network(photoUrl!, height: 220, width: double.infinity, fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => const SizedBox(height: 80, child: Center(child: Text('Photo could not load')))),
            ),
          const SizedBox(height: 8),
          Card(margin: EdgeInsets.zero, child: idTile),
          const SizedBox(height: 10),
          Row(children: [
            OutlinedButton(onPressed: onReject, child: const Text('Reject')),
            const SizedBox(width: 8),
            FilledButton(onPressed: onApprove, child: const Text('Approve')),
          ]),
        ]),
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.children});
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 6),
          child: Text(title, style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600)),
        ),
        Card(margin: EdgeInsets.zero, child: Column(children: children)),
      ]),
    );
  }
}

class _Count extends StatelessWidget {
  const _Count(this.label, this.value, this.color);
  final String label;
  final Object? value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(20)),
      child: Text('$label ${value ?? 0}', style: const TextStyle(fontWeight: FontWeight.w500)),
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag(this.text, {this.color});
  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(color: color ?? Theme.of(context).colorScheme.secondaryContainer, borderRadius: BorderRadius.circular(6)),
      child: Text(text, style: const TextStyle(fontSize: 12)),
    );
  }
}

extension on String {
  String ifEmptyThen(String fallback) => isEmpty ? fallback : this;
}

/// Shown during night-lock hours: is the app locked for this person, and
/// buttons to open it for a while (it never stays open past the morning unlock time).
class _NightLockCard extends StatelessWidget {
  const _NightLockCard({required this.lock, required this.onUnlock, required this.onRelock});
  final Map<String, dynamic> lock;
  final Future<void> Function(int? minutes) onUnlock;
  final Future<void> Function() onRelock;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final locked = lock['locked'] == true;
    final until = lock['unlockedUntil'] != null ? DateFormat('h:mm a').format(DateTime.parse(lock['unlockedUntil'] as String).toLocal()) : null;
    return Card(
      color: locked ? const Color(0xFF101828) : theme.colorScheme.secondaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Icon(locked ? Icons.nightlight_round : Icons.lock_open, color: locked ? const Color(0xFFFFD27A) : null),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                locked ? 'App is night-locked (opens at ${lock['unlockAt']})' : 'App unlocked until $until',
                style: TextStyle(fontWeight: FontWeight.w600, color: locked ? Colors.white : null),
              ),
            ),
          ]),
          const SizedBox(height: 10),
          if (locked)
            Wrap(spacing: 8, runSpacing: 8, children: [
              FilledButton.tonal(onPressed: () => onUnlock(60), child: const Text('Unlock 1 hour')),
              FilledButton.tonal(onPressed: () => onUnlock(120), child: const Text('2 hours')),
              FilledButton(onPressed: () => onUnlock(null), child: const Text('Until morning')),
            ])
          else
            OutlinedButton.icon(onPressed: onRelock, icon: const Icon(Icons.lock_outline), label: const Text('Lock again now')),
        ]),
      ),
    );
  }
}
