import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/api_client.dart';
import '../../core/status.dart';
import '../../widgets/ui.dart';

/// One day: status, check-in/out times and selfies.
/// Employee: their own day. Admin ([employeeId] set): any employee's day, plus
/// "Fix this day" (forgot to check out, mark leave/absent by hand…).
class DayDetailScreen extends StatefulWidget {
  const DayDetailScreen({super.key, required this.date, this.employeeId, this.employeeName});
  final String date; // 'YYYY-MM-DD'
  final String? employeeId; // null = my own day
  final String? employeeName;

  @override
  State<DayDetailScreen> createState() => _DayDetailScreenState();
}

class _DayDetailScreenState extends State<DayDetailScreen> {
  Map<String, dynamic>? _day;
  String? _error;
  bool _changed = false; // tell the calendar to reload when we go back

  bool get _isAdminView => widget.employeeId != null;
  String get _path =>
      _isAdminView ? '/employees/${widget.employeeId}/attendance/${widget.date}' : '/attendance/me/${widget.date}';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final res = await ApiClient.instance.get(_path);
      setState(() {
        _day = Map<String, dynamic>.from(res['day'] as Map);
        _error = null;
      });
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    }
  }

  Future<void> _fixDay() async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _FixDaySheet(employeeId: widget.employeeId!, date: widget.date, day: _day!),
    );
    if (saved == true) {
      _changed = true;
      _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final title = DateFormat('EEE, d MMM yyyy').format(DateTime.parse(widget.date));
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.pop(context, _changed);
      },
      child: Scaffold(
        appBar: AppBar(title: Text(widget.employeeName == null ? title : '${widget.employeeName} · $title')),
        floatingActionButton: _isAdminView && _day != null
            ? FloatingActionButton.extended(onPressed: _fixDay, icon: const Icon(Icons.edit_calendar), label: const Text('Fix this day'))
            : null,
        body: _day == null
            ? (_error == null ? const Center(child: CircularProgressIndicator()) : RetryView(message: _error!, onRetry: _load))
            : _content(context, _day!),
      ),
    );
  }

  Widget _content(BuildContext context, Map<String, dynamic> d) {
    final theme = Theme.of(context);
    final status = d['status'] as String?;
    final leave = d['leave'] as Map?;
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 96), children: [
        Row(children: [
          CircleAvatar(radius: 8, backgroundColor: DayStatus.color(status)),
          const SizedBox(width: 10),
          Text(status == null ? 'No record' : DayStatus.label(status),
              style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w600)),
        ]),
        if (d['holidayName'] != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text('Holiday: ${d['holidayName']}')),
        if (leave != null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text('Approved ${leave['type'] == 'half' ? 'half-day ' : ''}leave: ${leave['reason'] ?? ''}'),
          ),
        if (d['onOffDay'] == true) const Padding(padding: EdgeInsets.only(top: 6), child: Text('Worked on a weekly off / holiday')),
        if (d['missingCheckOut'] == true)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text('Forgot to check out this day.', style: TextStyle(color: theme.colorScheme.error, fontWeight: FontWeight.w600)),
          ),
        if (d['adminEdited'] == true)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text('Changed by admin${d['adminNote'] != null ? ': ${d['adminNote']}' : ''}',
                style: TextStyle(color: theme.colorScheme.tertiary)),
          ),
        const SizedBox(height: 16),
        if (d['photosDeleted'] == true)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text('Selfies for this day were deleted after the storage period.', style: TextStyle(color: theme.colorScheme.outline)),
          ),
        _PunchCard(label: 'Check in', punch: d['checkIn'] as Map?, showDetails: _isAdminView),
        const SizedBox(height: 12),
        _PunchCard(label: 'Check out', punch: d['checkOut'] as Map?, showDetails: _isAdminView),
        const SizedBox(height: 12),
        if (d['workedMinutes'] != null)
          Card(child: ListTile(leading: const Icon(Icons.timer_outlined), title: Text('Worked ${formatMinutes(d['workedMinutes'] as int)}'))),
      ]),
    );
  }
}

