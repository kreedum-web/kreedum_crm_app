import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../../core/api_client.dart';
import '../../models/app_user.dart';
import '../../widgets/ui.dart';

/// Add a new employee, or edit one (pass [existing]).
/// Pops `true` when saved, so the previous screen knows to reload.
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
  late final TextEditingController _designation;
  late final TextEditingController _department;
  final _password = TextEditingController();
  int? _weeklyOff;
  DateTime? _joinedOn;
  String _role = 'employee';
  bool _saving = false;

  bool get _isEdit => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final e = widget.existing ?? {};
    _name = TextEditingController(text: e['name'] as String? ?? '');
    _phone = TextEditingController(text: e['phone'] as String? ?? '');
    _email = TextEditingController(text: e['email'] as String? ?? '');
    _designation = TextEditingController(text: e['designation'] as String? ?? '');
    _department = TextEditingController(text: e['department'] as String? ?? '');
    _weeklyOff = (e['weeklyOff'] as Map?)?['day'] as int?;
    _joinedOn = e['joinedOn'] != null ? DateTime.parse(e['joinedOn'] as String).toLocal() : null;
    _role = e['role'] as String? ?? 'employee';
  }

  @override
  void dispose() {
    for (final c in [_name, _phone, _email, _designation, _department, _password]) {
      c.dispose();
    }
    super.dispose();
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
      if (_designation.text.trim().isNotEmpty) 'designation': _designation.text.trim(),
      if (_department.text.trim().isNotEmpty) 'department': _department.text.trim(),
      if (_weeklyOff != null) 'weeklyOffDay': _weeklyOff,
      // Date only, sent as midday UTC so it can never slip to the previous day.
      if (_joinedOn != null) 'joinedOn': DateTime.utc(_joinedOn!.year, _joinedOn!.month, _joinedOn!.day, 12).toIso8601String(),
      if (!_isEdit) 'password': _password.text,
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
              decoration: const InputDecoration(labelText: 'Mobile number * (login ID)'),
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
            TextFormField(controller: _designation, textCapitalization: TextCapitalization.words, decoration: const InputDecoration(labelText: 'Designation (e.g. Sales Executive)')),
            gap,
            TextFormField(controller: _department, textCapitalization: TextCapitalization.words, decoration: const InputDecoration(labelText: 'Department (e.g. Sales)')),
            gap,
            DropdownButtonFormField<int?>(
              initialValue: _weeklyOff,
              decoration: const InputDecoration(labelText: 'Weekly off'),
              items: [
                const DropdownMenuItem<int?>(value: null, child: Text('Not set (employee chooses)')),
                for (var i = 0; i < 7; i++) DropdownMenuItem<int?>(value: i, child: Text(weekDays[i])),
              ],
              onChanged: (v) => setState(() => _weeklyOff = v),
            ),
            gap,
            InkWell(
              onTap: _pickJoinDate,
              borderRadius: BorderRadius.circular(12),
              child: InputDecorator(
                decoration: const InputDecoration(labelText: 'Joining date', helperText: 'No "absent" marks before this date'),
                child: Text(_joinedOn == null ? 'Today' : DateFormat('d MMM yyyy').format(_joinedOn!)),
              ),
            ),
            gap,
            TextFormField(controller: _email, keyboardType: TextInputType.emailAddress, decoration: const InputDecoration(labelText: 'Email (optional)')),
            gap,
            DropdownButtonFormField<String>(
              initialValue: _role,
              decoration: const InputDecoration(labelText: 'Role'),
              items: const [
                DropdownMenuItem(value: 'employee', child: Text('Employee')),
                DropdownMenuItem(value: 'admin', child: Text('Admin (full access)')),
              ],
              onChanged: (v) => setState(() => _role = v ?? 'employee'),
            ),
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
