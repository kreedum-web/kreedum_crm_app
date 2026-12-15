import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../../core/api_client.dart';
import '../../models/app_user.dart';
import '../../widgets/select_field.dart';
import '../../widgets/ui.dart';
import '../../services/contact_picker.dart';

/// Add a new employee, or edit one (pass [existing]).
/// Pops `true` when saved, so the previous screen knows to reload.
///
/// No government ID here: the employee photographs their ID card during face
/// registration (or admin adds it from their profile).
class EmployeeFormScreen extends StatefulWidget {
  const EmployeeFormScreen({super.key, this.existing});

  /// The employee as returned by the backend. Null = adding a new one.
  final Map<String, dynamic>? existing;

  @override
  State<EmployeeFormScreen> createState() => _EmployeeFormScreenState();
}

class _EmployeeFormScreenState extends State<EmployeeFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _phone;
  late final TextEditingController _email;
  final _password = TextEditingController();
  String? _department;
  List<String> _departments = [];
  int? _weeklyOff;
  DateTime? _joinedOn;
  String _role = 'employee';
  bool _saving = false;
  // Own shift timings ("HH:mm"); null = the company's (Attendance settings).
  final Map<String, String?> _timings = {'shiftStart': null, 'lateAfter': null, 'halfDayAfter': null};
  late final Map<String, String?> _timingsBefore;
  Map<String, dynamic> _company = {}; // company timings, to show what "default" means

  bool get _isEdit => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final e = widget.existing ?? {};
    _name = TextEditingController(text: e['name'] as String? ?? '');
    _phone = TextEditingController(text: e['phone'] as String? ?? '');
    _email = TextEditingController(text: e['email'] as String? ?? '');
    _department = e['department'] as String?;
    _weeklyOff = (e['weeklyOff'] as Map?)?['day'] as int?;
    _joinedOn = e['joinedOn'] != null ? DateTime.parse(e['joinedOn'] as String).toLocal() : null;
    _role = e['role'] as String? ?? 'employee';
    final t = (e['timings'] as Map?) ?? {};
    for (final k in _timings.keys.toList()) {
      _timings[k] = t[k] as String?;
    }
    _timingsBefore = Map.of(_timings);
    _loadDepartments();
    ApiClient.instance.get('/settings').then((res) {
      if (mounted) setState(() => _company = Map<String, dynamic>.from(res['settings'] as Map));
    }).catchError((_) {});
  }

  @override
  void dispose() {
    for (final c in [_name, _phone, _email, _password]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _loadDepartments() async {
    try {
      final res = await ApiClient.instance.get('/departments');
      setState(() {
        _departments = [for (final d in res['departments'] as List) (d as Map)['name'] as String];
        // An old free-typed department that's no longer in the list still shows.
        if (_department != null && !_departments.contains(_department)) _departments.add(_department!);
      });
    } catch (_) {/* picker stays empty; can retry by reopening */}
  }

  // Fill name + mobile from the phone's contacts.
  Future<void> _pickContact() async {
    final c = await ContactPicker.pick();
    if (c == null) return;
    setState(() {
      if (c.name.isNotEmpty) _name.text = c.name;
      _phone.text = c.phone10;
    });
  }

  Future<void> _pickTime(String key) async {
    final cur = _timings[key] ?? _company[key] as String? ?? '11:00';
    final parts = cur.split(':');
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: int.parse(parts[0]), minute: int.parse(parts[1])),
    );
    if (picked == null) return;
    setState(() => _timings[key] = '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}');
  }

  String _show(String hhmm) {
    final p = hhmm.split(':');
    return DateFormat('h:mm a').format(DateTime(2000, 1, 1, int.parse(p[0]), int.parse(p[1])));
  }

  Widget _timingTile(String key, String label, String help) {
    final own = _timings[key];
    final company = _company[key] as String?;
    return ListTile(
      title: Text(label),
      subtitle: Text(own != null ? help : 'Company time${company != null ? ' (${_show(company)})' : ''}'),
      onTap: () => _pickTime(key),
      trailing: own == null
          ? const Icon(Icons.schedule)
          : Row(mainAxisSize: MainAxisSize.min, children: [
              Text(_show(own), style: const TextStyle(fontWeight: FontWeight.w600)),
              IconButton(
                tooltip: 'Use company time',
                icon: const Icon(Icons.close, size: 18),
                onPressed: () => setState(() => _timings[key] = null),
              ),
            ]),
    );
  }

  Future<void> _pickJoinDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _joinedOn ?? now,
      firstDate: DateTime(2000),
      lastDate: DateTime(now.year + 1),
    );
    if (picked != null) setState(() => _joinedOn = picked);
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);

    // Only send fields that have a value (the backend rejects empty email etc.).
    final body = <String, dynamic>{
      'name': _name.text.trim(),
      'phone': _phone.text.trim(),
      'role': _role,
      if (_email.text.trim().isNotEmpty) 'email': _email.text.trim(),
      if (_department != null) 'department': _department,
      if (_weeklyOff != null) 'weeklyOffDay': _weeklyOff,
      // Date only, sent as midday UTC so it can never slip to the previous day.
      if (_joinedOn != null) 'joinedOn': DateTime.utc(_joinedOn!.year, _joinedOn!.month, _joinedOn!.day, 12).toIso8601String(),
      if (!_isEdit) 'password': _password.text,
      // Own timings: send when changed (null = back to the company's).
      if (_timings.entries.any((e) => e.value != _timingsBefore[e.key])) 'timings': _timings,
    };

    try {
      if (_isEdit) {
        await ApiClient.instance.patch('/employees/${widget.existing!['id']}', body);
      } else {
        await ApiClient.instance.post('/employees', body);
      }
      if (!mounted) return;
      if (!_isEdit) {
        // Remind the admin what to tell the new employee.
        await showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Employee added'),
            content: Text(
              'Tell ${_name.text.trim()} to install the app and log in with:\n\n'
              'Mobile: ${_phone.text.trim()}\nPassword: ${_password.text}\n\n'
              'Their account will lock to the first phone they log in from. '
              'Ask them to change the password from the Me tab.',
            ),
            actions: [
              TextButton(
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: 'Kreedum CRM login\nMobile: ${_phone.text.trim()}\nPassword: ${_password.text}'));
                  Navigator.pop(ctx);
                },
                child: const Text('Copy & close'),
              ),
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
            ],
          ),
        );
      }
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    const gap = SizedBox(height: 14);
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(_isEdit ? 'Edit employee' : 'Add employee')),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TextFormField(
              controller: _name,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Full name *'),
              validator: (v) => (v ?? '').trim().length < 2 ? 'Enter the name' : null,
            ),
            gap,
            TextFormField(
              controller: _phone,
              keyboardType: TextInputType.phone,
              inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9+ ]')), LengthLimitingTextInputFormatter(15)],
              decoration: InputDecoration(
                labelText: 'Mobile number * (login ID)',
                suffixIcon: IconButton(tooltip: 'Pick from contacts', icon: const Icon(Icons.contacts_outlined), onPressed: _pickContact),
              ),
              validator: (v) {
                final d = (v ?? '').replaceAll(RegExp(r'\D'), '');
                final ten = d.length > 10 ? d.substring(d.length - 10) : d;
                return RegExp(r'^[6-9]\d{9}$').hasMatch(ten) ? null : 'Enter a valid 10-digit mobile number';
              },
            ),
            if (!_isEdit) ...[
              gap,
              TextFormField(
                controller: _password,
                decoration: const InputDecoration(
                  labelText: 'Starting password *',
                  helperText: 'You will tell them this. They can change it later.',
                ),
                validator: (v) => (v ?? '').length < 6 ? 'At least 6 characters' : null,
              ),
            ],
            gap,
            SelectField<String>(
              label: 'Department',
              value: _department,
              hint: _departments.isEmpty ? 'Loading…' : 'Choose department',
              helperText: 'Add new departments in Settings → Departments',
              options: [for (final d in _departments) SelectOption(d, d)],
              onChanged: (v) => setState(() => _department = v),
            ),
            gap,
            SelectField<int?>(
              label: 'Weekly off',
              value: _weeklyOff,
              options: [
                const SelectOption<int?>(null, 'Not set (employee chooses)'),
                for (var i = 0; i < 7; i++) SelectOption<int?>(i, weekDays[i]),
              ],
              onChanged: (v) => setState(() => _weeklyOff = v),
            ),
            gap,
            InkWell(
              onTap: _pickJoinDate,
              borderRadius: BorderRadius.circular(12),
              child: InputDecorator(
                decoration: const InputDecoration(
                  labelText: 'Joining date',
                  helperText: 'No "absent" marks before this date',
                  suffixIcon: Icon(Icons.event_outlined),
                ),
                child: Text(_joinedOn == null ? 'Today' : DateFormat('d MMM yyyy').format(_joinedOn!)),
              ),
            ),
            gap,
            Text('Shift timings', style: theme.textTheme.titleSmall),
            const SizedBox(height: 4),
            Text('Only if this person\'s timings differ from the company\'s. Tap a row to set it, ✕ to go back to the company time.',
                style: theme.textTheme.bodySmall),
            Card(
              child: Column(children: [
                _timingTile('shiftStart', 'Shift starts', 'Their own start time'),
                _timingTile('lateAfter', 'Late after', 'Check-in after this = Late'),
                _timingTile('halfDayAfter', 'Half day after', 'Check-in after this = Half day'),
              ]),
            ),
            gap,
            SelectField<String>(
              label: 'Access',
              value: _role,
              options: const [
                SelectOption('employee', 'Employee', subtitle: 'Own attendance, tickets and leave'),
                SelectOption('admin', 'Admin', subtitle: 'Full access to everything'),
              ],
              onChanged: (v) => setState(() => _role = v ?? 'employee'),
            ),
            if (!_isEdit && _role == 'employee') ...[
              const SizedBox(height: 10),
              Text('Their government ID photo is taken in the app when they register their face. You approve both together.',
                  style: theme.textTheme.bodySmall),
            ],
            gap,
            TextFormField(controller: _email, keyboardType: TextInputType.emailAddress, decoration: const InputDecoration(labelText: 'Email (optional)')),
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: _saving ? null : _save,
                child: _saving
                    ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
                    : Text(_isEdit ? 'Save changes' : 'Add employee'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