class _PunchCard extends StatelessWidget {
  const _PunchCard({required this.label, required this.punch, required this.showDetails});
  final String label;
  final Map? punch;
  final bool showDetails; // admin sees distance and face score

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (punch == null) {
      return Card(child: ListTile(title: Text(label), trailing: const Text('--:--')));
    }
    final photo = punch!['photoUrl'] as String?;
    final details = <String>[
      if (showDetails && punch!['distanceMeters'] != null) '${punch!['distanceMeters']} m from shop',
      if (showDetails && punch!['faceScore'] != null) 'face match ${(punch!['faceScore'] as num).toStringAsFixed(2)}',
    ];
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        ListTile(
          title: Text(label),
          subtitle: details.isEmpty ? null : Text(details.join(' · ')),
          trailing: Text(punch!['localTime'] as String? ?? '--:--', style: theme.textTheme.titleLarge),
        ),
        if (photo != null)
          Image.network(photo, height: 220, fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => const SizedBox(height: 40, child: Center(child: Text('Photo could not load')))),
      ]),
    );
  }
}

/// Admin form: set status and/or times, with a required note.
class _FixDaySheet extends StatefulWidget {
  const _FixDaySheet({required this.employeeId, required this.date, required this.day});
  final String employeeId;
  final String date;
  final Map<String, dynamic> day;

  @override
  State<_FixDaySheet> createState() => _FixDaySheetState();
}

class _FixDaySheetState extends State<_FixDaySheet> {
  static const _statuses = ['present', 'late', 'half_day', 'absent', 'leave', 'weekly_off', 'holiday'];
  String? _status; // null = calculate from check-in time
  String? _checkIn;
  String? _checkOut;
  final _note = TextEditingController();
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _checkIn = (widget.day['checkIn'] as Map?)?['localTime'] as String?;
    _checkOut = (widget.day['checkOut'] as Map?)?['localTime'] as String?;
  }

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<String?> _pick(String? current) async {
    final parts = (current ?? '11:00').split(':').map(int.parse).toList();
    final t = await showTimePicker(context: context, initialTime: TimeOfDay(hour: parts[0], minute: parts[1]));
    if (t == null) return null;
    return '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
  }

  Future<void> _save() async {
    final origIn = (widget.day['checkIn'] as Map?)?['localTime'] as String?;
    final origOut = (widget.day['checkOut'] as Map?)?['localTime'] as String?;
    final body = <String, dynamic>{
      if (_status != null) 'status': _status,
      if (_checkIn != null && _checkIn != origIn) 'checkIn': _checkIn,
      if (_checkOut != null && _checkOut != origOut) 'checkOut': _checkOut,
      'note': _note.text.trim(),
    };
    if (body.length == 1) {
      setState(() => _error = 'Change the status or a time first.');
      return;
    }
    if (_note.text.trim().length < 3) {
      setState(() => _error = 'Write a short note explaining the change.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ApiClient.instance.put('/employees/${widget.employeeId}/attendance/${widget.date}', body);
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
          Text('Fix this day', style: theme.textTheme.titleLarge),
          const SizedBox(height: 12),
          DropdownButtonFormField<String?>(
            initialValue: _status,
            decoration: const InputDecoration(labelText: 'Status'),
            items: [
              const DropdownMenuItem<String?>(value: null, child: Text('Keep / work out from check-in time')),
              for (final s in _statuses) DropdownMenuItem<String?>(value: s, child: Text(DayStatus.label(s))),
            ],
            onChanged: (v) => setState(() => _status = v),
          ),
          const SizedBox(height: 8),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Check-in time'),
            trailing: Text(_checkIn ?? 'not set', style: theme.textTheme.titleMedium),
            onTap: () async {
              final v = await _pick(_checkIn);
              if (v != null) setState(() => _checkIn = v);
            },
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Check-out time'),
            trailing: Text(_checkOut ?? 'not set', style: theme.textTheme.titleMedium),
            onTap: () async {
              final v = await _pick(_checkOut ?? '19:00');
              if (v != null) setState(() => _checkOut = v);
            },
          ),
          TextField(
            controller: _note,
            decoration: const InputDecoration(labelText: 'Note (required)', hintText: 'e.g. Forgot to check out, left at 8 pm'),
          ),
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
